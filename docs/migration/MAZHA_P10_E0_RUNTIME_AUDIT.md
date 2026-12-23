# MAZHA P10-E0 — TVBox / FongMi 运行层现状审计

日期：2026-12-23  
范围：P10-D 完成后的 `main`，不修改 P9 WIP，不切换生产播放内核。

## A. 基线

| 项 | 实测值 |
|---|---|
| 仓库 / 分支 | `https://github.com/zuopie2024/MAZHA.git` / `main` |
| HEAD = origin/main = ls-remote | `86919e06c941d504c545fa258f0f02bc714eecfa` |
| ahead/behind | `0 / 0` |
| Flutter / Dart | 3.47.8 / 3.13.7 |
| JDK | Temurin 21.0.12.1 |
| Android AGP / compileSdk / targetSdk / minSdk | 9.4.1 / 37 / 37 / 24 |
| Media3 | 1.9.2（`:app` 与视频插件一致；保持为唯一生产播放引擎） |
| Kotlin | Android Gradle 工程内由 Gradle 版本目录统一管理 |
| P9 保护 | `verify_p9.ps1` 结果 `files=27 same=23 diff=4`；未提交、未暂存，P10-E 不触碰 |

P9 DIFF 项：`MainActivity.kt`、`lib/ui/navigation_dock.dart`、`ref_player_stage.dart`、`player_stage.dart`。P10-E 的提交必须逐文件暂存，不复用 P9 文件。

## B. 现状调用链

```
订阅 URL
  └─ CatVodRepository（Dart）
       ├─ 读取配置文本、相对地址补全
       ├─ JS 站 (api 以 .js 结尾 / js:) → Dart JsSiteClient → flutter_js
       └─ 其它 → MethodChannel com.m3catvod/catvod
            └─ CatVodBridge.kt（8 线程 executor）
                 └─ CatVodEngine.java
                      ├─ csp_* → Guard / fallback / gao DexClassLoader
                      ├─ .js → JsSpider.java（QuickJS 1.4.6 单线程）
                      └─ 其它 → 抛错（无 HTTP type 0/1/4 执行器）
播放结果
  └─ PlaybackResolver → ProxyDecisionEngine → ProxySecurity
       → HlsProxy / DashProxy / MediaStreamProxy → Media3
```

现有 P10-D 决策、HLS/DASH 代理、SSRF、Header/Cookie/Range 与诊断链路必须保持。P10-E 只把内容来源层（spider、sites、api、ext、parses、lives、配置）接到这一链路的入口。

## C. 六模块审计矩阵

| 模块 | 已有 | 只是模型 / 声明 | 有入口但未真正执行 | 缺失或阻断 |
|---|---|---|---|---|
| spider | `CatVodEngine.installSpiderJar` 下载、MD5（可选）、备份、DexClassLoader、`Init.init(Context)`、内置 fallback/gao jar | `spider` 仅是配置字符串 | `setConfig` 每次重建会 `destroyAll()`；无站点独立 jar、无 SHA-256 清单、无下载进度/取消/重试、无版本目录与加载诊断 API | SHA-256 校验、不可变版本/原子切换、去重/缓存索引、站点级 ClassLoader 覆盖、安全来源策略、生命周期与卸载审计 |
| sites | `CatVodEngine.sites` 只保存 key/name/api/ext/type；`TvBoxSite` 只含少量字段 | 配置模型未保存 `header/categories/playerType/click/playUrl/style/hide/timeout/changeable`；未知字段丢弃 | `CatVodRepository` 只把 `api/ext` 和少量字段传给内核 | 站点注册表与 `REGISTERED→INITIALIZING→READY→RUNNING→ERROR/DISABLED` 状态机；启用/禁用、错误隔离、请求取消/并发控制、缓存隔离 |
| api | type 3 的 `csp_*` JAR 与 `.js` 路径可执行 | `type 0/1/4` 只有模型 | HTTP 站点进入 CatVodEngine 后抛错；Dart 普通 HTTP 分支只保留旧 MacCMS 逻辑 | 统一 `SpiderRuntimeDispatcher`；type 0 XML / type 1 JSON / type 4 HTTP API 的真实请求与结果转换；Python 运行时明确 BLOCKED |
| ext | `extOf` 处理字符串/JSON 对象，`adaptExt` 特判 Bili；JsSpider 可把 http ext 当规则地址 | 没有统一 ext 模型 | 相对路径只在仓库层补全部分 URL；对象会被提前选字段 | `SpiderExtResolver`：JSON/string/Base64/URL/本地文件/相对路径/站点独立 ext，原始配置 URL 为基准，不记录敏感值 |
| parses | 有 `TvBoxParse` 模型；WebView `Sniffer` / `sniff` 通道存在 | type 0/1/2/3/4 未形成引擎 | 播放失败后未按 flag 选择解析器；JAR 扩展解析/超级解析无运行器 | `ParseEngine`；type 0 WebView 媒体嗅探、type 1 JSON API、type 2/3 JAR、type 4 并行；超时、取消、header、错误分类 |
| lives | `live_parser.dart` 支持 M3U/TXT；`epg_parser.dart` XMLTV/gzip；`loadLive` 入口 | JSON / `groups` / EPG 字段未进统一模型 | `loadLive` 只做列表解析；无直播线路切换/失败重试 | `LiveSourceManager`；JSON、多分组/多线路、Logo、EPG、时区、UA/Origin/Referer/header/ext、直播 Spider API、更新与失效跳过 |

