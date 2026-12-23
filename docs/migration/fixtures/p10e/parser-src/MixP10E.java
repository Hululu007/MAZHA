package com.github.catvod.parser;

import java.util.HashMap;
import java.util.LinkedHashMap;

/** Fixture JAR parser for TVBox parse type 3 (jsonExtMix). */
public class MixP10E {
    private static final String MEDIA =
            "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8";

    public static String parse(LinkedHashMap<String, HashMap<String, String>> jxs,
                               String name, String flag, String url) {
        return "{\"url\":\"" + MEDIA + "\",\"header\":{\"X-P10E-Parser\":\"MixP10E\"}}";
    }
}
