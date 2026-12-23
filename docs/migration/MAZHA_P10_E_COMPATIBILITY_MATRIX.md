# MAZHA P10-E TVBox / FongMi 配置与运行时兼容矩阵（R1）

- 日期：2026-12-24
- 仓库：`https://github.com/zuopie2024/MAZHA.git`，分支 `main`
- 验收基线：`4e2955eb9282f1dcdabd1a1ae003c8a72510c3e7`（P10-E 实现代码提交前的最新夹具提交）
- 夹具镜像提交：`c848c7eb2976b6376ba9f85c0ff9b5d740193fca`（仅把 JS 外部 `ext.json` 指向 jsDelivr 固定提交镜像）
- 测试机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）；内屏 1856×2160，外屏 968×2376（折叠态切换实测内部渲染 2376×968）
- 最终 APK：versionCode `2522` / versionName `0.1.0` / `41599815` B / SHA-256 `10682DEBD283629130A81260D08C449E4A10C0C112BD112808F6634D7FD6F2BE`
- 状态口径：`PASS` / `PARTIAL` / `BLOCKED` / `NOT TESTED`

证据目录（本机工作区）：`_p10d_work/`；夹具目录：`docs/migration/fixtures/p10e/`。所有真机结论来自 Release APK，自动化结论来自 `flutter test` 与 `flutter analyze`。

## 1. 六模块兼容矩阵

