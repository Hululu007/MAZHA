package com.m3catvod.catvod;

import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;

import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

/**
 * P10-B1：JS 蜘蛛宿主边界上的纯函数（可脱离 Android/QuickJS 做 JVM 自检）。
 *
 * <p>职责只有三件：
 * <ul>
 *   <li>归一化 {@code detailContent(ids)} 的输入：去空、去首尾空白、按首次出现顺序去重；</li>
 *   <li>归一化 {@code playerContent(flag, id, vipFlags)} 的 flags：null 视为空数组，
 *       丢弃 null 元素，保留原始顺序与字符串内容（不 trim、不去重、不覆盖）；</li>
 *   <li>把多次 {@code detail(id)} 的结果合并成上游约定的 {@code {"list":[...]}}：
 *       保持 ID 顺序与每条结果的条目顺序，单条失败/空结果不会拖垮其它 ID，
 *       全部失败/为空时返回 {@code "{}"}。</li>
 * </ul>
 *
 * <p>调用方 {@code JsSpider} 负责真正的 JS 线程调用与日志打点；这里不做任何网络
 * 或注解依赖，便于用 javac 直接跑自检（与 LogSafeSelfTest 同一套方式）。
 */
final class SpiderPayloads {

    private SpiderPayloads() {}

    static List<String> normalizeIds(List<String> ids) {
        List<String> out = new ArrayList<>();
        if (ids == null) {
            return out;
        }
        Set<String> seen = new LinkedHashSet<>();
        for (String raw : ids) {
            if (raw == null) {
                continue;
            }
            String id = raw.trim();
            if (id.isEmpty()) {
                continue;
            }
            if (seen.add(id)) {
                out.add(id);
            }
        }
        return out;
    }

    static List<String> normalizeVipFlags(List<String> vipFlags) {
        List<String> out = new ArrayList<>();
        if (vipFlags == null) {
            return out;
        }
        for (String flag : vipFlags) {
            if (flag != null) {
                out.add(flag);
            }
        }
        return out;
    }

    /**
     * 合并多次 detail 调用的结果。
     *
     * <p>单 ID 保持旧行为：原样返回该次结果（null/空串统一成 "{}"），不重新编码，
     * 避免改动老站点的畸形 JSON 兼容路径。多 ID 才做解析与 {@code list} 合并；
     * 若某个 ID 的结果不是可识别的 list 形状，跳过它并继续合并其它 ID。
     */
    static String mergeDetailJson(List<String> ids, List<String> rawResults) {
        if (ids == null || ids.isEmpty() || rawResults == null) {
            return "{}";
        }
        if (ids.size() == 1) {
            String single = rawResults.isEmpty() ? null : rawResults.get(0);
            return single == null || single.isEmpty() ? "{}" : single;
        }
        JsonArray merged = new JsonArray();
        int accepted = 0;
        for (int i = 0; i < ids.size(); i++) {
            String raw = i < rawResults.size() ? rawResults.get(i) : null;
            if (raw == null) {
                continue;
            }
            String text = raw.trim();
            if (text.isEmpty() || "{}".equals(text) || "null".equals(text)) {
                continue;
            }
            JsonArray items = extractList(text);
            if (items == null) {
                continue;
            }
            accepted++;
            for (JsonElement item : items) {
                merged.add(item);
            }
        }
        if (accepted == 0) {
            return "{}";
        }
        JsonObject out = new JsonObject();
        out.add("list", merged);
        return out.toString();
    }

    private static JsonArray extractList(String text) {
        try {
            JsonElement parsed = JsonParser.parseString(text);
            if (parsed == null || parsed.isJsonNull()) {
                return null;
            }
            if (parsed.isJsonArray()) {
                return parsed.getAsJsonArray();
            }
            if (parsed.isJsonObject()) {
                JsonObject obj = parsed.getAsJsonObject();
                JsonElement list = obj.get("list");
                if (list != null && list.isJsonArray()) {
                    return list.getAsJsonArray();
                }
            }
        } catch (RuntimeException ignored) {
            // 单条结果损坏：交由调用方按「部分失败」处理，不影响其它 ID。
        }
        return null;
    }

    /** 合并后 list 里的条目数（测试与日志用，不做解析异常传播）。 */
    static int listSize(String raw) {
        if (raw == null || raw.trim().isEmpty() || "{}".equals(raw.trim())) {
            return 0;
        }
        JsonArray items = extractList(raw.trim());
        return items == null ? 0 : items.size();
    }
}
