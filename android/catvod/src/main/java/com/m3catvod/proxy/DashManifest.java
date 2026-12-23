package com.m3catvod.proxy;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.w3c.dom.NodeList;

import java.io.ByteArrayInputStream;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.transform.OutputKeys;
import javax.xml.transform.Transformer;
import javax.xml.transform.TransformerFactory;
import javax.xml.transform.dom.DOMSource;
import javax.xml.transform.stream.StreamResult;

/**
 * P10-D DASH MPD 改写器。
 *
 * <p>目标：把 MPD 中所有会被 Media3 实际请求的资源 URL（BaseURL 文件、SegmentTemplate
 * 模板、SegmentList media、Initialization sourceURL、Location）改写成本地代理地址，
 * 同时保留相对地址解析、BaseURL 层级、模板变量（$Number$/$Time$/$RepresentationID$/
 * $Bandwidth$/$SubNumber$）、SegmentTimeline 语义与 XML 命名空间。
 *
 * <p>不处理加密内容本身；加密流量仍按普通字节流经 MediaStreamProxy。
 */
public final class DashManifest {

    public static final String CONTENT_TYPE = "application/dash+xml; charset=utf-8";
    public static final int MAX_MPD_BYTES = 4 * 1024 * 1024;

    private DashManifest() {
    }

    public static final class Stats {
        public int manifestUrls;
        public int segmentUrls;
        public int templateUrls;
        public int baseUrls;
        public int skipped;

        @Override
        public String toString() {
            return "manifestUrls=" + manifestUrls + " segmentUrls=" + segmentUrls
                    + " templateUrls=" + templateUrls + " baseUrls=" + baseUrls
                    + " skipped=" + skipped;
        }
    }

    public static String rewrite(String xml, URI mpdUri, ProxyRuntime runtime,
                                 Map<String, String> headers, Stats stats) throws Exception {
        if (xml == null || xml.trim().isEmpty()) throw new IllegalArgumentException("empty mpd");
        if (stats == null) stats = new Stats();
        DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
        factory.setNamespaceAware(true);
        try { factory.setFeature(javax.xml.XMLConstants.FEATURE_SECURE_PROCESSING, true); } catch (Throwable ignored) {}
        try { factory.setAttribute("http://javax.xml.XMLConstants/property/accessExternalDTD", ""); } catch (Throwable ignored) {}
        try { factory.setAttribute("http://javax.xml.XMLConstants/property/accessExternalSchema", ""); } catch (Throwable ignored) {}
        try { factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true); } catch (Throwable ignored) {}
        try { factory.setFeature("http://xml.org/sax/features/external-general-entities", false); } catch (Throwable ignored) {}
        try { factory.setFeature("http://xml.org/sax/features/external-parameter-entities", false); } catch (Throwable ignored) {}
        try { factory.setXIncludeAware(false); } catch (Throwable ignored) {}
        try { factory.setExpandEntityReferences(false); } catch (Throwable ignored) {}
        DocumentBuilder builder = factory.newDocumentBuilder();
        Document doc = builder.parse(new ByteArrayInputStream(xml.getBytes(StandardCharsets.UTF_8)));
        Element root = doc.getDocumentElement();
        if (root == null || !"MPD".equals(local(root))) {
            throw new IllegalArgumentException("not an MPD document");
        }

        rewriteLocations(root, mpdUri, runtime, headers, stats);

