package com.m3catvod.catvod;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.File;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.InetAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicBoolean;

/** Plain-JVM self-test for SpiderJarManager cache, checksum and cancellation paths. */
public final class SpiderJarManagerSelfTest {
    private static int failed = 0;
    private static final List<String> passed = new ArrayList<>();

    public static void main(String[] args) throws Exception {
        byte[] jar = ("PK" + (char) 3 + (char) 4 + "mazha-p10e-jar-v1")
                .getBytes(StandardCharsets.ISO_8859_1);
        byte[] jar2 = ("PK" + (char) 3 + (char) 4 + "mazha-p10e-jar-v2")
                .getBytes(StandardCharsets.ISO_8859_1);
        final byte[][] served = {jar};
        final int[] hits = {0};
        HttpServer server = HttpServer.create(
                new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
        server.createContext("/spider.jar", (HttpExchange exchange) -> {
            hits[0]++;
            byte[] body = served[0];
            exchange.getResponseHeaders().add("Content-Type", "application/java-archive");
            exchange.sendResponseHeaders(200, body.length);
            try (OutputStream out = exchange.getResponseBody()) {
                out.write(body);
            }
        });
        server.start();
        File cache = Files.createTempDirectory("mazha-p10e-jars").toFile();
        try {
            String url = "http://127.0.0.1:" + server.getAddress().getPort() + "/spider.jar";
            String sha = sha256(jar);
            String md5 = md5(jar);
            SpiderJarManager manager = new SpiderJarManager(cache, true);
            List<String> phases = new ArrayList<>();
            SpiderJarManager.Result first = manager.ensure(
                    url + ";md5;" + md5 + ";sha256;" + sha,
                    (phase, done, total, message) -> phases.add(phase),
                    null);
            check("fresh download succeeds", first.ok, first.error);
            check("fresh download reports path and bytes", first.file.isFile() && first.bytes == jar.length, "");
            check("sha256 captured", sha.equals(first.sha256), sha);
            check("fresh download emits ready", phases.contains("ready"), phases.toString());

            SpiderJarManager.Result cached = manager.ensure(
                    url + ";sha256;" + sha, null, null);
            check("checksum cache hit", cached.ok && cached.fromCache, cached.error);
            check("cache hit reports original file", first.file.equals(cached.file), "");

            AtomicBoolean cancelled = new AtomicBoolean(true);
            SpiderJarManager.Result cancelledResult = manager.ensure(url, null, cancelled);
            check("pre-cancelled download refused", !cancelledResult.ok
                    && "cancelled".equals(cancelledResult.error), cancelledResult.error);

            SpiderJarManager.Result mismatch = manager.ensure(
                    url + ";sha256;" + repeat('0', 64), null, null);
            check("wrong sha rejected", !mismatch.ok
                    && mismatch.error != null && mismatch.error.contains("sha256-mismatch"), mismatch.error);
            SpiderJarManager.Result afterFailure = manager.ensure(
                    url + ";sha256;" + sha, null, null);
            check("failed update keeps previous cache",
                    afterFailure.ok && afterFailure.fromCache && first.file.isFile(), afterFailure.error);

            served[0] = jar2;
            String sha2 = sha256(jar2);
            SpiderJarManager.Result updated = manager.ensure(
                    url + ";sha256;" + sha2, null, null);
            check("new checksum downloads new version", updated.ok && !updated.fromCache
                    && sha2.equals(updated.sha256), updated.error);
            check("different version file", !updated.file.equals(first.file), "");

            String spec2 = url + ";sha256;" + sha2;
            int hitsBefore = hits[0];
            SpiderJarManager.Result cached2 = manager.ensure(spec2, null, null, false);
            check("force=false uses cached jar", cached2.ok && cached2.fromCache
                    && hits[0] == hitsBefore, cached2.error);
            SpiderJarManager.Result forced = manager.ensure(spec2, null, null, true);
            check("force=true bypasses cache and redownloads",
                    forced.ok && !forced.fromCache && hits[0] == hitsBefore + 1, forced.error);
            served[0] = jar;
            SpiderJarManager.Result rejectedRefresh = manager.ensure(spec2, null, null, true);
            check("failed forced refresh rejects mismatch", !rejectedRefresh.ok, "");
            SpiderJarManager.Result keptAfterRefresh = manager.ensure(spec2, null, null, false);
            check("failed forced refresh keeps previous jar",
                    keptAfterRefresh.ok && keptAfterRefresh.fromCache && forced.file.isFile(), keptAfterRefresh.error);
            int evicted = manager.evictAll();
            File[] leftAfterEvict = manager.root().listFiles();
            check("evictAll removes cached jars",
                    evicted > 0 && (leftAfterEvict == null || leftAfterEvict.length == 0),
                    "evicted=" + evicted);

            SpiderJarManager strict = new SpiderJarManager(cache, false);
            SpiderJarManager.Result loopback = strict.ensure(url + "?fresh=1", null, null);
            check("production manager rejects loopback", !loopback.ok
                    && loopback.error != null && loopback.error.contains("blocked address"), loopback.error);

            SpiderJarManager.Result malformed = manager.ensure(
                    "http://example.com/spider.jar;sha256;not-hex", null, null);
            check("malformed sha rejected", !malformed.ok
                    && "malformed-sha256".equals(malformed.error), malformed.error);
        } finally {
            server.stop(0);
            deleteTree(cache);
        }
        System.out.println("SpiderJarManagerSelfTest: " + passed.size() + " passed, " + failed + " failed");
        if (failed > 0) System.exit(1);
    }

    private static void check(String name, boolean ok, String detail) {
        if (ok) {
            passed.add(name);
        } else {
            failed++;
            System.out.println("FAIL " + name + " " + detail);
        }
    }

    private static String sha256(byte[] bytes) throws Exception {
        return hex(MessageDigest.getInstance("SHA-256").digest(bytes));
    }

    private static String md5(byte[] bytes) throws Exception {
        return hex(MessageDigest.getInstance("MD5").digest(bytes));
    }

    private static String hex(byte[] bytes) {
        StringBuilder out = new StringBuilder(bytes.length * 2);
        for (byte b : bytes) out.append(String.format("%02x", b & 0xff));
        return out.toString();
    }

    private static String repeat(char c, int count) {
        StringBuilder out = new StringBuilder(count);
        for (int i = 0; i < count; i++) out.append(c);
        return out.toString();
    }

    private static void deleteTree(File file) {
        File[] children = file.listFiles();
        if (children != null) for (File child : children) deleteTree(child);
        file.delete();
    }
}