| 能力项 | 实现 / 入口 | 自动化 / 代码证据 | Fold6 真机证据（Release） | 结论 |
|---|---|---|---|---|
| spider：全局 JAR 下载、MD5+SHA-256 校验、缓存、Dex 加载、生命周期、更新 | `SpiderJarManager`、`CatVodEngine.installSpiderJar`、`CatVodEngine.setConfig` 两阶段原子切换 | `SpiderJarManagerSelfTest`：13 passed / 0 failed；P10-E 夹具测试覆盖双哈希与失败保留旧配置 | 2520/2521 冷启动日志 `spider jar ready: url=...p10e-global.jar ... md5=943e... sha256=2d79... size=1323 bytes cache=true`；启动 `config loaded, sites=5` | PASS |
| spider：站点独立 JAR（`jar` 字段、按站点 ClassLoader、卸载） | `TvBoxConfigRepository._resolveJar`（竖线多段、`;md5;...;sha256;...` 保留）、`CatVodEngine.loadSiteLoader`、`siteLoaders` | `Config repository absolutizes fixture per-site jar with hashes`、`Fallback config parser shares relative jar and API normalization` 通过；jar 夹具 `p10e-spider.jar`（2030 B，md5 `3886143c1a36b0fcdf7fb43e4c799c7e`，sha256 `325e8596...ce8f46`） | 日志 `site jar ready: ...p10e-spider.jar ... sha=325e8596957617e7204a1d227653ba16e737e627b274b8e8b4e38cc665ce8f46`；JAR 站首页分类/详情完整（`_p10d_work/p10e_2518_jar_home3.png`、`p10e_2518_jar_cat.png`、`p10e_2518_jar_detail.png`） | PASS |
| sites：完整字段、注册、生命周期、隔离、错误可重试、禁用保持 | `TvBoxConfig`/`TvBoxSite`（header/categories/playerType/click/playUrl/style/hide/timeout/changeable/filterable/extra 等）、`SiteRegistry`、`CatVodRepository.applyConfig` | 模型与归一化测试通过；`SiteRegistry` 失败后重试、显式禁用仍阻断、移除后恢复、元数据刷新测试通过；`applyConfig` 内核失败回滚测试通过 | 2520/2521 订阅解析「已订阅 5 条」，chooser 显示 5 站点；站源运行时诊断显示各站点探测/状态；JS/JAR 站点首页、分类、详情均正常 | PASS（注：原生 `CatVodEngine.Site` 只持久化 key/name/api/ext/type/jar，其余字段保留在 Dart 模型与内核 JSON 中） |
| api：JAR `csp_`、FongMi QuickJS JS、HTTP type 0/1/4 统一分发 | `CatVodRepository` + `CatVodEngine`（`csp_*`/`.js`）+ `HybridJsSpider`（FongMi QuickJS 优先，legacy 回退）+ `TvBoxHttpSiteRuntime`（type 0 XML、type 1 JSON、type 4 模板） | `HTTP type1 home/category/search/detail and play handoff`、`HTTP type0 XML home and category parsing`、`HTTP type4 template fills category, page and filters`、`JAR site http episode id goes through player and parser` 通过；JS/Hybrid 回归通过 | 2520/2521 五个夹具站均能进入首页/分类/详情；JS 日志 `js runtime=fongmi api=...spider.js`、`home[p10e_js] 416B ... P10E ext:p10e-ext`；JAR 站首页/详情正常 | PASS |
| api：Python（`.py`）运行时 | `lib/catvod/runtime_capability.dart` 运行能力分类 | 能力判定输出 `python_runtime_missing`，UI 诊断显示 BLOCKED | 无 Python 运行时；按 E0 约定不冒充可用 | BLOCKED：`python_runtime_missing` |
| ext：统一解析（JSON 对象/字符串、Base64、URL、本地/相对路径、站点独立 ext、嵌套外部依赖） | `SpiderExtResolver`、`TvBoxConfigRepository.normalizeConfig`、`CatVodRepository._resolveSiteExts` | `Ext resolver resolves URL, inline JSON and base64`、`Ext resolver caches HTTP ext and dedupes concurrent reads`、`Config normalizer keeps ext suffix and resolves nested paths`、`CatVodRepository resolves ext before kernel handoff`、`EPG failure does not block live channels` 等测试通过；HTTP ext 5 分钟缓存 + in-flight 去重 + BOM 去除 + `/` 相对指针 | 2521 日志 `home[p10e_js] ... "vod_remarks":"P10E ext:p10e-ext" ... "vod_content":"FongMi QuickJS fi..."`；分类卡片 chip `P10E ext:p10e-ext`（`p10e_2521_js_cat.png`）；详情 `FongMi QuickJS fixture: p10e-ext` / `P10E ext:p10e-ext`（`p10e_2521_js_detail.png`）；JS 点播播放 `PLAYER state[t6s] ... playing=true ... host=127.0.0.1`（`p10e_2521_js_play.png`） | PASS（注：外部 ext 指针最多递归 2 层，配置仓库的 `dependencies` 仅列举不预下载） |
| parses：统一解析引擎 type 0/1/2/3/4 | `ParseEngine`、`CatVodRepository.player` 的 flag 路由、`CatVodEngine.parseJsonExt` | `ParseEngine accepts a plain-text media URL response`、`ParseEngine type1 falls back to FongMi GET concatenation`、type0/1/4 并发 race 等测试通过；直链捷径仅对未声明站点生效 | 2519/2521 JAR 站三条线路分别走 type1 `parse.json`、type2 `JsonP10E`、type3 `MixP10E`：日志 `player[p10e_jar] flag=jar1/2/3 ... -> 87B parse=1`、`SPIDER life ... key=parse:P10E state=completed result=ok`、Media3 `playing=true host=127.0.0.1`；截图 `p10e_2519_jar1_play2.png`、`p10e_2519_jar2_play2.png`、`p10e_2519_jar3_play.png` | PASS |
| lives：M3U / TXT / JSON、groups、headers、EPG XMLTV+gzip、直播 Spider、失效线路跳过 | `LiveSourceManager`、`live_parser.dart`、`EpgTable`、`CatVodRepository.loadLive/selectLiveUrl`、`LiveView` | M3U 重复频道合并/EXTHTTP JSON、LiveSourceManager M3U+EPG+cache、EPG 失败不阻断频道、Live selector 跳过失效/HTML 路由、原生 liveContent 路由、直播源错误+重试+切换状态等测试通过（`p4_live_view_test.dart` 8 项） | 2521：M3U（2 频道+EPG 2 条）、TXT（3 频道+EPG）、JSON（2 频道+EPG）截图 `p10e_2521_live2.png`、`p10e_2521_txt_state.png`、`p10e_2521_json_state.png`；Live Spider 日志 `live[p10e_jar] 325B`、`SPIDER life ... p10e_jar ... completed ... result=ok`，播放 `PLAYER state[t8s] ... playing=true`（`p10e_2521_live_play3.png`）；离线错误态显示 4 chips+「拉取直播源失败，请重试。」+重试按钮（`p10e_live_offline1/2.png`），恢复数据后点重试加载 TXT 成功（`p10e_live_retry_ok.png`）；外屏折叠切换见矩阵第 3 节 | PASS |
| 统一配置仓库：下载、编码/JSON、相对路径、依赖解析、缓存、ETag/Last-Modified、手动刷新、失败回滚、版本记录 | `TvBoxConfigRepository`、`ConfigSnapshot`、`SubscriptionCrawler` fallback、`normalizeConfig` | 配置仓库/兜底归一化、304 缓存迁移、依赖列表、失败回滚、版本历史/rollback 等测试通过 | 2520/2521 订阅源页面多次成功添加 pinned raw 源并切换站点；解析弹窗耗时 24–49 s 属网络波动；配置归一化修复后 per-site jar/HTTP API/JS ext 全部生效 | PASS（真实站点配置不可达见第 2 节 BLOCKED） |
| P10-D 保持：ProxyDecision、HLS/DASH、Header/Cookie/Range、SSRF、Media3 唯一播放器 | 原有 P10-D 代码路径 + 新来源层汇入 `player()` → `_resolvePlaybackContent` | 既有 P10-D/回归测试包含在 2881 项全量测试中；新增 `JAR site http episode id goes through player and parser` 证明声明站点不绕过内核/解析器 | 所有实机播放日志均经过本地代理 `host=127.0.0.1`，Media3 `init=true playing=true`；未关闭 SSRF/安全决策；未引入 MPV/第二播放器 | PASS |
| Fold6 内外屏折叠切换 | 系统 DeviceStateManager 折叠态切换 + 现有自适应布局 | 不适用（真机项） | 2521/2522 见第 3 节；直播列表 chips 在外屏完整换行（2522 验证） | PASS（系统态切换，非物理合盖） |

