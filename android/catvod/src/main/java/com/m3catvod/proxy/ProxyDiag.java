package com.m3catvod.proxy;

import java.net.URI;

/**
 * SOURCE-P2-08B2-1：代理侧三个诊断事件（master / variant / segment）的最小出口。
 *
 * <p>原则：
 * <ul>
 *   <li><b>只上报结构，不上报地址</b>：只给 host（不含 path / query / 签名 / Cookie）；</li>
 *   <li><b>不阻塞媒体读取</b>：sink 为 null 时零成本返回；sink 内部异常一律吞掉，
 *       绝不影响代理响应；</li>
 *   <li><b>不参与业务判断</b>：这里只做「通知」，不改变任何返回值。</li>
 * </ul>
 *
 * <p>本类不依赖 android / gson，可在 JVM 直接单测（与 {@code LogSafe}/{@code SniffLog}/{@code PanLog} 同形态）。
 */
public final class ProxyDiag {

    /** 代理事件的最小字段集（与 Dart 侧 13 事件白名单一一对应）。 */
    public interface Sink {
        /**
         * @param evt        master | variant | segment
         * @param host       上游主机（小写，不含端口与路径）
         * @param status     HTTP 状态码（master/variant 固定 200）
         * @param bytes      负载字节数（master/variant 为清单入站字节；segment 为响应声明长度）
         * @param count      master=变体数，variant=分片数，segment=0
         * @param ms         代理处理耗时
         * @param range      客户端是否带 Range（仅 segment 有意义）
         * @param hasMap     清单是否含 EXT-X-MAP（仅 variant 有意义）
         * @param hasKey     清单是否含 EXT-X-KEY / SESSION-KEY（仅 variant 有意义）
         * @param byterange  清单是否含 EXT-X-BYTERANGE（仅 variant 有意义）
         * @param ctClass    媒体类型类别：ts | mp4 | other | -
         */
        void onProxyEvent(String evt, String host, int status, long bytes, int count, long ms,
                          boolean range, boolean hasMap, boolean hasKey, boolean byterange,
                          String ctClass);
    }

    /**
     * P10-D 结构化管道事件出口：只接结构字段，绝不接 URL、完整头或凭据。
     *
     * <p>与旧 {@link Sink} 分开，避免改动既有三事件契约与测试替身。
     */
    public interface TraceSink {
        void onProxyTrace(String evt, java.util.Map<String, String> fields);
    }

    public static final String EVT_MASTER = "master";
    public static final String EVT_VARIANT = "variant";
    public static final String EVT_SEGMENT = "segment";

    private static volatile Sink sink;
    private static volatile TraceSink traceSink;
    private static final java.util.concurrent.atomic.AtomicLong REQUEST_SEQ =
            new java.util.concurrent.atomic.AtomicLong(1000);
    private static final ThreadLocal<String[]> REQUEST_CONTEXT =
            new ThreadLocal<String[]>();

    private ProxyDiag() {
    }

    /** 开始一条代理请求的追踪上下文；同一线程内的 trace 自动带上 request_id。 */
    public static String beginRequest(String parentId) {
        String id = "px-" + REQUEST_SEQ.incrementAndGet();
        REQUEST_CONTEXT.set(new String[]{id, parentId == null ? "" : parentId});
        return id;
    }

    public static void endRequest() {
        REQUEST_CONTEXT.remove();
    }

    public static String currentRequestId() {
        String[] ctx = REQUEST_CONTEXT.get();
        return ctx == null ? "" : ctx[0];
    }

    public static String currentParentRequestId() {
        String[] ctx = REQUEST_CONTEXT.get();
        return ctx == null ? "" : ctx[1];
    }

    /** 代理事件统一的请求阶段推断（只用于日志，不参与业务判断）。 */
    public static String stageOf(String evt) {
        if (evt == null) return "proxy";
        if (evt.startsWith("manifest_")) return "manifest";
        if (evt.startsWith("variant_")) return "variant";
        if (evt.startsWith("segment_")) return "segment";
        if (evt.startsWith("range_")) return "segment";
        if (evt.startsWith("redirect_")) return "redirect";
        if (evt.startsWith("cookie_")) return "security";
        if (evt.startsWith("proxy_security")) return "security";
        if (evt.startsWith("proxy_decision")) return "decision";
        if (evt.startsWith("proxy_fallback")) return "fallback";
        return "media";
    }

    /** 注册/注销出口（null 表示断开）。 */
    public static void setSink(Sink next) {
        sink = next;
    }

    public static void setTraceSink(TraceSink next) {
        traceSink = next;
    }

    public static boolean hasSink() {
        return sink != null;
    }