        URI mpdBase = resolveBase(mpdUri, root, stats);
        List<Element> rootTemplates = new ArrayList<>();
        List<Element> rootLists = new ArrayList<>();
        collectInherited(root, rootTemplates, rootLists);
        List<Element> periods = children(root, "Period");
        for (Element period : periods) {
            URI periodBase = resolveBase(mpdBase, period, stats);
            List<Element> inheritedTemplates = new ArrayList<>(rootTemplates);
            List<Element> inheritedLists = new ArrayList<>(rootLists);
            collectInherited(period, inheritedTemplates, inheritedLists);

            List<Element> adaptations = children(period, "AdaptationSet");
            for (Element adapt : adaptations) {
                URI adaptBase = resolveBase(periodBase, adapt, stats);
                List<Element> adaptTemplates = new ArrayList<>(inheritedTemplates);
                List<Element> adaptLists = new ArrayList<>(inheritedLists);
                collectInherited(adapt, adaptTemplates, adaptLists);

                List<Element> reps = children(adapt, "Representation");
                for (Element rep : reps) {
                    URI repBase = resolveBase(adaptBase, rep, stats);
                    // 先解析出有效 BaseURL，再从 Representation 移除原始 URL；
                    // 之后只有需要单文件回退时才插入指向本地代理的新 BaseURL。
                    stripBaseUrls(rep);
                    Element template = firstChild(rep, "SegmentTemplate");
                    if (template == null && !adaptTemplates.isEmpty()) {
                        template = (Element) adaptTemplates.get(adaptTemplates.size() - 1).cloneNode(true);
                        rep.insertBefore(template, rep.getFirstChild());
                    }
                    if (template != null) {
                        for (int i = adaptTemplates.size() - 1; i >= 0; i--) {
                            mergeTemplate(adaptTemplates.get(i), template);
                        }
                    }
                    Element list = firstChild(rep, "SegmentList");
                    if (list == null && !adaptLists.isEmpty()) {
                        list = (Element) adaptLists.get(adaptLists.size() - 1).cloneNode(true);
                        rep.insertBefore(list, rep.getFirstChild());
                    }
                    if (list != null) {
                        for (int i = adaptLists.size() - 1; i >= 0; i--) {
                            mergeListAttributes(adaptLists.get(i), list);
                        }
                    }
                    boolean handled = false;
                    boolean needsBase = false;
                    if (template != null) {
                        rewriteTemplate(template, repBase, runtime, headers, stats);
                        handled = true;
                    }
                    if (list != null) {
                        needsBase = rewriteSegmentList(list, repBase, runtime, headers, stats);
                        handled = true;
                    }
                    // SegmentBase / 单文件 Representation：BaseURL 本身就是媒体 URL。
                    if (!handled) {
                        Element segBase = firstChild(rep, "SegmentBase");
                        boolean segNeedsBase = false;
                        if (segBase != null) {
                            segNeedsBase = rewriteSegmentBase(segBase, repBase, runtime, headers, stats);
                        }
                        URI file = concreteFileBase(repBase);
                        if (file != null) {
                            String proxied = ProxyUrls.segmentUrl(runtime, file.toString(), headers);
                            stripBaseUrls(rep);
                            insertBase(doc, rep, proxied);
                            stats.baseUrls++;
                        } else if (segBase == null || segNeedsBase) {
                            stats.skipped++;
                        }
                    } else if (needsBase) {
                        // SegmentList 缺省 media/index/sourceURL 时按 DASH 语义回退到
                        // Representation 的有效 BaseURL。只有具体文件才能把 BaseURL
                        // 直接改写成代理文件；目录型 BaseURL 属于无法安全代理的形态。
                        URI file = concreteFileBase(repBase);
                        if (file != null) {
                            String proxied = ProxyUrls.segmentUrl(runtime, file.toString(), headers);
                            stripBaseUrls(rep);
                            insertBase(doc, rep, proxied);
                            stats.baseUrls++;
                        } else {
                            stats.skipped++;
                            stripBaseUrls(rep);
                        }
                    } else {
                        // 模板/列表已改成绝对代理 URL，原始 BaseURL 不再需要参与解析。
                        stripBaseUrls(rep);
                    }
                }
                // 继承模板/列表已经复制到每个 Representation，移除原位置避免 Media3 再次使用。
                removeChildren(adapt, "SegmentTemplate", "SegmentList");
                stripBaseUrls(adapt);
            }
            removeChildren(period, "SegmentTemplate", "SegmentList");
            stripBaseUrls(period);
        }
        removeChildren(root, "SegmentTemplate", "SegmentList");
        stripBaseUrls(root);
        removeLocationElements(root);

