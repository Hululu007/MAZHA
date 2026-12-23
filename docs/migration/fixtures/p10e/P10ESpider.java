package com.github.catvod.spider;

import android.content.Context;

import com.github.catvod.crawler.Spider;

import java.util.HashMap;
import java.util.List;

/**
 * Offline fixture spider for P10-E release verification. It has no network
 * dependencies and proves that a per-site JAR is downloaded, verified, loaded
 * by DexClassLoader, initialized, and dispatched through CatVodEngine.
 */
public class P10ESpider extends Spider {
    private String ext = "";

    @Override
    public void init(Context context, String extend) {
        this.ext = extend == null ? "" : extend;
    }

    @Override
    public String homeContent(boolean filter) {
        return "{\"class\":[{\"type_id\":\"jar1\",\"type_name\":\"P10E JAR 分类\"}],\"filters\":{}}";
    }

    @Override
    public String categoryContent(String tid, String pg, boolean filter, HashMap<String, String> extend) {
        return "{\"page\":1,\"pagecount\":1,\"limit\":20,\"total\":1,"
                + "\"list\":[{\"vod_id\":\"jar-1\",\"vod_name\":\"P10E JAR 测试片\","
                + "\"vod_pic\":\"\",\"vod_remarks\":\"per-site JAR\","
                + "\"type_name\":\"P10E JAR 分类\"}]}";
    }

    @Override
    public String searchContent(String key, boolean quick) {
        return categoryContent("jar1", "1", quick, new HashMap<String, String>());
    }

    @Override
    public String detailContent(List<String> ids) {
        return "{\"list\":[{\"vod_id\":\"jar-1\",\"vod_name\":\"P10E JAR 测试片\","
                + "\"vod_pic\":\"\",\"type_name\":\"P10E JAR 分类\","
                + "\"vod_year\":\"2026\",\"vod_area\":\"sandbox\","
                + "\"vod_remarks\":\"ext=" + ext + "\","
                + "\"vod_content\":\"P10E per-site JAR fixture\","
                + "\"vod_play_from\":\"jar1$$$jar2$$$jar3\","
                + "\"vod_play_url\":\"第1集$https://parse.invalid/jar1"
                + "$$$第1集$https://parse.invalid/jar2"
                + "$$$第1集$https://parse.invalid/jar3\"}]}";
    }

    @Override
    public String playerContent(String flag, String id, List<String> vipFlags) {
        return "{\"parse\":1,\"playUrl\":\"\",\"url\":\"" + id + "\","
                + "\"header\":{\"X-P10E-Jar\":\"1\"}}";
    }

    @Override
    public String liveContent(String url) {
        return "{\"groups\":[{\"name\":\"P10E 直播分组\",\"channels\":["
                + "{\"name\":\"P10E 直播一\",\"urls\":["
                + "\"http://192.0.2.1/dead.m3u8\","
                + "\"https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8\""
                + "]},"
                + "{\"name\":\"P10E 直播二\",\"urls\":["
                + "\"https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8\""
                + "]}]}]}";
    }
}
