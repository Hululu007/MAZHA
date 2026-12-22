package com.m3catvod.catvod;

import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/**
 * P10-B1 纯 JVM 自检：JS 蜘蛛宿主参数归一化与 detail 多 ID 合并。
 *
 * <pre>
 * javac -encoding UTF-8 -cp gson.jar SpiderPayloads.java SpiderPayloadsSelfTest.java
 * java -cp .:gson.jar SpiderPayloadsSelfTest
 * </pre>
 */
public final class SpiderPayloadsSelfTest {

    private static int passed = 0;
    private static int failed = 0;

    public static void main(String[] args) {
        caseNormalizeIds();
        caseNormalizeVipFlags();
        caseSingleDetailPreservesLegacy();
        caseMultiDetailOrderAndPartialFailure();
        caseArrayAndObjectShapes();
        caseAllFailed();
        caseDuplicateIdsCollapse();
        System.out.println("passed=" + passed + " failed=" + failed);
        System.out.println(failed == 0 ? "RESULT=PASS" : "RESULT=FAIL");
        if (failed != 0) {
            System.exit(1);
        }
    }

    private static void caseNormalizeIds() {
        check("null ids -> empty", SpiderPayloads.normalizeIds(null).isEmpty());
        check("empty ids -> empty", SpiderPayloads.normalizeIds(new ArrayList<>()).isEmpty());
        List<String> raw = Arrays.asList(null, "", "   ", " a ", "b", "a", " b ", "c");
        List<String> got = SpiderPayloads.normalizeIds(raw);
        check("trim + drop blank/null + dedupe preserving order",
                got.equals(Arrays.asList("a", "b", "c")));
    }

    private static void caseNormalizeVipFlags() {
        check("null flags -> empty", SpiderPayloads.normalizeVipFlags(null).isEmpty());
        check("empty flags -> empty",
                SpiderPayloads.normalizeVipFlags(new ArrayList<>()).isEmpty());
        List<String> got = SpiderPayloads.normalizeVipFlags(
                Arrays.asList("youku", "", "youku", null, "qq"));
        check("flags keep raw order/content, only drop null",
                got.equals(Arrays.asList("youku", "", "youku", "qq")));
    }

    private static void caseSingleDetailPreservesLegacy() {
        List<String> ids = Arrays.asList("101");
        String raw = "{\"list\":[{\"vod_id\":\"101\",\"vod_name\":\"A\"}]}";
        check("single id raw returned unchanged",
                SpiderPayloads.mergeDetailJson(ids, Arrays.asList(raw)).equals(raw));
        check("single null -> {}",
                SpiderPayloads.mergeDetailJson(ids, Arrays.asList((String) null)).equals("{}"));
        check("single empty -> {}",
                SpiderPayloads.mergeDetailJson(ids, Arrays.asList("")).equals("{}"));
    }

    private static void caseMultiDetailOrderAndPartialFailure() {
        List<String> ids = Arrays.asList("a", "b", "c", "d");
        List<String> results = Arrays.asList(
                "{\"list\":[{\"vod_id\":\"a\",\"vod_name\":\"A\"}]}",
                "", // b 调用失败：返回空
                "{\"error\":\"not detail\"}", // c 形状不识别：跳过
                "{\"list\":[{\"vod_id\":\"d1\"},{\"vod_id\":\"d2\"}]}"
        );
        String merged = SpiderPayloads.mergeDetailJson(ids, results);
        JsonObject root = JsonParser.parseString(merged).getAsJsonObject();
        JsonArray list = root.getAsJsonArray("list");
        check("partial failures skipped, successful items kept",
                list.size() == 3
                        && "a".equals(list.get(0).getAsJsonObject().get("vod_id").getAsString())
                        && "d1".equals(list.get(1).getAsJsonObject().get("vod_id").getAsString())
                        && "d2".equals(list.get(2).getAsJsonObject().get("vod_id").getAsString()));
        check("listSize counts merged items", SpiderPayloads.listSize(merged) == 3);
    }

    private static void caseArrayAndObjectShapes() {
        List<String> ids = Arrays.asList("x", "y");
        String merged = SpiderPayloads.mergeDetailJson(ids, Arrays.asList(
                "[{\"vod_id\":\"x\"}]",
                "{\"data\":{\"list\":[{\"vod_id\":\"y\"}]}}"
        ));
        JsonArray list = JsonParser.parseString(merged).getAsJsonObject().getAsJsonArray("list");
        check("bare array accepted; nested data.list not misread",
                list.size() == 1
                        && "x".equals(list.get(0).getAsJsonObject().get("vod_id").getAsString()));

        String emptyLists = SpiderPayloads.mergeDetailJson(ids, Arrays.asList(
                "{\"list\":[]}", "{\"list\":[]}"
        ));
        check("valid empty list shape stays {list:[]} rather than {}",
                "{\"list\":[]}".equals(emptyLists));
    }

    private static void caseAllFailed() {
        List<String> ids = Arrays.asList("a", "b");
        check("all failed -> {}",
                SpiderPayloads.mergeDetailJson(ids, Arrays.asList("{}", "not-json")).equals("{}"));
        check("fewer raw results than ids is safe",
                SpiderPayloads.mergeDetailJson(ids, Arrays.asList("{\"list\":[{\"vod_id\":\"a\"}]}"))
                        .contains("\"a\""));
    }

    private static void caseDuplicateIdsCollapse() {
        List<String> normalized = SpiderPayloads.normalizeIds(Arrays.asList("101", "101", " "));
        check("duplicate ids collapse to one before calling JS",
                normalized.equals(Arrays.asList("101")));
        String raw = "{\"list\":[{\"vod_id\":\"101\"}]}";
        check("collapsed duplicate returns single raw",
                SpiderPayloads.mergeDetailJson(normalized, Arrays.asList(raw)).equals(raw));
    }

    private static void check(String name, boolean ok) {
        if (ok) {
            passed++;
            return;
        }
        failed++;
        System.out.println("FAIL: " + name);
    }
}