        Transformer transformer = TransformerFactory.newInstance().newTransformer();
        transformer.setOutputProperty(OutputKeys.ENCODING, "UTF-8");
        transformer.setOutputProperty(OutputKeys.OMIT_XML_DECLARATION, "no");
        java.io.StringWriter writer = new java.io.StringWriter();
        transformer.transform(new DOMSource(doc), new StreamResult(writer));
        return writer.toString();
    }

    private static void collectInherited(Element parent, List<Element> templates, List<Element> lists) {
        for (Element child : children(parent, "SegmentTemplate")) templates.add(child);
        for (Element child : children(parent, "SegmentList")) lists.add(child);
    }

    private static void rewriteLocations(Element root, URI mpdUri, ProxyRuntime runtime,
                                         Map<String, String> headers, Stats stats) {
        for (Element loc : children(root, "Location")) {
            String text = loc.getTextContent();
            URI resolved = resolve(mpdUri, text);
            if (resolved == null || !ProxyUrls.isHttpUri(resolved)) { stats.skipped++; continue; }
            try {
                loc.setTextContent(ProxyUrls.dashManifestUrl(runtime, resolved.toString(), headers));
                stats.manifestUrls++;
            } catch (RuntimeException e) {
                stats.skipped++;
            }
        }
    }

    private static void removeLocationElements(Element root) {
        // Location 已替换成代理 MPD；保留节点让 Media3 在需要刷新 MPD 时仍走代理。
    }

    private static void rewriteTemplate(Element template, URI base, ProxyRuntime runtime,
                                        Map<String, String> headers, Stats stats) {
        for (String name : new String[]{"media", "initialization", "index", "bitstreamSwitching"}) {
            String value = template.getAttribute(name);
            if (value == null || value.trim().isEmpty()) continue;
            String resolved = resolveTemplate(base, value);
            if (resolved == null || !isHttpUrl(resolved)) { stats.skipped++; continue; }
            try {
                template.setAttribute(name,
                        ProxyUrls.segmentTemplateUrl(runtime, resolved, headers));
                stats.templateUrls++;
            } catch (RuntimeException e) {
                stats.skipped++;
            }
        }
    }

    private static boolean rewriteSegmentList(Element list, URI base, ProxyRuntime runtime,
                                              Map<String, String> headers, Stats stats) {
        boolean needsBase = false;
        for (Element init : children(list, "Initialization")) {
            if (isBlank(init.getAttribute("sourceURL"))) needsBase = true;
            else rewriteUrlAttribute(init, "sourceURL", base, runtime, headers, stats);
        }
        for (Element index : children(list, "RepresentationIndex")) {
            if (isBlank(index.getAttribute("sourceURL"))) needsBase = true;
            else rewriteUrlAttribute(index, "sourceURL", base, runtime, headers, stats);
        }
        for (Element seg : children(list, "SegmentURL")) {
            if (isBlank(seg.getAttribute("media"))) needsBase = true;
            else rewriteUrlAttribute(seg, "media", base, runtime, headers, stats);
            if (!isBlank(seg.getAttribute("index"))) {
                rewriteUrlAttribute(seg, "index", base, runtime, headers, stats);
            }
        }
        return needsBase;
    }

    private static boolean rewriteSegmentBase(Element segmentBase, URI base, ProxyRuntime runtime,
                                              Map<String, String> headers, Stats stats) {
        boolean needsBase = false;
        for (Element init : children(segmentBase, "Initialization")) {
            if (isBlank(init.getAttribute("sourceURL"))) needsBase = true;
            else rewriteUrlAttribute(init, "sourceURL", base, runtime, headers, stats);
        }
        for (Element index : children(segmentBase, "RepresentationIndex")) {
            if (isBlank(index.getAttribute("sourceURL"))) needsBase = true;
            else rewriteUrlAttribute(index, "sourceURL", base, runtime, headers, stats);
        }
        return needsBase;
    }

    private static boolean isBlank(String value) {
        return value == null || value.trim().isEmpty();
    }

    private static void insertBase(Document doc, Element rep, String proxied) {
        Element base = doc.createElementNS(rep.getNamespaceURI(), qualified(rep, "BaseURL"));
        base.setTextContent(proxied);
        rep.insertBefore(base, rep.getFirstChild());
    }

    /** 继承 SegmentTemplate 的缺省属性与 SegmentTimeline（子级已声明者优先）。 */
    private static void mergeTemplate(Element parent, Element child) {
        if (parent == null || child == null || parent == child) return;
        mergeMissingAttributes(parent, child);
        if (firstChild(child, "SegmentTimeline") == null) {
            Element timeline = firstChild(parent, "SegmentTimeline");
            if (timeline != null) child.insertBefore(timeline.cloneNode(true), child.getFirstChild());
        }
    }

    /** SegmentList 的属性继承；不合并子级列表，避免把父级的 SegmentURL 复制进子级。 */
    private static void mergeListAttributes(Element parent, Element child) {
        if (parent == null || child == null || parent == child) return;
        mergeMissingAttributes(parent, child);
    }

    private static void mergeMissingAttributes(Element parent, Element child) {
        org.w3c.dom.NamedNodeMap attrs = parent.getAttributes();
        for (int i = 0; i < attrs.getLength(); i++) {
            Node n = attrs.item(i);
            if (n == null || n.getNodeType() != Node.ATTRIBUTE_NODE) continue;
            String name = n.getNodeName();
            if (name == null || name.isEmpty() || name.startsWith("xmlns")) continue;
            if (n.getNamespaceURI() != null) continue;
            if ("id".equals(name) || child.hasAttribute(name)) continue;
            child.setAttribute(name, n.getNodeValue());
        }
    }

    private static void rewriteUrlAttribute(Element element, String attr, URI base,
                                            ProxyRuntime runtime, Map<String, String> headers,
                                            Stats stats) {
        String value = element.getAttribute(attr);
        if (value == null || value.trim().isEmpty()) return;
        URI resolved = resolve(base, value);
        if (resolved == null || !ProxyUrls.isHttpUri(resolved)) {
            stats.skipped++;
            return;
        }
        try {
            element.setAttribute(attr, ProxyUrls.segmentUrl(runtime, resolved.toString(), headers));
            stats.segmentUrls++;
        } catch (RuntimeException e) {
            stats.skipped++;
        }
    }

    private static URI resolveBase(URI parent, Element element, Stats stats) {
        Element b = firstChild(element, "BaseURL");
        if (b == null) return parent;
        String text = b.getTextContent();
        if (text == null || text.trim().isEmpty()) return parent;
        URI resolved = resolve(parent, text);
        if (resolved == null || !ProxyUrls.isHttpUri(resolved)) {
            stats.skipped++;
            return parent;
        }
        return resolved;
    }

    /** 只在 BaseURL 指向具体文件（而非目录/模板目录）时返回，用于 SegmentBase 单文件场景。 */
    private static URI concreteFileBase(URI base) {
        if (base == null) return null;
        String path = base.getPath();
        if (path == null || path.isEmpty() || path.endsWith("/")) return null;
        return base;
    }

    private static void stripBaseUrls(Element parent) {
        removeChildren(parent, "BaseURL");
    }

    private static void removeChildren(Element parent, String... names) {
        List<Element> found = new ArrayList<>();
        NodeList all = parent.getChildNodes();
        for (int i = 0; i < all.getLength(); i++) {
            Node n = all.item(i);
            if (!(n instanceof Element)) continue;
            String ln = local((Element) n);
            for (String name : names) if (name.equals(ln)) found.add((Element) n);
        }
        for (Element e : found) {
            Node p = e.getParentNode();
            if (p != null) p.removeChild(e);
        }
    }

    private static List<Element> children(Element parent, String name) {
        List<Element> out = new ArrayList<>();
        NodeList all = parent.getChildNodes();
        for (int i = 0; i < all.getLength(); i++) {
            Node n = all.item(i);
            if (n instanceof Element && name.equals(local((Element) n))) out.add((Element) n);
        }
        return out;
    }

    private static Element firstChild(Element parent, String name) {
        List<Element> list = children(parent, name);
        return list.isEmpty() ? null : list.get(0);
    }

    private static String local(Element e) {
        String ln = e.getLocalName();
        if (ln != null) return ln;
        String name = e.getNodeName();
        int colon = name == null ? -1 : name.indexOf(':');
        return colon >= 0 ? name.substring(colon + 1) : name;
    }

    private static String qualified(Element like, String name) {
        String prefix = like.getPrefix();
        return prefix == null || prefix.isEmpty() ? name : prefix + ":" + name;
    }

    private static URI resolve(URI base, String ref) {
        if (ref == null) return null;
        String v = ref.trim();
        if (v.isEmpty()) return null;
        try {
            URI r = URI.create(v);
            return base == null ? r : base.resolve(r);
        } catch (Throwable ignored) {
            return null;
        }
    }

    /**
     * 解析带 DASH 模板变量的地址。模板里的 {@code $Number%05d$} 含 {@code %}，
     * 直接交给 {@link URI} 会把 {@code %05} 当非法转义；这里先把变量整体替换成
     * 无害令牌，解析完相对地址后再恢复，保证变量一个字符都不改。
     */
    private static String resolveTemplate(URI base, String ref) {
        if (ref == null) return null;
        String v = ref.trim();
        if (v.isEmpty()) return null;
        List<String> vars = new ArrayList<>();
        String masked = maskTemplateVars(v, vars);
        if (masked == null) return null;
        try {
            URI u = URI.create(masked);
            URI resolved = base == null ? u : base.resolve(u);
            if (resolved == null) return null;
            String out = resolved.toString();
            for (int i = 0; i < vars.size(); i++) {
                out = out.replace(token(vars, i), vars.get(i));
            }
            return out;
        } catch (Throwable ignored) {
            return null;
        }
    }

    private static String maskTemplateVars(String s, List<String> vars) {
        StringBuilder out = new StringBuilder(s.length() + 64);
        int i = 0;
        while (i < s.length()) {
            char c = s.charAt(i);
            if (c == '$' && i + 1 < s.length()) {
                if (s.charAt(i + 1) == '$') {
                    out.append(token(vars, "$$"));
                    i += 2;
                    continue;
                }
                int close = s.indexOf('$', i + 1);
                if (close > i + 1) {
                    String name = s.substring(i + 1, close);
                    if (name.matches("[A-Za-z][A-Za-z0-9]*(?:%0[0-9]+d)?")) {
                        out.append(token(vars, s.substring(i, close + 1)));
                        i = close + 1;
                        continue;
                    }
                }
            }
            out.append(c);
            i++;
        }
        return out.toString();
    }

    private static String token(List<String> vars, String value) {
        int n = vars.size();
        vars.add(value);
        return "zzm3dt" + n + "xzz";
    }

    private static String token(List<String> vars, int index) {
        return "zzm3dt" + index + "xzz";
    }

    private static boolean isHttpUrl(String url) {
        String lower = url.toLowerCase(Locale.ROOT);
        return lower.startsWith("http://") || lower.startsWith("https://");
    }
}
