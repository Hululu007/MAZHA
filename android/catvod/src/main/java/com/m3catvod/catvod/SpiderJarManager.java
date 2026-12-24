package com.m3catvod.catvod;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * P10-E1: download/cache/verify external Spider jars.
 *
 * <p>The manager is deliberately independent of Android/DexClassLoader so the
 * cache, checksum and redirect decisions can be exercised by a plain JVM test.
 * {@link CatVodEngine} owns the actual class loaders and calls {@link #ensure}
 * before creating a loader.  A failed install therefore never replaces the
 * previous working jar: the manager keeps the last verified file and only
 * publishes a new file after the checksum and ZIP signature both pass.
 */
public final class SpiderJarManager {
    public interface Listener {
        void onEvent(String phase, long done, long total, String message);
    }

    public static final class Result {
        public final boolean ok;
        public final File file;
        public final String url;
        public final String md5;
        public final String sha256;
        public final String error;
        public final long bytes;
        public final boolean fromCache;

        private Result(boolean ok, File file, String url, String md5, String sha256,
                       String error, long bytes, boolean fromCache) {
            this.ok = ok;
            this.file = file;
            this.url = url;
            this.md5 = md5;
            this.sha256 = sha256;
            this.error = error;
            this.bytes = bytes;
            this.fromCache = fromCache;
        }

        static Result fail(String url, String error) {
            return new Result(false, null, url, null, null, error, 0, false);
        }
    }

    private static final int CONNECT_TIMEOUT_MS = 15_000;
    private static final int READ_TIMEOUT_MS = 30_000;
    private static final long MAX_BYTES = 64L * 1024 * 1024;
    private static final int MAX_REDIRECTS = 5;
    private static final int KEEP_VERSIONS = 3;

    private final File root;
    private final boolean allowPrivate;
    private final Map<String, String> current = new ConcurrentHashMap<>();
    private final Map<String, Result> last = new ConcurrentHashMap<>();

    public SpiderJarManager(File cacheDir) {
        this(cacheDir, false);
    }

    /** allowPrivate is intended for local fixture tests only; production stays strict. */
    public SpiderJarManager(File cacheDir, boolean allowPrivate) {
        this.root = new File(cacheDir, "spider-jars");
        this.allowPrivate = allowPrivate;
    }

    public File root() {
        return root;
    }

    public List<Result> snapshot() {
        return Collections.unmodifiableList(new ArrayList<>(last.values()));
    }

    /** P10-F F2: clear all downloaded jars; active loaders remain usable until reconfig. */
    public synchronized int evictAll() {
        int removed = 0;
        if (root.isDirectory()) {
            File[] files = root.listFiles();
            if (files != null) {
                for (File f : files) removed += deleteTree(f);
            }
        }
        last.clear();
        current.clear();
        return removed;
    }

    private static int deleteTree(File f) {
        if (f == null) return 0;
        int count = 0;
        if (f.isDirectory()) {
            File[] children = f.listFiles();
            if (children != null) {
                for (File child : children) count += deleteTree(child);
            }
        }
        return f.delete() ? count + 1 : count;
    }

    /**
     * Ensure a verified jar exists for a TVBox spider spec.  Supported forms are
     * the existing {@code URL[;md5;HASH]} plus an optional {@code ;sha256;HASH}.
     * Cancellation is checked before and during every download as well as at
     * each redirect hop.
     */
    public Result ensure(String raw, Listener listener, AtomicBoolean cancel) {
        return ensure(raw, listener, cancel, false);
    }

    /**
     * P10-F F2: forceRefresh skips a cached jar hit and conditional metadata so
     * an updated upstream artifact is downloaded and re-verified. The previous
     * current jar stays in place until the new download passes every check.
     */
    public Result ensure(String raw, Listener listener, AtomicBoolean cancel, boolean forceRefresh) {
        String input = raw == null ? "" : raw.trim();
        String expectedSha = null;
        int shaAt = input.toLowerCase(Locale.ROOT).indexOf(";sha256;");
        if (shaAt >= 0) {
            String rest = input.substring(shaAt + ";sha256;".length()).trim();
            int semi = rest.indexOf(';');
            if (semi >= 0) rest = rest.substring(0, semi).trim();
            expectedSha = rest.toLowerCase(Locale.ROOT);
            input = input.substring(0, shaAt).trim();
            if (!isHex(expectedSha, 64)) {
                return remember(Result.fail(input, "malformed-sha256"));
            }
        }
        SpiderJarSpec spec = SpiderJarSpec.parse(input);
        if (!spec.isValid()) {
            return remember(Result.fail(input, "invalid-spec:" + spec.error));
        }
        if (cancel != null && cancel.get()) {
            return remember(Result.fail(spec.url, "cancelled"));
        }
        File dir = new File(root, sha1(spec.url));
        File previous = currentFile(dir);
        // Reuse a verified cache entry.  If a checksum was supplied, verify the
        // file again; this also catches a partially written/corrupted cache.
        if (!forceRefresh && previous != null && previous.isFile() && isZip(previous)) {
            String cachedMd5 = null;
            try {
                cachedMd5 = SpiderJarSpec.md5Of(previous);
            } catch (IOException ignored) {
            }
            String cachedSha = null;
            try {
                cachedSha = sha256Of(previous);
            } catch (IOException ignored) {
            }
            boolean checksumOk = (spec.md5 == null || SpiderJarSpec.matches(spec.md5, cachedMd5))
                    && (expectedSha == null || expectedSha.equals(cachedSha));
            if (checksumOk) {
                Result hit = new Result(true, previous, spec.url, cachedMd5, cachedSha,
                        null, previous.length(), true);
                last.put(spec.url, hit);
                emit(listener, "cache", previous.length(), previous.length(), spec.url);
                return hit;
            }
        }
        try {
            if (!dir.exists() && !dir.mkdirs() && !dir.isDirectory()) {
                return remember(Result.fail(spec.url, "cache-dir-unavailable"));
            }
            File tmp = new File(dir, ".download-" + System.nanoTime() + ".part");
            String etag = null;
            String lastModified = null;
            if (!forceRefresh && previous != null && previous.isFile()) {
                // Lightweight conditional metadata; a 304 reuses the local file.
                File meta = new File(dir, "current.meta");
                if (meta.isFile()) {
                    try {
                        String text = readText(meta);
                        for (String line : text.split("\\n")) {
                            if (line.startsWith("etag=")) etag = line.substring(5).trim();
                            if (line.startsWith("last-modified=")) lastModified = line.substring(14).trim();
                        }
                    } catch (IOException ignored) {
                    }
                }
            }
            Download download = download(spec.url, tmp, etag, lastModified, listener, cancel);
            if (download.notModified && previous != null && previous.isFile()) {
                String md5 = SpiderJarSpec.md5Of(previous);
                String sha = sha256Of(previous);
                if ((spec.md5 != null && !SpiderJarSpec.matches(spec.md5, md5))
                        || (expectedSha != null && !expectedSha.equals(sha))) {
                    deleteQuietly(tmp);
                    return remember(Result.fail(spec.url, "checksum-mismatch-cache"));
                }
                Result hit = new Result(true, previous, spec.url, md5, sha, null,
                        previous.length(), true);
                last.put(spec.url, hit);
                emit(listener, "cache-304", previous.length(), previous.length(), spec.url);
                return hit;
            }
            if (!isZip(tmp)) {
                deleteQuietly(tmp);
                return remember(Result.fail(spec.url, "not-a-jar-zip"));
            }
            String md5 = SpiderJarSpec.md5Of(tmp);
            String sha = sha256Of(tmp);
            if (spec.md5 != null && !SpiderJarSpec.matches(spec.md5, md5)) {
                deleteQuietly(tmp);
                return remember(Result.fail(spec.url, "md5-mismatch"));
            }
            if (expectedSha != null && !expectedSha.equals(sha)) {
                deleteQuietly(tmp);
                return remember(Result.fail(spec.url, "sha256-mismatch"));
            }
            if (cancel != null && cancel.get()) {
                deleteQuietly(tmp);
                return remember(Result.fail(spec.url, "cancelled"));
            }
            File target = new File(dir, sha + ".jar");
            if (!tmp.renameTo(target)) {
                copyFile(tmp, target);
                deleteQuietly(tmp);
            }
            writeCurrent(dir, target, etag, lastModified);
            prune(dir, target);
            Result result = new Result(true, target, spec.url, md5, sha, null,
                    target.length(), false);
            last.put(spec.url, result);
            emit(listener, "ready", target.length(), target.length(), target.getAbsolutePath());
            return result;
        } catch (Throwable error) {
            return remember(Result.fail(spec.url, String.valueOf(error.getMessage())));
        }
    }

    private Result remember(Result result) {
        if (result.url != null) last.put(result.url, result);
        return result;
    }

    private static final class Download {
        boolean notModified;
    }

    private Download download(String url, File target, String etag, String lastModified,
                              Listener listener, AtomicBoolean cancel) throws Exception {
        deleteQuietly(target);
        URL current = new URL(url);
        for (int hop = 0; hop <= MAX_REDIRECTS; hop++) {
            if (cancel != null && cancel.get()) throw new IOException("cancelled");
            rejectUnsafe(current);
            HttpURLConnection connection = (HttpURLConnection) current.openConnection();
            connection.setConnectTimeout(CONNECT_TIMEOUT_MS);
            connection.setReadTimeout(READ_TIMEOUT_MS);
            connection.setInstanceFollowRedirects(false);
            connection.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android) M3CatVod");
            if (etag != null) connection.setRequestProperty("If-None-Match", etag);
            if (lastModified != null) connection.setRequestProperty("If-Modified-Since", lastModified);
            try {
                int code = connection.getResponseCode();
                if (code == 304) {
                    Download result = new Download();
                    result.notModified = true;
                    return result;
                }
                if (code >= 300 && code < 400 && code != 304) {
                    String location = connection.getHeaderField("Location");
                    if (location == null || location.isEmpty()) throw new IOException("redirect without Location");
                    URL next = new URL(current, location);
                    rejectUnsafe(next);
                    current = next;
                    continue;
                }
                if (code / 100 != 2) throw new IOException("HTTP " + code);
                String accept = connection.getHeaderField("Content-Type");
                long total = connection.getContentLengthLong();
                if (total > MAX_BYTES) throw new IOException("jar too large: " + total);
                File dir = target.getParentFile();
                if (dir != null && !dir.exists()) dir.mkdirs();
                long done = 0;
                try (InputStream in = connection.getInputStream();
                     OutputStream out = new FileOutputStream(target)) {
                    byte[] buffer = new byte[8192];
                    int read;
                    while ((read = in.read(buffer)) != -1) {
                        if (cancel != null && cancel.get()) throw new IOException("cancelled");
                        done += read;
                        if (done > MAX_BYTES) throw new IOException("jar exceeds " + MAX_BYTES + " bytes");
                        out.write(buffer, 0, read);
                        if ((done & 0x1FFFF) == 0) emit(listener, "download", done, total, url);
                    }
                    out.flush();
                    if (out instanceof FileOutputStream) ((FileOutputStream) out).getFD().sync();
                }
                emit(listener, "download", done, total, url);
                Download result = new Download();
                return result;
            } finally {
                connection.disconnect();
            }
        }
        throw new IOException("too many redirects");
    }

    private void rejectUnsafe(URL url) throws IOException {
        String protocol = url.getProtocol().toLowerCase(Locale.ROOT);
        if (!protocol.equals("http") && !protocol.equals("https")) {
            throw new IOException("unsupported scheme: " + protocol);
        }
        String host = url.getHost();
        if (host == null || host.isEmpty() || url.getUserInfo() != null) {
            throw new IOException("invalid jar host");
        }
        if (allowPrivate) return;
        InetAddress[] addresses = InetAddress.getAllByName(host);
        if (addresses == null || addresses.length == 0) throw new IOException("host has no address");
        for (InetAddress address : addresses) {
            if (isRestricted(address)) throw new IOException("blocked address: " + address.getHostAddress());
        }
    }

    static boolean isRestricted(InetAddress address) {
        if (address == null || address.isAnyLocalAddress() || address.isLoopbackAddress()
                || address.isLinkLocalAddress() || address.isSiteLocalAddress()
                || address.isMulticastAddress()) return true;
        byte[] raw = address.getAddress();
        if (raw.length == 4) {
            int a = raw[0] & 0xff, b = raw[1] & 0xff;
            return a == 0 || a == 10 || a == 127 || a >= 224
                    || (a == 100 && b >= 64 && b <= 127)
                    || (a == 169 && b == 254)
                    || (a == 172 && b >= 16 && b <= 31)
                    || (a == 192 && b == 168)
                    || (a == 192 && b == 0 && (raw[2] & 0xff) == 0)
                    || (a == 198 && (b == 18 || b == 19));
        }
        if (raw.length == 16) {
            int first = raw[0] & 0xff;
            if ((first & 0xfe) == 0xfc || (first == 0xfe && (raw[1] & 0xc0) == 0x80)) return true;
            if (first == 0xff) return true;
            boolean allZero = true;
            for (int i = 0; i < 10; i++) if (raw[i] != 0) { allZero = false; break; }
            // IPv4-mapped/compatible v6: recurse on the embedded v4 address.
            if (allZero && raw[10] == 0xff && raw[11] == 0xff) {
                byte[] v4 = new byte[]{raw[12], raw[13], raw[14], raw[15]};
                try { return isRestricted(InetAddress.getByAddress(v4)); } catch (Exception ignored) { return true; }
            }
            if (first == 0 && raw[1] == 0) return true;
        }
        return false;
    }

    private File currentFile(File dir) {
        try {
            File meta = new File(dir, "current.meta");
            if (!meta.isFile()) return null;
            String text = readText(meta);
            for (String line : text.split("\\n")) {
                if (line.startsWith("file=")) {
                    File file = new File(line.substring(5).trim());
                    return file.isFile() ? file : null;
                }
            }
        } catch (IOException ignored) {
        }
        return null;
    }

    private void writeCurrent(File dir, File target, String etag, String lastModified) throws IOException {
        File meta = new File(dir, "current.meta");
        File tmp = new File(dir, ".current.meta.tmp");
        StringBuilder sb = new StringBuilder();
        sb.append("file=").append(target.getAbsolutePath()).append('\n');
        if (etag != null) sb.append("etag=").append(etag.replace('\n', ' ')).append('\n');
        if (lastModified != null) sb.append("last-modified=").append(lastModified.replace('\n', ' ')).append('\n');
        try (FileOutputStream out = new FileOutputStream(tmp)) {
            out.write(sb.toString().getBytes(StandardCharsets.UTF_8));
            out.flush();
            out.getFD().sync();
        }
        if (meta.exists()) deleteQuietly(meta);
        if (!tmp.renameTo(meta)) {
            copyFile(tmp, meta);
            deleteQuietly(tmp);
        }
        current.put(target.getParentFile().getName(), target.getName());
    }

    private void prune(File dir, File keep) {
        File[] files = dir.listFiles();
        if (files == null) return;
        List<File> jars = new ArrayList<>();
        for (File f : files) if (f.isFile() && f.getName().endsWith(".jar")) jars.add(f);
        if (jars.size() <= KEEP_VERSIONS) return;
        jars.sort((a, b) -> Long.compare(b.lastModified(), a.lastModified()));
        for (int i = KEEP_VERSIONS; i < jars.size(); i++) {
            if (!jars.get(i).equals(keep)) deleteQuietly(jars.get(i));
        }
    }

    private static boolean isZip(File file) {
        if (file == null || !file.isFile() || file.length() < 4) return false;
        try (InputStream in = new FileInputStream(file)) {
            int a = in.read(), b = in.read();
            return a == 'P' && b == 'K';
        } catch (IOException ignored) {
            return false;
        }
    }

    private static void emit(Listener listener, String phase, long done, long total, String message) {
        if (listener == null) return;
        try {
            listener.onEvent(phase, done, total, message);
        } catch (Throwable ignored) {
        }
    }

    private static void deleteQuietly(File file) {
        try {
            if (file != null && file.exists()) file.delete();
        } catch (Throwable ignored) {
        }
    }

    private static void copyFile(File from, File to) throws IOException {
        try (InputStream in = new FileInputStream(from);
             OutputStream out = new FileOutputStream(to)) {
            byte[] buffer = new byte[8192];
            int read;
            while ((read = in.read(buffer)) != -1) out.write(buffer, 0, read);
            out.flush();
            if (out instanceof FileOutputStream) ((FileOutputStream) out).getFD().sync();
        }
    }

    private static String readText(File file) throws IOException {
        try (InputStream in = new FileInputStream(file)) {
            byte[] data = new byte[(int) Math.min(8192, file.length())];
            int n = 0, r;
            while (n < data.length && (r = in.read(data, n, data.length - n)) != -1) n += r;
            return new String(data, 0, n, StandardCharsets.UTF_8);
        }
    }

    private static boolean isHex(String value, int length) {
        if (value == null || value.length() != length) return false;
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) return false;
        }
        return true;
    }

    private static String sha1(String value) {
        return digest("SHA-1", value.getBytes(StandardCharsets.UTF_8));
    }

    public static String sha256Of(File file) throws IOException {
        MessageDigest digest;
        try {
            digest = MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException e) {
            throw new IOException("SHA-256 unavailable", e);
        }
        try (InputStream in = new FileInputStream(file)) {
            byte[] buffer = new byte[16384];
            int read;
            while ((read = in.read(buffer)) != -1) digest.update(buffer, 0, read);
        }
        return hex(digest.digest());
    }

    private static String digest(String algorithm, byte[] bytes) {
        try {
            return hex(MessageDigest.getInstance(algorithm).digest(bytes));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    private static String hex(byte[] bytes) {
        StringBuilder sb = new StringBuilder(bytes.length * 2);
        for (byte b : bytes) {
            sb.append(Character.forDigit((b >> 4) & 0xF, 16));
            sb.append(Character.forDigit(b & 0xF, 16));
        }
        return sb.toString();
    }
}
