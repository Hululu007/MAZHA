# P10-E 本地兼容夹具

这些文件只用于 P10-E 运行时兼容验收，不含真实站点、账号或播放地址。

| 文件 | 验证能力 |
|---|---|
| `tv.json` | 统一配置入口；HTTP JSON/XML、Type4 模板、FongMi JS、JAR Spider、解析器、M3U/TXT/JSON 直播 |
| `site-http.json` | type1 HTTP JSON 站点（首页、分类、详情、搜索、播放） |
| `site-xml.xml` | type0 HTTP XML 站点 |
| `spider.js` | FongMi QuickJS ES module 站点；读取外部 `ext.json` |
| `ext.json` | 外部 ext 解析（HTTP + Base64 + 站点独立） |
| `p10e-spider.jar` | 站点独立 JAR Spider（`com.github.catvod.spider.P10ESpider`） |
| `p10e-global.jar` | 全局 spider JAR，提供 `JsonP10E`（type2）与 `MixP10E`（type3）扩展解析器 |
| `parse.json` | type1 JSON 解析器 |
| `live.m3u` / `live.txt` / `live.json` | M3U / TXT / JSON 直播清单 |
| `P10E Live Spider` | `tv.json` 中 `api: csp_P10ESpider` 直播 Spider 条目（验证 liveContent JSON + EPG） |
| `epg.xml` | XMLTV 节目单 |
| `P10ESpider.java` | 站点 JAR 夹具源码 |
| `parser-src/` | 全局 JAR 解析器夹具源码（`JsonP10E.java` / `MixP10E.java`） |

## JAR 夹具复现

`P10ESpider` 只继承宿主已有的 `com.github.catvod.crawler.Spider`，所有链路由 `CatVodEngine`
的 `DexClassLoader` 实际执行：

```powershell
# 以 JDK 21 编译到 Java 8 字节码（宿主 kernel 类为 class version 65）
# 注意 -source 8 -target 8 兼容 JDK21 javac 读取高版本宿主 class
javac -encoding UTF-8 -source 8 -target 8 \
  -cp "<M3CatVod>/build/kernel/intermediates/javac/release/compileReleaseJavaWithJavac/classes;<android-sdk>/platforms/android-36/android.jar" \
  -d classes P10ESpider.java
# d8 生成 classes.dex，再装成 JAR
d8 --min-api 24 --output dex classes/com/github/catvod/spider/P10ESpider.class
jar --create --file p10e-spider.jar -C dex classes.dex
```

全局解析器夹具（无需 Android 依赖）：

```powershell
javac -encoding UTF-8 -source 8 -target 8 -d classes parser-src/JsonP10E.java parser-src/MixP10E.java
d8 --min-api 24 --output dex classes/com/github/catvod/parser/*.class
jar --create --file p10e-global.jar -C dex classes.dex
```

校验值（`tv.json` 的 `spider` / `jar` 字段同时给出 MD5 与 SHA-256）：

- `p10e-spider.jar`
  - MD5: `3886143c1a36b0fcdf7fb43e4c799c7e`
  - SHA-256: `325e8596957617e7204a1d227653ba16e737e627b274b8e8b4e38cc665ce8f46`
  - 大小: 2030 字节
- `p10e-global.jar`
  - MD5: `943e510cf94e907e85738c4b52173aa2`
  - SHA-256: `2d7907bab54819f5ac600128b8d534f4e519a1bb3a8daf702e611a1ecbf64a33`
  - 大小: 1323 字节

`tv.json` 的 `parses` 用 `url: "P10E"` 匹配全局 JAR 类名
`com.github.catvod.parser.JsonP10E` / `MixP10E`。站点 JAR 的三条播放线路分别给出
`jar1` / `jar2` / `jar3` flag：type1 走 `parse.json`，type2/type3 走全局 JAR 的
`JsonP10E` / `MixP10E`。

## 说明

- 直播源的第一频道首地址 `http://192.0.2.1/dead.m3u8` 是 RFC 5737 保留地址，用于验证
  `CatVodRepository.selectLiveUrl` 跳过不可达线路；第二地址为 Apple 公开 HLS 示例流。
- EPG 节目单覆盖 2026–2027，固定频道 `p10e1` / `p10e2`。
- `p10e_js` 的 `ext` 使用 jsDelivr 的固定 commit URL 指向同目录 `ext.json`；raw GitHub 在移动网络下会长时间超时，改用镜像只为保证外部 ext 真机验收可重复，`ext.json` 内容与相对路径解析能力不变。
- 这些地址只出现在夹具和测试中，不进入生产默认配置。