## 2. 外部依赖与能力边界

| 项目 | 证据 | 结论 |
|---|---|---|
| 真实配置 `http://www.饭太硬.com/tv` | 本机 HTTP 502；HTTPS TLS 握手失败；不以 mock 代替 | BLOCKED（上游不可达） |
| Python 站点 / Python 解析器 | 无 CPython/QuickJS-Python 运行时；E0 约定 | BLOCKED：`python_runtime_missing` |
| 移动网络访问 raw.githubusercontent.com | 多次 15–49 s 超时/解析失败；d8/配置仍可通过重试成功；jsDelivr 作为外部 ext 固定镜像 | 网络不稳定；ext 5 min 内存缓存 + in-flight 去重缓解；建议后续加持久缓存 |
| 主机 Clash fake-IP + strict TvBoxNetworkGuard | 测试探针中 `raw.githubusercontent.com` 解析为 `198.18.0.6`，被 SSRF guard 以 `安全策略拒绝受限 IPv4 地址 198.18.0.6` 拦截 | 安全策略保持；fake-IP 代理环境需单独白名单/opt-in 设计，未在本次关闭 |
| `TvBoxConfigRepository.dependencies` | 仅列举 global jar / site jar / JS / HTTP ext 依赖，不预下载校验 | PARTIAL（列表能力可用） |
| 外部 ext 依赖递归 | `SpiderExtResolver` 支持 URL 指向下一层 ext，深度 ≤2 | 支持常见场景；更深依赖图未实现 |

## 3. Fold6 真机与折叠切换