    /**
     * 发送一条结构化的代理管道事件。fields 的键与值必须由调用方保证不含
     * URL/路径/查询/Cookie；这里仍做一次键过滤与长度截断，作为最后一道防线。
     */
    public static void trace(String evt, java.util.Map<String, String> fields) {
        final TraceSink s = traceSink;
        if (s == null || evt == null || evt.isEmpty()) return;
        try {
            java.util.Map<String, String> safe = new java.util.LinkedHashMap<>();
            if (fields != null) {
                for (java.util.Map.Entry<String, String> e : fields.entrySet()) {
                    String k = e.getKey();
                    String v = e.getValue();
                    if (k == null || v == null) continue;
                    String lower = k.toLowerCase(java.util.Locale.ROOT);
                    if (lower.contains("url") || lower.contains("cookie") || lower.contains("authorization")
                            || lower.contains("token") || lower.contains("secret") || lower.contains("path")
                            || lower.contains("query")) continue;
                    if (v.length() > 160) v = v.substring(0, 160);
                    if (v.toLowerCase(java.util.Locale.ROOT).contains("://")) continue;
                    safe.put(k, v);
                }
            }
            // 统一追踪上下文：request_id / parent_request_id / source_id / stage / mode。
            String rid = currentRequestId();
            if (!rid.isEmpty() && !safe.containsKey("request_id")) safe.put("request_id", rid);
            String parent = currentParentRequestId();
            if (!parent.isEmpty() && !safe.containsKey("parent_request_id")) {
                safe.put("parent_request_id", parent);
            }
            if (!safe.containsKey("source_id")) safe.put("source_id", "proxy");
            if (!safe.containsKey("request_stage")) safe.put("request_stage", stageOf(evt));
            if (!safe.containsKey("proxy_mode")) safe.put("proxy_mode", "proxy");
            String ms = safe.get("ms");
            if (ms != null && !safe.containsKey("duration_ms")) safe.put("duration_ms", ms);
            String bytes = safe.get("bytes");
            if (bytes != null && !safe.containsKey("byte_count")) safe.put("byte_count", bytes);
            String out = safe.get("outcome");
            if (out == null) {
                if (evt.endsWith("_request")) {
                    safe.put("outcome", "unobserved");
                } else if ("media_pipeline_error".equals(evt) || "redirect_rejected".equals(evt)) {
                    safe.put("outcome", "failed");
                } else {
                    int status = parseInt(safe.get("status"), 0);
                    safe.put("outcome", status >= 400 ? "failed" : "success");
                }
            } else if ("blocked".equals(out)) {
                safe.put("outcome", "failed");
            } else if ("request".equals(out)) {
                safe.put("outcome", "unobserved");
            } else if (!isOutcome(out)) {
                safe.put("outcome", "unobserved");
            }
            s.onProxyTrace(evt, safe);
        } catch (Throwable ignored) {
            // 诊断永不参与业务判断
        }
    }

    /** 供调用方构造简单字段表的便捷方法。 */
    public static java.util.Map<String, String> fields() {
        return new java.util.LinkedHashMap<>();
    }

    private static int parseInt(String value, int fallback) {
        try {
            return value == null ? fallback : Integer.parseInt(value);
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    private static boolean isOutcome(String value) {
        return "success".equals(value) || "failed".equals(value)
                || "not_applicable".equals(value) || "not_tested".equals(value)
                || "unobserved".equals(value);
    }

    public static void master(String url, long bytes, int variantCount, long ms) {
        emit(EVT_MASTER, url, 200, bytes, variantCount, ms, false, false, false, false, "-");
    }

    public static void variant(String url, long bytes, int segments, long ms,
                               boolean hasMap, boolean hasKey, boolean byterange) {
        emit(EVT_VARIANT, url, 200, bytes, segments, ms, false, hasMap, hasKey, byterange, "-");
    }

    public static void segment(String url, int status, long bytes, long ms,
                              boolean hasRange, String ctClass) {
        emit(EVT_SEGMENT, url, status, bytes, 0, ms, hasRange, false, false, false, ctClass);
    }

    private static void emit(String evt, String url, int status, long bytes, int count, long ms,
                            boolean range, boolean hasMap, boolean hasKey, boolean byterange,
                            String ctClass) {
        final Sink s = sink;
        if (s == null) {
            return;
        }
        try {
            s.onProxyEvent(evt, hostOf(url), status, bytes, count, ms,
                    range, hasMap, hasKey, byterange, ctClass);
        } catch (Throwable ignored) {
            // 诊断永远不能影响代理：任何异常都在这里终止
        }
    }

    /** 只取主机名（小写、无端口、无 path/query）；解析失败返回空串。 */
    public static String hostOf(String url) {
        if (url == null || url.isEmpty()) {
            return "";
        }
        try {
            URI uri = URI.create(url);
            String host = uri.getHost();
            return host == null ? "" : host.toLowerCase(java.util.Locale.ROOT);
        } catch (Throwable ignored) {
            return "";
        }
    }

    /** 清单标签快速判定：只在 variant 事件上用一次，逐个 indexOf，不解析、不改写。 */
    public static boolean containsTag(String manifest, String tag) {
        return manifest != null && tag != null && manifest.contains(tag);
    }

    /** Content-Type → 粗类别（不输出原始头，避免把站点特征写进诊断）。 */
    public static String ctClassOf(String contentType) {
        if (contentType == null) {
            return "other";
        }
        String ct = contentType.toLowerCase(java.util.Locale.ROOT);
        if (ct.contains("mp2t")) {
            return "ts";
        }
        if (ct.contains("mp4")) {
            return "mp4";
        }
        return "other";
    }
}
