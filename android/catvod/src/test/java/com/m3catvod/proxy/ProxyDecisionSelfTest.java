package com.m3catvod.proxy;

import java.net.InetAddress;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** P10-D：统一 ProxyDecision 决策矩阵与 request_id 透传的自检（纯 JDK）。 */
public final class ProxyDecisionSelfTest {

    private static int checks;
    private static int failed;

    private static void check(boolean ok, String name) {
        checks++;
        if (!ok) {
            failed++;
            System.out.println("FAIL " + name);
        }
    }

    private static void eq(Object expected, Object actual, String name) {
        boolean ok = expected == null ? actual == null : expected.equals(actual);
        if (!ok) System.out.println("  expected=" + expected + " actual=" + actual);
        check(ok, name);
    }

    private static ProxyDecisionEngine.Resolver publicResolver(InetAddress address) {
        return url -> Collections.singletonList(address);
    }

    public static void main(String[] args) throws Exception {
        ProxyDecisionEngine.Resolver resolver = publicResolver(InetAddress.getByName("93.184.216.34"));

        // 未就绪运行时：安全校验先于能力检查，绝不能绕过。
        ProxyDecisionEngine.Decision d = ProxyDecisionEngine.decide(
                null, "http://127.0.0.1:8080/a.mp4", null, "directFile", false, resolver);
        eq(ProxyDecisionEngine.BLOCKED_BY_SECURITY, d.action, "loopback literal blocked");
        eq(false, d.fallbackAllowed, "blocked never falls back");
        check(d.requestId.startsWith("px-"), "blocked carries request id");

        d = ProxyDecisionEngine.decide(
                null, "https://user:pass@cdn.example.com/a.m3u8", null, "hls", false, resolver);
        eq(ProxyDecisionEngine.BLOCKED_BY_SECURITY, d.action, "userinfo blocked");
        eq(false, d.fallbackAllowed, "userinfo fallback=false");

        d = ProxyDecisionEngine.decide(
                null, "https://localhost/a.m3u8", null, "hls", false, resolver);
        eq(ProxyDecisionEngine.BLOCKED_BY_SECURITY, d.action, "localhost blocked");
        eq(false, d.fallbackAllowed, "localhost fallback=false");

        d = ProxyDecisionEngine.decide(
                null, "https://cdn.example.com/a.mp4", null, "directFile", false,
                url -> { throw new ProxySecurity.UpstreamBlockedException("blocked address 10.0.0.1"); });
        eq(ProxyDecisionEngine.BLOCKED_BY_SECURITY, d.action, "resolver block propagates");
        eq(false, d.fallbackAllowed, "resolver block fallback=false");

        d = ProxyDecisionEngine.decide(
                null, "https://cdn.example.com/a.mp4", null, "directFile", false,
                url -> Collections.emptyList());
        eq(ProxyDecisionEngine.BLOCKED_BY_SECURITY, d.action, "empty resolution blocked");
        eq("unresolvable host", d.reason, "empty resolution reason");

        d = ProxyDecisionEngine.decide(
                null, "https://cdn.example.com/a.mp4", null, "directFile", false, resolver);
        eq(ProxyDecisionEngine.DIRECT, d.action, "public direct no headers");
        eq(true, d.fallbackAllowed, "direct allowed");
        eq(false, d.toMap().containsKey("url"), "decision map has no url");
        check(String.valueOf(d.toMap().get("request_id")).equals(d.requestId), "map request id");

        ProxyRuntime runtime = new ProxyRuntime("127.0.0.1", "decision-selftest", line -> { });
        boolean started = runtime.start(0);
        check(started && runtime.isReady(), "runtime ready for decision tests");
        try {
            d = ProxyDecisionEngine.decide(
                    runtime, "https://cdn.example.com/a.m3u8", null, null, false, resolver);
            eq(ProxyDecisionEngine.PROXY_REQUIRED, d.action, "hls requires proxy");
            eq("hls-rewrite", d.reason, "hls reason");
            eq("hls", d.kind, "hls kind");
            eq(false, d.fallbackAllowed, "required hls no direct fallback");

            d = ProxyDecisionEngine.decide(
                    runtime, "https://cdn.example.com/a.mpd", null, null, false, resolver);
            eq(ProxyDecisionEngine.PROXY_REQUIRED, d.action, "dash requires proxy");
            eq("dash-rewrite", d.reason, "dash reason");
            eq("dash", d.kind, "dash kind");
            eq(false, d.fallbackAllowed, "required dash no direct fallback");

            Map<String, String> headers = new LinkedHashMap<>();
            headers.put("Referer", "https://site.example.com/watch");
            d = ProxyDecisionEngine.decide(
                    runtime, "https://cdn.example.com/a.mp4", headers, "directFile", false, resolver);
            eq(ProxyDecisionEngine.PROXY_REQUIRED, d.action, "headers require proxy");
            eq("needs-headers", d.reason, "headers reason");
            eq(false, d.fallbackAllowed, "required headers no direct fallback");

            d = ProxyDecisionEngine.decide(
                    runtime, "https://cdn.example.com/a.mp4", null, "directFile", true, resolver);
            eq(ProxyDecisionEngine.PROXY_PREFERRED, d.action, "force proxy preferred");
            eq("direct-low-speed", d.reason, "preferred reason");
            eq(true, d.fallbackAllowed, "preferred allows fallback");

            final List<String> events = new ArrayList<>();
            ProxyDiag.setTraceSink((evt, fields) -> {
                events.add(evt + "|" + fields.get("action") + "|" + fields.get("request_id")
                        + "|" + fields.get("outcome"));
            });
            try {
                d = ProxyDecisionEngine.decide(
                        runtime, "https://cdn.example.com/a.m3u8", null, "hls", false, resolver);
                check(d.requestId.startsWith("px-"), "decision request id generated");
                boolean sawDecision = false;
                for (String evt : events) {
                    if (evt.equals("proxy_decision|" + ProxyDecisionEngine.PROXY_REQUIRED
                            + "|" + d.requestId + "|success")) sawDecision = true;
                }
                check(sawDecision, "proxy_decision trace emitted with request_id");
            } finally {
                ProxyDiag.setTraceSink(null);
            }

            // 安全校验永远先于能力/代理偏好，forceProxy 不能把私网地址送进代理。
            d = ProxyDecisionEngine.decide(
                    runtime, "https://cdn.example.com/a.mp4", null, "directFile", true,
                    url -> { throw new ProxySecurity.UpstreamBlockedException("blocked address 192.168.1.5"); });
            eq(ProxyDecisionEngine.BLOCKED_BY_SECURITY, d.action, "forceProxy never bypasses security");
            eq(false, d.fallbackAllowed, "forceProxy block fallback=false");
        } finally {
            runtime.stop();
        }

        // 代理未就绪（安全通过）：只能标记 unavailable，并显式允许/交给上层决定回退。
        d = ProxyDecisionEngine.decide(
                runtime, "https://cdn.example.com/a.m3u8", null, "hls", false, resolver);
        eq(ProxyDecisionEngine.PROXY_UNAVAILABLE, d.action, "stopped runtime unavailable");
        eq("proxy_not_ready", d.reason, "stopped runtime reason");
        eq(true, d.fallbackAllowed, "unavailable fallback flag true");

        // 凭据作用域：Referer host 优先，无 Referer 时回退到原始媒体 host。
        Map<String, String> referer = new LinkedHashMap<>();
        referer.put("Referer", "https://Ref.Example.com/watch");
        eq("ref.example.com", ProxySecurity.credentialScopeHost("media.example.com", referer),
                "credential scope from referer");
        eq("media.example.com", ProxySecurity.credentialScopeHost("Media.Example.com", null),
                "credential scope fallback to target");

        System.out.println("ProxyDecisionSelfTest checks=" + checks + " failed=" + failed);
        if (failed > 0) System.exit(1);
    }
}
