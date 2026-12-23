package com.m3catvod.proxy;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.w3c.dom.NodeList;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.Closeable;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.zip.GZIPOutputStream;

import javax.xml.parsers.DocumentBuilderFactory;

/** P10-D：DashProxy 端到端 JVM 自检（本地回环服务，仅测试开关放行 loopback）。 */
public final class DashProxySelfTest {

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

    private static final String MPD = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
            + "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\" type=\"static\"><Period>"
            + "<AdaptationSet mimeType=\"video/mp4\"><Representation id=\"v\" bandwidth=\"1000\">"
            + "<SegmentTemplate timescale=\"1\" duration=\"4\" initialization=\"init.mp4\" "
            + "media=\"seg-$Number%05d$.m4s\"/></Representation></AdaptationSet></Period></MPD>";

    private static final class Reply {
        final int status;
        final String contentType;
        final byte[] body;
        final boolean gzip;
        final String location;

        Reply(int status, String contentType, String body, boolean gzip, String location) {
            this.status = status;
            this.contentType = contentType;
            this.body = body == null ? new byte[0] : body.getBytes(StandardCharsets.UTF_8);
            this.gzip = gzip;
            this.location = location;
        }
    }

    private static final class Record {
        final String path;
        final String host;
        final String cookie;
        final String auth;
        final String referer;
        final String encoding;
        final String userAgent;

        Record(Map<String, String> h) {
            this.path = h.getOrDefault(":path", "");
            this.host = h.getOrDefault("host", "");
            this.cookie = h.getOrDefault("cookie", "");
            this.auth = h.getOrDefault("authorization", "");
            this.referer = h.getOrDefault("referer", "");
            this.encoding = h.getOrDefault("accept-encoding", "");
            this.userAgent = h.getOrDefault("user-agent", "");
        }
    }

    private static final class MiniServer implements Closeable {
        final ServerSocket server;
        final Thread acceptThread;
        final Map<String, Reply> routes = new ConcurrentHashMap<>();
        final List<Record> records = Collections.synchronizedList(new ArrayList<>());
        volatile boolean running = true;

        MiniServer() throws IOException {
            server = new ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"));
            acceptThread = new Thread(this::acceptLoop, "dash-proxy-selftest-server");
            acceptThread.setDaemon(true);
            acceptThread.start();
        }

        int port() {
            return server.getLocalPort();
        }

        void acceptLoop() {
            while (running) {
                try {
                    Socket socket = server.accept();
                    Thread t = new Thread(() -> serve(socket), "dash-proxy-selftest-conn");
                    t.setDaemon(true);
                    t.start();
                } catch (IOException e) {
                    if (running) {
                        // 测试端口关闭时仅退出
                    }
                }
            }
        }

        void serve(Socket socket) {
            try (Socket s = socket) {
                s.setSoTimeout(5000);
                InputStream in = s.getInputStream();
                String requestLine = readLine(in);
                if (requestLine == null || requestLine.isEmpty()) return;
                String path = requestLine.split(" ")[1];
                Map<String, String> headers = new LinkedHashMap<>();
                String line;
                while ((line = readLine(in)) != null && !line.isEmpty()) {
                    int p = line.indexOf(':');
                    if (p > 0) {
                        headers.put(line.substring(0, p).trim().toLowerCase(Locale.ROOT),
                                line.substring(p + 1).trim());
                    }
                }
                headers.put(":path", path);
                records.add(new Record(headers));
                Reply reply = routes.get(path);
                if (reply == null) reply = new Reply(404, "text/plain", "not found", false, null);
                byte[] body = reply.body;
                byte[] encoded = body;
                if (reply.gzip) {
                    ByteArrayOutputStream bo = new ByteArrayOutputStream();
                    try (GZIPOutputStream gz = new GZIPOutputStream(bo)) {
                        gz.write(body);
                    }
                    encoded = bo.toByteArray();
                }
                StringBuilder head = new StringBuilder();
                head.append("HTTP/1.1 ").append(reply.status).append(" X\r\n");
                head.append("Content-Type: ").append(reply.contentType).append("\r\n");
                head.append("Content-Length: ").append(encoded.length).append("\r\n");
                if (reply.gzip) head.append("Content-Encoding: gzip\r\n");
                if (reply.location != null) head.append("Location: ").append(reply.location).append("\r\n");
                head.append("Connection: close\r\n\r\n");
                OutputStream out = s.getOutputStream();
                out.write(head.toString().getBytes(StandardCharsets.ISO_8859_1));
                out.write(encoded);
                out.flush();
            } catch (IOException ignored) {
                // 单个连接失败不影响后续断言
            }
        }

        Record last(String path) {
            synchronized (records) {
                for (int i = records.size() - 1; i >= 0; i--) {
                    if (records.get(i).path.equals(path)) return records.get(i);
                }
            }
            return null;
        }

        int count() {
            return records.size();
        }

        public void close() {
            running = false;
            try { server.close(); } catch (IOException ignored) { }
        }
    }

