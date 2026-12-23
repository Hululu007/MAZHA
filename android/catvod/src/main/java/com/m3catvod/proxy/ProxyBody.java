package com.m3catvod.proxy;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.Locale;
import java.util.zip.GZIPInputStream;
import java.util.zip.InflaterInputStream;

/** 清单正文读取：受上限保护，并按 Content-Encoding 解码 gzip/deflate。 */
final class ProxyBody {

    private ProxyBody() {
    }

    /** 返回 null 表示超过 cap（调用方按 413 处理）。不支持的编码抛 IOException。 */
    static byte[] readManifest(UpstreamTransport.Response response, int cap) throws IOException {
        if (response == null || response.body == null) return new byte[0];
        String encoding = response.header("content-encoding");
        String enc = encoding == null ? "" : encoding.trim().toLowerCase(Locale.ROOT);
        InputStream in = response.body;
        if (enc.contains("gzip")) {
            in = new GZIPInputStream(in);
        } else if (enc.contains("deflate")) {
            in = new InflaterInputStream(in);
        } else if (!enc.isEmpty() && !enc.contains("identity")) {
            throw new IOException("unsupported content-encoding: " + enc);
        }
        ByteArrayOutputStream out = new ByteArrayOutputStream(16 * 1024);
        byte[] buf = new byte[8192];
        int n;
        while ((n = in.read(buf)) > 0) {
            if (out.size() + n > cap) return null;
            out.write(buf, 0, n);
        }
        return out.toByteArray();
    }
}
