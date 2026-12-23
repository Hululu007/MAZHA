package com.m3catvod.proxy;

import java.net.InetAddress;
import java.net.URI;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * P10-D 统一代理决策入口。
 *
 * <p>安全校验永远先行：被判为 {@link #BLOCKED_BY_SECURITY} 的地址不允许任何回退。
 * 代理能力缺失只生成 {@link #PROXY_UNAVAILABLE}，是否允许直连由 {@code fallbackAllowed} 决定，
 * 安全阻断永远不会设置该标志。
 */
public final class ProxyDecisionEngine {

    public static final String DIRECT = "DIRECT";
    public static final String PROXY_REQUIRED = "PROXY_REQUIRED";
    public static final String PROXY_PREFERRED = "PROXY_PREFERRED";
    public static final String PROXY_UNAVAILABLE = "PROXY_UNAVAILABLE";
    public static final String BLOCKED_BY_SECURITY = "BLOCKED_BY_SECURITY";

    /** 可替换的解析器（生产固定为 ProxySecurity.resolveChecked）。 */
    public interface Resolver {
        List<InetAddress> resolve(String rawUrl) throws ProxySecurity.UpstreamBlockedException;
    }

    public static final class Decision {
        public final String action;
        public final String reason;
        public final String kind;
        public final boolean fallbackAllowed;
        public final String host;
        public final String requestId;

        Decision(String action, String reason, String kind, boolean fallbackAllowed, String host) {
            this(action, reason, kind, fallbackAllowed, host, "");
        }

        Decision(String action, String reason, String kind, boolean fallbackAllowed, String host,
                 String requestId) {
            this.action = action;
            this.reason = reason;
            this.kind = kind;
            this.fallbackAllowed = fallbackAllowed;
            this.host = host;
            this.requestId = requestId == null ? "" : requestId;
        }

        public Map<String, Object> toMap() {
            java.util.Map<String, Object> out = new java.util.LinkedHashMap<>();
            out.put("action", action);
            out.put("reason", reason);
            out.put("kind", kind);
            out.put("fallback_allowed", fallbackAllowed);
            out.put("host", host == null ? "" : host);
            out.put("request_id", requestId);
            return out;
        }
    }

    private ProxyDecisionEngine() {
    }

    public static Decision decide(ProxyRuntime runtime, String rawUrl,
                                  Map<String, String> headers, String kindHint,
                                  boolean forceProxy) {
        return decide(runtime, rawUrl, headers, kindHint, forceProxy, ProxySecurity::resolveChecked);
    }

    /** 包内测试入口：允许注入确定性的地址解析结果；每次决策生成独立 request_id。 */
    static Decision decide(ProxyRuntime runtime, String rawUrl,
                           Map<String, String> headers, String kindHint,
                           boolean forceProxy, Resolver resolver) {
        String requestId = ProxyDiag.beginRequest(null);
        try {
            Decision d = decideCore(runtime, rawUrl, headers, kindHint, forceProxy, resolver, requestId);
            Map<String, String> f = ProxyDiag.fields();
            f.put("action", d.action);
            f.put("kind", d.kind);
            f.put("reason", d.reason);
            f.put("decision_reason", d.reason);
            f.put("fallback_allowed", String.valueOf(d.fallbackAllowed));
            f.put("host_domain", d.host == null ? "" : d.host);
            f.put("outcome", BLOCKED_BY_SECURITY.equals(d.action) ? "failed" : "success");
            ProxyDiag.trace("proxy_decision", f);
            return d;
        } finally {
            ProxyDiag.endRequest();
        }
    }

    private static Decision decideCore(ProxyRuntime runtime, String rawUrl,
                                       Map<String, String> headers, String kindHint,
                                       boolean forceProxy, Resolver resolver, String requestId) {
        String url = rawUrl == null ? "" : rawUrl.trim();
        String kind = normalizeKind(kindHint, url);
        URI uri = ProxyUrls.safeParse(url);
        String host = uri == null || uri.getHost() == null ? "" : uri.getHost().toLowerCase(Locale.ROOT);

        String basic = ProxySecurity.validateUpstream(url);
        if (basic != null) return new Decision(BLOCKED_BY_SECURITY, basic, kind, false, host, requestId);
        try {
            Resolver r = resolver == null ? ProxySecurity::resolveChecked : resolver;
            List<InetAddress> addresses = r.resolve(url);
            if (addresses == null || addresses.isEmpty()) {
                return new Decision(BLOCKED_BY_SECURITY, "unresolvable host", kind, false, host, requestId);
            }
        } catch (ProxySecurity.UpstreamBlockedException e) {
            return new Decision(BLOCKED_BY_SECURITY,
                    e.getMessage() == null ? "blocked upstream" : e.getMessage(), kind, false, host, requestId);
        } catch (RuntimeException e) {
            return new Decision(BLOCKED_BY_SECURITY, "security check failed", kind, false, host, requestId);
        }

        boolean hasHeaders = headers != null && !headers.isEmpty();
        boolean mediaNeedsRewrite = "hls".equals(kind) || "dash".equals(kind);
        boolean required = hasHeaders || mediaNeedsRewrite;
        String reason;
        if (hasHeaders) {
            reason = "needs-headers";
        } else if ("hls".equals(kind)) {
            reason = "hls-rewrite";
        } else if ("dash".equals(kind)) {
            reason = "dash-rewrite";
        } else if (forceProxy) {
            reason = "direct-low-speed";
        } else {
            return new Decision(DIRECT, "direct", kind, true, host, requestId);
        }

        boolean preferredOnly = !required && forceProxy;
        if (!required && !preferredOnly) {
            return new Decision(DIRECT, "direct", kind, true, host, requestId);
        }

        boolean ready = runtime != null && runtime.isReady();
        String neededCap = "hls".equals(kind) ? ProxyDispatch.CAP_HLS
                : "dash".equals(kind) ? ProxyDispatch.CAP_DASH
                : null;
        boolean capReady = ready && (neededCap == null || runtime.capabilities().contains(neededCap));
        if (!capReady) {
            // 代理内部故障/能力不可用：允许评估直连回退；安全阻断在上面已单独返回，永不走这里。
            return new Decision(PROXY_UNAVAILABLE,
                    !ready ? "proxy_not_ready" : "proxy_capability_missing", kind, true, host, requestId);
        }
        if (preferredOnly) {
            return new Decision(PROXY_PREFERRED, reason, kind, true, host, requestId);
        }
        return new Decision(PROXY_REQUIRED, reason, kind, false, host, requestId);
    }

    static String normalizeKind(String hint, String url) {
        String k = hint == null ? "" : hint.trim().toLowerCase(Locale.ROOT);
        if ("hls".equals(k) || "m3u8".equals(k) || k.contains("mpegurl")) return "hls";
        if ("dash".equals(k) || "mpd".equals(k) || k.contains("dash+xml")) return "dash";
        if (!k.isEmpty()) return k;
        URI uri = ProxyUrls.safeParse(url);
        String p = uri == null || uri.getPath() == null ? "" : uri.getPath().toLowerCase(Locale.ROOT);
        if (p.endsWith(".m3u8")) return "hls";
        if (p.endsWith(".mpd")) return "dash";
        return "unknown";
    }
}
