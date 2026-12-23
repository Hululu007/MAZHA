package com.github.catvod.parser;

import java.util.LinkedHashMap;

/** Fixture JAR parser for TVBox parse type 2 (jsonExt). */
public class JsonP10E {
    private static final String MEDIA =
            "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8";

    public static String parse(LinkedHashMap<String, String> jxs, String url) {
        return "{\"url\":\"" + MEDIA + "\",\"header\":{\"X-P10E-Parser\":\"JsonP10E\"}}";
    }
}
