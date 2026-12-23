package com.m3catvod.proxy;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.w3c.dom.NodeList;

import java.io.ByteArrayInputStream;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;

import javax.xml.parsers.DocumentBuilderFactory;

/**
 * P10-D：DASH MPD 改写自检（纯 JDK + 本地内存 ProxyRuntime，不访问网络）。
 * 覆盖 BaseURL 层级、模板继承、$Time%05d$ 等变量、SegmentTimeline、
 * SegmentList/SegmentBase 缺省回退、Location 与统一代理 URL 编码。
 */
public final class DashManifestSelfTest {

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

    private static Element child(Element parent, String local) {
        NodeList nodes = parent.getChildNodes();
        for (int i = 0; i < nodes.getLength(); i++) {
            Node n = nodes.item(i);
            if (n.getNodeType() == Node.ELEMENT_NODE && local.equals(n.getLocalName())) {
                return (Element) n;
            }
        }
        return null;
    }

    private static String exact(Document doc, String local) {
        NodeList all = doc.getElementsByTagNameNS("*", local);
        return all.getLength() == 0 ? "" : all.item(0).getTextContent();
    }

    private static Document parse(String xml) throws Exception {
        DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
        f.setNamespaceAware(true);
        return f.newDocumentBuilder().parse(new ByteArrayInputStream(xml.getBytes(StandardCharsets.UTF_8)));
    }