## D. 直接代码证据

- `lib/config/tvbox_config.dart:142-265`：`TvBoxSite` 字段有限；`fromJson` 丢弃未建模字段。
- `lib/config/tvbox_config.dart:267-291`：`TvBoxParse` 只有 `name/type/url`；`TvBoxLive` 只有 `name/url`。
- `android/catvod/src/main/java/com/m3catvod/catvod/CatVodEngine.java:259-307`：`setConfig` 先 `destroyAll()`，仅保存有限字段。
- `CatVodEngine.java:318-350`：`extOf` 从对象中挑单个字段，可能丢扩展信息。
- `CatVodEngine.java:1229-1325`：JAR 下载、MD5 校验、备份/回滚、DexClassLoader 安装；无 SHA-256 必需校验与版本目录。
- `CatVodEngine.java:1524-1560`：`create()` 只分派 `csp_*` 与 `.js`，其余直接错误。
- `lib/catvod/js/js_site_client.dart`：Dart JS 调用入口；`js_site_engine.dart` 用 `flutter_js`；网络桥接和异步行为不足，不能等同完整 QuickJS/FongMi 运行时。
- `android/app/src/main/kotlin/com/m3catvod/CatVodBridge.kt`：现有安全入口是 MethodChannel；P10-E 新能力必须沿用 fail-closed，不绕过 `ProxyDecisionEngine`。
- `lib/catvod/live/live_parser.dart`：仅 M3U/TXT；未发现 JSON 直播解析。
- `lib/catvod/playback_recovery.dart`、`player_view.dart`：失败恢复路线已有，但 parse type 0-4 未接入统一解析引擎。

## E. JS / Python 迁移工程可复用点

1. Dart `js_script_cache.dart` 的脚本文本缓存、`js_host_libs.dart` 的 JS 垫片、`js_site_probe.dart` 的入口探测可作为预取、诊断和回退层；不能代替完整 QuickJS 兼容运行时。
2. 原生已有 FongMi `quickjs` 包装依赖与 `:kernel-quickjs` 模块；E3 可优先复用 `com.github.catvod.crawler.Spider` 兼容调用约定，但须实测 default-export class、`catvod` 模块、Promise、ESM、站点隔离与释放。
3. Python 迁移文档是接口规范而非运行时；当前 Release 无 CPython/QuickJS-Python 运行环境，`.py` 站点与 Python parser 必须显示明确的 `BLOCKED: python_runtime_missing`，不能静默假装支持。
4. 现有 JS/Python 网络桥必须继续遵循 P10-D 的 Header/Cookie/SSRF 策略；不得因兼容性关闭安全策略。

## F. FongMi 能力差距与实施顺序

- **E1**：独立 JAR 管理器（版本、SHA-256、下载取消/重试、原子切换、站点覆盖、诊断、卸载安全）。
- **E2**：完整配置/站点模型、注册与生命周期、隔离与并发控制。
- **E3**：统一 `SpiderRuntimeDispatcher`：JAR（`csp_`）、JS（QuickJS 兼容入口）、HTTP type 0/1/4；`.py` BLOCKED。
- **E4**：`SpiderExtResolver`：字符串/对象/Base64/URL/本地/相对路径/ext 依赖与刷新。
- **E5**：`ParseEngine`：type 0 WebView、type 1 JSON API、type 2/3 JAR、type 4 并行超级解析。
- **E6**：`LiveSourceManager`：M3U/TXT/JSON、分组、多线路、EPG、headers、直播 Spider。
- **E7**：统一配置仓库：下载、编码/JSON、相对路径、依赖解析、缓存、ETag/Last-Modified、手动刷新、失败回滚、版本记录与诊断。
- **E8**：真实配置（饭太硬等）兼容矩阵、Fold6 真机；每个站点记录状态与失败分类。

## G. 结论

P10-E0 结论为 **PARTIAL（审计完成、能力未完成）**：现有项目具备可执行的 JAR/JS 基座与成熟的 Media3/代理链路，但六模块中 `sites/ext/parses/lives` 多为模型或局部实现，`api` 的 HTTP 类型与 `spider` 的版本/覆盖/诊断不足。后续不得把“存在类/字段/入口”当成“运行能力已实现”；每个 PASS 需要真实调用链证据或明确的 Release/Fold6 测试证据。

## H. 风险

1. 动态 JAR 属于可执行代码，必须保留来源记录、SHA-256 与安全策略；不能静默执行任意 URL。
2. JS 运行时必须每站隔离并在销毁时释放 QuickJS/JNI 资源；Release R8 要验证 default export 与类加载。
3. 配置刷新会替换正在使用的 Spider 实例；必须先校验新配置与依赖，失败回滚，不能中断当前播放。
4. 直播/解析器最终媒体必须继续通过 `ProxyDecisionEngine` 与 `ProxySecurity`，不允许绕过 SSRF 或泄漏 Cookie/Authorization。
5. 真实站点/第三方授权不可达时只能记录 BLOCKED，不得用 mock 冒充真机或真实站点 PASS。