| 验收项 | 证据 | 状态 |
|---|---|---|
| 2521 JS 站源：分类卡片 `P10E ext:p10e-ext`、详情 `FongMi QuickJS fixture: p10e-ext`、第1集播放 `playing=true` | `p10e_2521_js_cat.png`、`p10e_2521_js_detail.png`、`p10e_2521_js_play.png` | PASS |
| 2521 JAR 站源：首页/分类/详情；jar1/2/3 三条解析线路播放 | `p10e_2519_jar*` 系列 + 2521 日志 | PASS |
| 2521 直播四源：M3U/TXT/JSON/Live Spider，EPG 2 台/2 条，Live Spider 失效首址回退后播放 | `p10e_2521_live2.png`、`p10e_2521_txt_state.png`、`p10e_2521_json_state.png`、`p10e_2521_spider.png`、`p10e_2521_live_play3.png` | PASS |
| 直播错误态：离线冷启动后 4 chips 保留 + 友好错误「拉取直播源失败，请重试。」+ 重试；恢复蜂窝数据后重试加载 TXT（3 频道+EPG） | `p10e_live_offline1.png`、`p10e_live_offline2.png`、`p10e_live_retry_ok.png` | PASS |
| 折叠态 0（外屏）：直播播放中 `wm size 968×2376`，实际画面 2376×968 横屏；内屏→外屏→内屏播放连续（画面计时递增至 01:10） | `p10e_2521_fold_outer.png`、`p10e_2521_fold_inner.png` | PASS |
| 外屏直播列表源 chips 换行（`scrollable:false`）在 2522 验证 | `_p10d_work/p10e_2522_live_outer.png`（968×2376，外屏）显示四个源 chips 完整换行（P10E M3U/TXT/JSON 第一行，P10E Live Spider 第二行），M3U 频道+EPG 已加载；`p10e_2522_live_inner.png` 内屏 1856×2160 回归正常 | PASS |
| 2522 最终版本安装/运行 | `versionCode=2522 versionName=0.1.0` 安装成功；冷启动恢复 `P10E HTTP XML` 首页分类；`cmd device_state state 0/3` 双向切换正常 | PASS |

## 4. 自动化与静态分析

| 项目 | 结果 | 结论 |
|---|---|---|
| `flutter test --no-pub`（全量） | `+2881 ~9: All tests passed!`（exit 0，日志 `_p10d_work/p10e_flutter_test_full_5.log`） | PASS |
| P10-E 专项测试 | `test/p10_e_runtime_compat_test.dart` 32 项通过（在完整套件中）；`test/p4_live_view_test.dart` 8 项通过 | PASS |
| `flutter analyze --no-pub lib test` | 0 errors / 120 warnings / 421 infos（541 issues，均不在 P10-E 文件；日志 `_p10d_work/p10e_analyze_lib_test.log`） | PASS（P10-E 零 issue） |
| 定向 analyze | P10-E/直播/回归文件 `No issues found!` | PASS |
| 原生 Java 自测 | `SpiderJarManagerSelfTest: 13 passed, 0 failed`；`:app:compileReleaseJavaWithJavac` BUILD SUCCESSFUL | PASS |
| Release 构建 | versionCode 2522 / 0.1.0 / `41599815` B / SHA-256 `10682DEBD283629130A81260D08C449E4A10C0C112BD112808F6634D7FD6F2BE` | PASS |

## 5. 证据与复现入口

- 夹具：`docs/migration/fixtures/p10e/{tv.json,README.md,site-http.json,site-xml.xml,spider.js,ext.json,parse.json,live.m3u,live.txt,live.json,epg.xml.gz,epg.xml,p10e-spider.jar,p10e-global.jar,P10ESpider.java,parser-src/**}`
- 固定源（raw 慢网可重试）：`https://raw.githubusercontent.com/zuopie2024/MAZHA/c848c7eb2976b6376ba9f85c0ff9b5d740193fca/docs/migration/fixtures/p10e/tv.json`
- 测试脚本：`flutter test --no-pub test/p10_e_runtime_compat_test.dart test/p4_live_view_test.dart`（Windows 需将 `flutter_js-0.8.7/windows/shared` 加入 PATH）
- Fold6：`adb -s RFCX61NMQQM install -r app-release.apk`；`adb shell cmd device_state state 0/3` 切换外/内屏
- 完整交付报告：`docs/migration/MAZHA_P10_E_TVBOX_FONGMI_COMPATIBILITY_R1.md`

## 6. 结论

- **夹具驱动的六模块与实际运行时链路：PASS**（spider、sites、api、ext、parses、lives、统一配置仓库、P10-D 安全/代理/Media3 保持、Fold6 真机、自动化、Release 构建）。
- **真实第三方配置与 Python 运行时：BLOCKED**（真实配置上游不可达；无 Python 运行时，均有明确分类，不用 mock 冒充）。
- 综合结论：**PARTIAL（固件/夹具兼容 R1 完成；真实配置与 Python 仍 BLOCKED）**。详细 A–Q 见最终交付报告。