    public static void main(String[] args) throws Exception {
        ProxyRuntime runtime = new ProxyRuntime("127.0.0.1", "dash-manifest-selftest", line -> { });
        check(runtime.start(0), "runtime start");
        try {
            String portPrefix = "http://127.0.0.1:" + runtime.port() + "/proxy?";
            URI mpdUri = new URI("https://cdn.example.com/vod/manifest.mpd");
            Map<String, String> headers = new HashMap<>();
            headers.put("Referer", "https://site.example.com/watch");

            // 1) AdaptationSet 的 SegmentTemplate + SegmentTimeline 继承到每个 Representation，
            //    子级声明的 media 覆盖父级；模板变量与 $$ 必须保留。
            String mpd = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
                    + "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\" type=\"static\">"
                    + "<BaseURL>https://cdn.example.com/vod/</BaseURL>"
                    + "<Period><BaseURL>show/</BaseURL>"
                    + "<AdaptationSet mimeType=\"video/mp4\">"
                    + "<SegmentTemplate timescale=\"1000\" startNumber=\"1\" "
                    + "initialization=\"init-$RepresentationID$.mp4\" "
                    + "media=\"seg-$Number%05d$-$$.m4s\">"
                    + "<SegmentTimeline><S t=\"0\" d=\"1000\" r=\"2\"/></SegmentTimeline>"
                    + "</SegmentTemplate>"
                    + "<Representation id=\"v1\" bandwidth=\"1000\">"
                    + "<SegmentTemplate media=\"alt-$Number%05d$.m4s\"/></Representation>"
                    + "<Representation id=\"v2\" bandwidth=\"2000\"/>"
                    + "</AdaptationSet></Period></MPD>";
            DashManifest.Stats stats = new DashManifest.Stats();
            String out = DashManifest.rewrite(mpd, mpdUri, runtime, headers, stats);
            Document doc = parse(out);
            NodeList reps = doc.getElementsByTagNameNS("*", "Representation");
            eq(2, reps.getLength(), "two representations preserved");
            eq(0, doc.getElementsByTagNameNS("*", "BaseURL").getLength(), "upstream BaseURLs removed");
            eq(4, stats.templateUrls, "template URLs rewritten");
            eq(0, stats.skipped, "no skipped template URLs");

            Element r1 = (Element) reps.item(0);
            Element t1 = child(r1, "SegmentTemplate");
            check(t1 != null, "v1 gets cloned SegmentTemplate");
            eq("1000", t1.getAttribute("timescale"), "timescale inherited");
            check(t1.getAttribute("initialization").startsWith(portPrefix + "do=segment&url="),
                    "v1 init proxied");
            check(t1.getAttribute("initialization").contains("init-$RepresentationID$.mp4"),
                    "RepresentationID template preserved");
            check(t1.getAttribute("media").contains("alt-$Number%05d$.m4s"),
                    "child media overrides parent and preserves format template");
            check(child(t1, "SegmentTimeline") != null, "v1 SegmentTimeline inherited");
            check(t1.getAttribute("media").contains("%2Fvod%2Fshow%2F"),
                    "nested BaseURL resolved before proxying");

            Element r2 = (Element) reps.item(1);
            Element t2 = child(r2, "SegmentTemplate");
            check(t2 != null, "v2 gets cloned SegmentTemplate");
            eq("1000", t2.getAttribute("timescale"), "v2 timescale inherited");
            check(t2.getAttribute("initialization").contains("init-$RepresentationID$.mp4"),
                    "v2 init inherited and proxied");
            check(t2.getAttribute("media").contains("seg-$Number%05d$-$$.m4s"),
                    "v2 media keeps $$ and format specifier");
            check(child(t2, "SegmentTimeline") != null, "v2 SegmentTimeline inherited");
            check(!out.contains("https://cdn.example.com"), "no bare upstream URL remains");

            // 2) 模板含已有百分号编码的 query：只编码一次，代理解码一次后应还原。
            String queryMpd = "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\"><Period>"
                    + "<AdaptationSet mimeType=\"video/mp4\">"
                    + "<SegmentTemplate media=\"seg-$Number$.m4s?token=a%2Fb&amp;x=1\"/>"
                    + "<Representation id=\"q\" bandwidth=\"1\"/>"
                    + "</AdaptationSet></Period></MPD>";
            String qout = DashManifest.rewrite(queryMpd, mpdUri, runtime, null, new DashManifest.Stats());
            Document qdoc = parse(qout);
            Element qrep = (Element) qdoc.getElementsByTagNameNS("*", "Representation").item(0);
            Element qt = child(qrep, "SegmentTemplate");
            String qmedia = qt.getAttribute("media");
            check(qmedia.contains("$Number$"), "plain Number template preserved");
            check(qmedia.contains("%252F"), "pre-encoded percent encoded exactly once");
            check(qmedia.contains("token%3Da%252Fb%26x%3D1"),
                    "query string encoded once in proxy url");

            // 3) SegmentList：Initialization 缺 sourceURL 时回退到具体文件的 BaseURL；
            //    已声明的 media/index 全部改代理。
            String listMpd = "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\"><Period>"
                    + "<AdaptationSet mimeType=\"video/mp4\"><Representation id=\"l\" bandwidth=\"1\">"
                    + "<BaseURL>https://cdn.example.com/video/file.mp4</BaseURL>"
                    + "<SegmentList timescale=\"1000\" duration=\"4000\">"
                    + "<Initialization/><SegmentURL media=\"seg1.m4s\"/>"
                    + "<SegmentURL media=\"seg2.m4s\" index=\"idx2.sidx\"/>"
                    + "</SegmentList></Representation></AdaptationSet></Period></MPD>";
            DashManifest.Stats ls = new DashManifest.Stats();
            String lout = DashManifest.rewrite(listMpd, mpdUri, runtime, null, ls);
            Document ldoc = parse(lout);
            eq(1, ls.baseUrls, "SegmentList default base proxied once");
            eq(3, ls.segmentUrls, "SegmentList media/index rewritten");
            Element lrep = (Element) ldoc.getElementsByTagNameNS("*", "Representation").item(0);
            Element lbase = child(lrep, "BaseURL");
            check(lbase != null && lbase.getTextContent().startsWith(portPrefix + "do=segment&url="),
                    "SegmentList base proxied");
            NodeList segs = ldoc.getElementsByTagNameNS("*", "SegmentURL");
            eq(2, segs.getLength(), "two SegmentURL nodes");
            check(((Element) segs.item(0)).getAttribute("media").startsWith(portPrefix + "do=segment&url="),
                    "SegmentURL media proxied");
            check(((Element) segs.item(1)).getAttribute("index").startsWith(portPrefix + "do=segment&url="),
                    "SegmentURL index proxied");
            NodeList inits = ldoc.getElementsByTagNameNS("*", "Initialization");
            check(inits.getLength() == 1, "Initialization preserved");
            check(((Element) inits.item(0)).getAttribute("sourceURL").isEmpty(),
                    "Initialization without sourceURL uses proxied BaseURL");

            // 4) SegmentBase 单文件：BaseURL 与 Initialization/RepresentationIndex 全部改写。
            String singleMpd = "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\"><Period>"
                    + "<AdaptationSet mimeType=\"audio/mp4\"><Representation id=\"a\" bandwidth=\"1\">"
                    + "<BaseURL>https://cdn.example.com/audio/file.m4a</BaseURL>"
                    + "<SegmentBase indexRange=\"0-100\">"
                    + "<Initialization sourceURL=\"init.m4a\"/>"
                    + "<RepresentationIndex sourceURL=\"index.sidx\"/>"
                    + "</SegmentBase></Representation></AdaptationSet></Period></MPD>";
            DashManifest.Stats ss = new DashManifest.Stats();
            String sout = DashManifest.rewrite(singleMpd, mpdUri, runtime, null, ss);
            Document sdoc = parse(sout);
            eq(2, ss.segmentUrls, "SegmentBase init/index rewritten");
            eq(1, ss.baseUrls, "single-file BaseURL rewritten");
            eq(1, sdoc.getElementsByTagNameNS("*", "BaseURL").getLength(), "single proxied BaseURL");
            check(exact(sdoc, "BaseURL").startsWith(portPrefix + "do=segment&url="),
                    "single media BaseURL proxied");
            NodeList sinits = sdoc.getElementsByTagNameNS("*", "Initialization");
            NodeList sidx = sdoc.getElementsByTagNameNS("*", "RepresentationIndex");
            eq(1, sinits.getLength(), "SegmentBase init exists");
            eq(1, sidx.getLength(), "SegmentBase index exists");
            check(((Element) sinits.item(0)).getAttribute("sourceURL").startsWith(portPrefix + "do=segment&url="),
                    "SegmentBase init proxied");
            check(((Element) sidx.item(0)).getAttribute("sourceURL").startsWith(portPrefix + "do=segment&url="),
                    "SegmentBase index proxied");

            // 5) 目录型 BaseURL 且 SegmentList 缺 media：不得保留未代理 BaseURL，统计 skipped。
            String dirMpd = "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\"><Period>"
                    + "<AdaptationSet mimeType=\"video/mp4\"><Representation id=\"d\" bandwidth=\"1\">"
                    + "<BaseURL>https://cdn.example.com/video/</BaseURL>"
                    + "<SegmentList><Initialization/><SegmentURL/></SegmentList>"
                    + "</Representation></AdaptationSet></Period></MPD>";
            DashManifest.Stats ds = new DashManifest.Stats();
            String dout = DashManifest.rewrite(dirMpd, mpdUri, runtime, null, ds);
            Document ddoc = parse(dout);
            eq(1, ds.skipped, "directory base with missing media counted skipped");
            eq(0, ddoc.getElementsByTagNameNS("*", "BaseURL").getLength(),
                    "directory BaseURL removed rather than leaking upstream");
            check(!dout.contains("https://cdn.example.com"), "no upstream URL in skipped output");

            // 6) Location 改写到 dash 代理；保留原代理能力。
            String locMpd = "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\"><Location>"
                    + "https://cdn2.example.com/manifest.mpd</Location><Period/></MPD>";
            DashManifest.Stats locStats = new DashManifest.Stats();
            String locOut = DashManifest.rewrite(locMpd, mpdUri, runtime, null, locStats);
            Document locDoc = parse(locOut);
            String location = exact(locDoc, "Location");
            eq(1, locStats.manifestUrls, "Location counted");
            check(location.startsWith(portPrefix + "do=mpd&url="), "Location routed to dash proxy");
            check(location.contains("cdn2.example.com%2Fmanifest.mpd"), "Location target encoded once");

            // 7) 拒绝 DOCTYPE（防 XXE / 实体扩展）。
            boolean rejected = false;
            try {
                DashManifest.rewrite("<!DOCTYPE MPD [<!ENTITY x SYSTEM \"file:///etc/passwd\">]>"
                        + "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\"><Period/></MPD>",
                        mpdUri, runtime, null, new DashManifest.Stats());
            } catch (Exception e) {
                rejected = true;
            }
            check(rejected, "DOCTYPE MPD rejected");

            // 8) 非 MPD 文档拒绝。
            boolean nonMpd = false;
            try {
                DashManifest.rewrite("<html><body>x</body></html>", mpdUri, runtime, null,
                        new DashManifest.Stats());
            } catch (Exception e) {
                nonMpd = true;
            }
            check(nonMpd, "non-MPD document rejected");
        } finally {
            runtime.stop();
        }

        System.out.println("DashManifestSelfTest checks=" + checks + " failed=" + failed);
        if (failed > 0) System.exit(1);
    }
}