    private static String readLine(InputStream in) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        int c;
        while ((c = in.read()) != -1) {
            if (c == '\n') break;
            if (c != '\r') b.write(c);
        }
        if (c == -1 && b.size() == 0) return null;
        return b.toString(StandardCharsets.UTF_8);
    }

    private static Map<String, String> params(String target, Map<String, String> headers) {
        Map<String, String> p = new LinkedHashMap<>();
        p.put("url", ProxyUrls.encode(target));
        if (headers != null && !headers.isEmpty()) {
            p.put("h", ProxyUrls.encodeHeaders(headers));
        }
        return p;
    }

    private static String body(ProxyDispatch.Result r) {
        return new String(r.body, StandardCharsets.UTF_8);
    }

    public static void main(String[] args) throws Exception {
        ProxyRuntime runtime = new ProxyRuntime("127.0.0.1", "dash-proxy-selftest", line -> { });
        check(runtime.start(0), "runtime start");
        MiniServer server = new MiniServer();
        DashProxy.setAllowLoopbackForTest(false);
        try {
            String base = "http://127.0.0.1:" + server.port();
            server.routes.put("/manifest.mpd", new Reply(200, "application/dash+xml", MPD, false, null));
            server.routes.put("/manifest-gzip.mpd", new Reply(200, "application/dash+xml", MPD, true, null));
            server.routes.put("/forbidden.mpd", new Reply(403, "text/plain", "no", false, null));
            server.routes.put("/html.mpd", new Reply(200, "text/html", "<html><body>nope</body></html>", false, null));
            server.routes.put("/redirect.mpd", new Reply(302, "text/plain", "", false,
                    "http://localhost:" + server.port() + "/manifest.mpd"));

            // 生产开关（测试态）关闭时 loopback 必须被 SSRF 拒绝，不发生网络请求。
            ProxyDispatch.CancelToken token = new ProxyDispatch.CancelToken();
            int before = server.count();
            ProxyDispatch.Result blocked = DashProxy.handle(
                    params(base + "/manifest.mpd", null), token, runtime);
            eq(403, blocked.status, "loopback blocked with production policy");
            eq(before, server.count(), "blocked request never reached server");

            DashProxy.setAllowLoopbackForTest(true);

            // 正常 MPD：200 / 正确 Content-Type / 所有媒体 URL 改写为本地 segment 代理。
            ProxyDispatch.Result ok = DashProxy.handle(params(base + "/manifest.mpd", null), token, runtime);
            eq(200, ok.status, "valid MPD returns 200");
            eq(DashManifest.CONTENT_TYPE, ok.contentType, "DASH content type");
            String xml = body(ok);
            DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
            f.setNamespaceAware(true);
            Document doc = f.newDocumentBuilder().parse(new ByteArrayInputStream(xml.getBytes(StandardCharsets.UTF_8)));
            NodeList reps = doc.getElementsByTagNameNS("*", "Representation");
            eq(1, reps.getLength(), "one representation");
            Element rep = (Element) reps.item(0);
            Element tpl = null;
            NodeList kids = rep.getChildNodes();
            for (int i = 0; i < kids.getLength(); i++) {
                Node n = kids.item(i);
                if (n.getNodeType() == Node.ELEMENT_NODE && "SegmentTemplate".equals(n.getLocalName())) {
                    tpl = (Element) n;
                }
            }
            check(tpl != null, "SegmentTemplate present");
            String init = tpl == null ? "" : tpl.getAttribute("initialization");
            String media = tpl == null ? "" : tpl.getAttribute("media");
            String proxyPrefix = "http://127.0.0.1:" + runtime.port() + "/proxy?do=segment&url=";
            check(init.startsWith(proxyPrefix), "initialization proxied");
            check(media.startsWith(proxyPrefix), "media template proxied");
            String serverPrefix = "url=http%3A%2F%2F127.0.0.1%3A" + server.port() + "%2F";
            check(init.contains(serverPrefix + "init.mp4&") || init.endsWith(serverPrefix + "init.mp4"),
                    "init URL resolved relative to MPD");
            check(media.contains(serverPrefix + "seg-$Number%05d$.m4s&") || media.endsWith(serverPrefix + "seg-$Number%05d$.m4s"),
                    "media template keeps $Number%05d$");
            check(!xml.contains("http://127.0.0.1:" + server.port() + "/init.mp4"),
                    "no raw init URL in rewritten MPD");

            // 头部：同源 Referer 时 Cookie/Authorization 允许；Accept-Encoding 强制 identity。
            Map<String, String> headers = new LinkedHashMap<>();
            headers.put("Referer", base + "/page.html");
            headers.put("Cookie", "sid=abc");
            headers.put("Authorization", "Bearer xyz");
            headers.put("User-Agent", "dash-selftest-agent");
            ProxyDispatch.Result auth = DashProxy.handle(
                    params(base + "/manifest.mpd", headers), token, runtime);
            eq(200, auth.status, "authenticated MPD returns 200");
            Record authRec = server.last("/manifest.mpd");
            check(authRec != null && "sid=abc".equals(authRec.cookie), "same-origin cookie forwarded");
            check(authRec != null && "Bearer xyz".equals(authRec.auth), "same-origin authorization forwarded");
            check(authRec != null && "dash-selftest-agent".equals(authRec.userAgent),
                    "site User-Agent forwarded");
            check(authRec != null && "identity".equalsIgnoreCase(authRec.encoding),
                    "manifest request forces Accept-Encoding identity");

            // 跨站 Referer 的凭据不得发给媒体来源（严格按 Referer host 作用域）。
            Map<String, String> cross = new LinkedHashMap<>();
            cross.put("Referer", "https://site.example.com/watch");
            cross.put("Cookie", "sid=abc");
            ProxyDispatch.Result crossResult = DashProxy.handle(
                    params(base + "/manifest.mpd", cross), token, runtime);
            eq(200, crossResult.status, "cross-referer request still fetched manifest");
            Record crossRec = server.last("/manifest.mpd");
            check(crossRec != null && crossRec.cookie.isEmpty(), "cross-referer cookie stripped");

            // 302 → 另一个 Host（localhost）：第二跳必须重新判定并剥离 Cookie/Authorization。
            int beforeRedirect = server.count();
            Map<String, String> redir = new LinkedHashMap<>();
            redir.put("Referer", base + "/page.html");
            redir.put("Cookie", "sid=abc");
            redir.put("Authorization", "Bearer xyz");
            ProxyDispatch.Result redirResult = DashProxy.handle(
                    params(base + "/redirect.mpd", redir), token, runtime);
            eq(200, redirResult.status, "redirected MPD fetched");
            List<Record> snapshot;
            synchronized (server.records) {
                snapshot = new ArrayList<>(server.records.subList(beforeRedirect, server.records.size()));
            }
            Record hop1 = null, hop2 = null;
            for (Record r : snapshot) {
                if (r.path.equals("/redirect.mpd")) hop1 = r;
                if (r.path.equals("/manifest.mpd")) hop2 = r;
            }
            check(hop1 != null && "sid=abc".equals(hop1.cookie), "first hop keeps scoped cookie");
            check(hop2 != null && hop2.cookie.isEmpty(), "redirect cross-host drops cookie");
            check(hop2 != null && hop2.auth.isEmpty(), "redirect cross-host drops auth");

            // gzip MPD 必须解压后改写。
            ProxyDispatch.Result gz = DashProxy.handle(params(base + "/manifest-gzip.mpd", null), token, runtime);
            eq(200, gz.status, "gzip MPD returns 200");
            check(body(gz).contains("SegmentTemplate"), "gzip MPD decoded and rewritten");

            // 上游 403 保留真实状态；HTML 错误页与无 MPD 均拒绝。
            ProxyDispatch.Result forbidden = DashProxy.handle(
                    params(base + "/forbidden.mpd", null), token, runtime);
            eq(403, forbidden.status, "upstream 403 preserved");
            check(body(forbidden).contains("upstream returned 403"), "403 body explains upstream status");
            ProxyDispatch.Result html = DashProxy.handle(params(base + "/html.mpd", null), token, runtime);
            eq(502, html.status, "HTML upstream rejected");

            // trace 事件：request/response/rewrite 三阶段 + request_stage。
            final List<String> evts = Collections.synchronizedList(new ArrayList<>());
            final Map<String, String> rewriteFields = new LinkedHashMap<>();
            ProxyDiag.setTraceSink((evt, fields) -> {
                evts.add(evt + "|" + fields.get("media_type")
                        + "|" + fields.get("outcome") + "|" + fields.get("request_stage"));
                if ("manifest_rewrite".equals(evt)) {
                    synchronized (rewriteFields) {
                        rewriteFields.putAll(fields);
                    }
                }
            });
            try {
                ProxyDispatch.Result traced = DashProxy.handle(params(base + "/manifest.mpd", null), token, runtime);
                eq(200, traced.status, "traced request success");
                boolean req = false, resp = false, rewrite = false;
                for (String e : evts) {
                    if (e.equals("manifest_request|dash|unobserved|manifest")) req = true;
                    if (e.startsWith("manifest_response|dash|success|manifest")) resp = true;
                    if (e.startsWith("manifest_rewrite|dash|success|manifest")) rewrite = true;
                }
                check(req, "manifest_request trace");
                check(resp, "manifest_response trace");
                check(rewrite, "manifest_rewrite trace");
                check(rewriteFields.get("template") != null, "manifest_rewrite template field");
                check(rewriteFields.get("segments") != null, "manifest_rewrite segments field");
                check(rewriteFields.get("bases") != null, "manifest_rewrite bases field");
                check(rewriteFields.get("skipped") != null, "manifest_rewrite skipped field");
                check(rewriteFields.get("count") != null, "manifest_rewrite count field");
            } finally {
                ProxyDiag.setTraceSink(null);
            }
        } finally {
            DashProxy.setAllowLoopbackForTest(false);
            server.close();
            runtime.stop();
        }

        System.out.println("DashProxySelfTest checks=" + checks + " failed=" + failed);
        if (failed > 0) System.exit(1);
    }
}
