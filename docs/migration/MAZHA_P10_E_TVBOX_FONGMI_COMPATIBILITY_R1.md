# MAZHA P10-E TVBox / FongMi 配置与运行时兼容 R1 交付报告

- 日期：2026-12-24
- 仓库/分支：`https://github.com/zuopie2024/MAZHA.git` / `main`
- 需求基线：P10-D 完成后的 `main`；本轮实现基于 `4e2955eb9282f1dcdabd1a1ae003c8a72510c3e7`（夹具提交）+ `c848c7eb2976b6376ba9f85c0ff9b5d740193fca`（ext 镜像夹具提交）
- 最终 APK：versionCode `2522` / versionName `0.1.0` / `41599815` B / SHA-256 `10682DEBD283629130A81260D08C449E4A10C0C112BD112808F6634D7FD6F2BE`
- 测试机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`），Release APK
- 状态口径：`PASS` / `PARTIAL` / `BLOCKED` / `NOT TESTED`
- 证据：`_p10d_work/`（本机工作区）；夹具：`docs/migration/fixtures/p10e/`；兼容矩阵：`docs/migration/MAZHA_P10_E_COMPATIBILITY_MATRIX.md`

---

## A. 交付结论与最终判定 — PARTIAL

本轮完成了 TVBox/FongMi 配置层与运行时层的 R1 兼容实现，并在 Release APK + Fold6 真机上用可重复夹具验证了六模块的实际运行链路：

1. **spider**：全局与站点独立 JAR 的下载、md5+sha256 校验、缓存、DexClassLoader 加载、生命周期/卸载与失败保留旧配置（`SpiderJarManager`、`CatVodEngine`）。
2. **sites**：完整 `TvBoxSite`/parse/live 配置模型，`SiteRegistry` 状态机、并发串行化/限流、代际防陈旧、禁用持久化与失败重试。
3. **api**：`csp_` JAR、FongMi QuickJS JS（原生 `HybridJsSpider`）、HTTP type 0/1/4 的统一分发；`.py` 明确 BLOCKED。
4. **ext**：`SpiderExtResolver` 统一解析 JSON/Base64/URL/本地文件/相对路径/嵌套外部指针，并带 HTTP 5 分钟缓存与并发去重。
5. **parses**：`ParseEngine` type 0/1/2/3/4；`player()` 的 flag 路由与直链捷径修正。
6. **lives**：M3U/TXT/JSON、groups、headers、EPG XMLTV+gzip、直播 Spider、失效线路跳过；直播页新增可切换源 chips、错误提示与重试。

**综合结论：PARTIAL**。夹具/固件兼容 R1 的六模块、统一配置仓库、P10-D 安全/代理/Media3 保持、自动化测试、Release APK、Fold6 真机（含内/外屏折叠切换）均为 PASS；真实第三方配置 `http://www.饭太硬.com/tv` 与 Python 运行时为 BLOCKED（原因见 G/H，均未用 mock 冒充 PASS）。

---

## B. 变更范围与提交清单 — PASS

实现代码文件（不含 P9 保护文件）：

- Dart 运行时：`lib/tvbox/{live_source_manager,parse_engine,site_registry,spider_ext_resolver,tvbox_config_repository,tvbox_http_runtime,tvbox_network_guard}.dart`、`lib/catvod/{catvod_api,catvod_repository}.dart`、`lib/catvod/live/{epg_parser,live_parser,live_probe}.dart`、`lib/config/tvbox_config.dart`
- UI：`lib/ui/live/live_view.dart`、`lib/ui/mine/mine_view.dart`
- 原生：`android/catvod/src/main/java/com/m3catvod/catvod/{CatVodEngine,HybridJsSpider,SpiderJarManager}.java`、`android/catvod/src/test/java/com/m3catvod/catvod/SpiderJarManagerSelfTest.java`、`android/kernel/src/main/java/com/github/catvod/utils/PackageAbi.java`、`android/app/src/main/kotlin/com/m3catvod/CatVodBridge.kt`
- 测试：`test/p10_e_runtime_compat_test.dart`、`test/p4_live_view_test.dart`、`test/p5_vod_explore_r4_2_test.dart`、`test/p5_vod_explore_r4_3_test.dart`、`test/r1_1_mine_redesign_test.dart`
- 夹具（已在先前独立提交推送）：`docs/migration/fixtures/p10e/**`（含 `4e2955e` 的 liveContent 夹具与 `c848c7e` 的 jsDelivr ext 镜像）
- 文档：`docs/migration/MAZHA_P10_E_COMPATIBILITY_MATRIX.md`、本报告

**明确未纳入本次提交**：P9 保护/无关工作区改动（`android/app/build.gradle.kts` media3 依赖、`MainActivity.kt`、`lib/ui/navigation_dock.dart`、`ref_player_stage.dart`、`player_stage.dart`、`scrub_preview.dart`、ScrubPlayerBridge、about/surface 致谢调整、P9 测试、roadmap/路图文档等）。未使用 `git add -A` / `reset` / `clean` / `force push`。

---

## C. 六模块兼容结果 — PARTIAL（api 的 Python 子项 BLOCKED）

| 模块 | 结果 | 代码/自动化证据 | 真机证据 |
|---|---|---|---|
| spider（全局+站点独立 JAR） | PASS | `SpiderJarManagerSelfTest` 13 passed/0 failed；双哈希（md5/sha256）、缓存、站点 loader 覆盖、失败保留旧 `dexLoader`；`:app:compileReleaseJavaWithJavac` BUILD SUCCESSFUL | 2520/2521 全局 JAR `cache=true`；per-site JAR `site jar ready ... sha=325e8596...`；JAR 站首页/分类/详情与三条线路播放；`_p10d_work/p10e_2518_jar_*.png`、`p10e_2519_jar{1,2,3}_play*.png` |
| sites（模型/注册/生命周期） | PASS | `TvBoxConfig` 完整字段 + extra 往返；`SiteRegistry` 失败重试/显式禁用/恢复/元数据刷新测试；`applyConfig` 失败回滚测试 | 5 站点 chooser、站源运行时诊断状态；JS/JAR/HTTP 站切换正常；2521 `config loaded, sites=5` |
| api（分发） | PARTIAL | JAR `csp_`、FongMi QuickJS JS、HTTP type 0/1/4 均通过测试与真机；`.py` 无运行时 | JS `js runtime=fongmi`、`home[p10e_js] 416B`；HTTP XML/JSON/Template 站首页正常；`python_runtime_missing` 明确 BLOCKED |
| ext（统一解析） | PASS | URL/内联 JSON/Base64/本地/相对路径/嵌套指针、BOM 去除、HTTP 缓存+并发去重、配置归一化保留 `;suffix` 测试全部通过 | 2521 JS 分类卡片与详情显示 `P10E ext:p10e-ext`（外部 jsDelivr ext 实际解析）；`p10e_2521_js_cat.png`、`p10e_2521_js_detail.png` |
| parses（type 0-4） | PASS | `ParseEngine` 纯文本 URL、type1 GET 回退、type4 并发 race、flag 路由、JAR `playerContent` 路由测试通过 | 2519/2521 JAR 站 jar1→type1、jar2→type2 `JsonP10E`、jar3→type3 `MixP10E`，`SPIDER life ... parse:P10E ... result=ok`，Media3 播放正常 |
| lives（M3U/TXT/JSON/EPG/Spider/回退） | PASS | M3U 多 URL 合并、EXTHTTP JSON、EPG 缓存/失败隔离、Live selector 跳过失效/HTML、直播原生 liveContent 路由、LiveView 8 项 widget 测试（源切换/错误/重试） | 2521 M3U/TXT/JSON/Live Spider 四源全部显示；EPG「2 台 / 2 条」；Live Spider 失效首址回退后播放；离线错误态 + 重试加载成功（截图见 J） |

---

## D. 统一配置仓库与运行时加固 — PASS

- `TvBoxConfigRepository.load(url,{force})`：http/https 限制、条件请求 ETag/Last-Modified、304 缓存迁移、版本 sha256、历史(5 版)与 `rollback()`、失败回退旧缓存（stale 可用）、依赖枚举（global JAR、站点 JAR、JS、HTTP ext）。
- `TvBoxConfigRepository.normalizeConfig` 统一用于正常加载与 `SubscriptionCrawler` fallback：归一化 `spider`、site `api/jar/ext`、parse/live url/api/epg 的相对路径；`_resolveJar` 支持 `|` 多段与 `;md5;...;sha256;...` 保留；`_resolveExtIfPath` 保留 `;suffix`。
- 关键修复：
  - **相对路径根因**：`CatVodRepository._parseConfigText` 的 fallback 原先仅解析 JS，导致 raw 配置下 HTTP/JAR 站点 API/jar 仍为相对路径；现统一走 `TvBoxConfigRepository.normalizeConfig`（测试 `Fallback config parser shares relative jar and API normalization`）。
  - **直链捷径**：`Player` 不再把已声明站点的 http(s) 选集 id 直接当媒体直链，必须经过 Spider 的 `playerContent` → ParseEngine（`JAR site http episode id goes through player and parser`）；未声明站点保留直链捷径。
  - **原子 `setConfig`**：`CatVodEngine.setConfig` 先解析新 sites 并安装全局 JAR，全部成功后才替换 `sites/siteLoaders/dexLoader`；失败抛错并保留旧配置。
  - **ext 缓存**：`SpiderExtResolver` 增加 5 分钟 HTTP ext 缓存与 in-flight 去重，消除配置加载阶段对同一 ext 的重复 45–60s 超时；`decodeExtBytes` 去 BOM，`_fromDecoded` 支持 `/` 相对指针。
  - **直播**：`LiveView` 修复重入竞态（`_loadGeneration`）、源 chips 始终可切换（含错误/加载态）、加载失败友好提示与重试按钮；`_switchLive` 同索引错误态可重试；`LiveSourceManager.load` 超时 30s；`loadEpgFor` 异常隔离不阻断频道；源在加载中无缓存时给明确错误。
  - **直播解析**：M3U 同一 EXTINF 收集多 URL、重复频道合并并保留备用 URL/headers；`#EXTHTTP` 支持 JSON 对象；`#EXTVLCOPT` UA/referrer/origin 映射；`parseLiveJson` 兼容 header 字符串 JSON 与顶层 channels 单组回退。
  - **插件壳 ABI**：`PackageAbi` 用 `Build.SUPPORTED_ABIS` 并按优先级匹配 jar 内 ABI，修复特定设备顺序导致的加载失败。

---

## E. P10-D 安全/代理/播放器保持 — PASS

- 来源层只把 `playerContent`/解析结果交给现有 `PlaybackResolver` → `ProxyDecisionEngine` → `ProxySecurity` → HLS/DASH/Segment 代理 → Media3；未关闭 SSRF、未扩大 Cookie/Authorization 共享、未引入 MPV/第二生产播放器。
- 真机播放日志全部出现本地代理 host `127.0.0.1`（`PLAYER state ... playing=true ... host=127.0.0.1 qlen=134`），且为 Media3 唯一播放器路径。
- `TvBoxNetworkGuard` 保持严格安全策略；本轮测试中因 Clash fake-IP（`198.18.0.0/15`）被严格 guard 拒绝（`安全策略拒绝受限 IPv4 地址 198.18.0.6`），未放宽策略，仅记录为兼容性限制与后续 opt-in 设计（见 L）。

---

## F. FongMi 参考与许可证 — PASS

- 参考/复用的是仓库既有 vendored 内核模块 `android/kernel`、`android/kernel-quickjs`、`android/kernel-vod`、`android/adapter`（上游 FongMi/TV 提交 `57c74c1a87445b382e1bb388510ca4a72fd64cc4`，`LICENSE.md` 为 **GPL-3.0**）；`kernel-quickjs/libs/wrapper-java.jar` 为 HarlonWang/quickjs-wrapper（**Apache-2.0**，jar 内含第三方声明）。来源与许可证已在 `docs/migration/MAZHA_P10_C3_KERNEL_DEPENDENCY_AUDIT.md:21-24` 与 `MAZHA_P10_C_PLAYBACK_RELIABILITY_R2.md:338` 记录。
- 本轮 P10-E 仅在现有内核上新增 `HybridJsSpider` 适配（优先 FongMi QuickJS，legacy 回退），未从新上游复制额外 GPL 源码，也未改动既有许可证文件；分发时 GPL-3.0 对应源码/许可证义务沿用仓库既有发行规则，需在发行物中继续保留。

---

## G. 真实配置兼容（`http://www.饭太硬.com/tv`）— BLOCKED

本轮结束前再次实测（2026-12-24，主机）：

```
http://www.饭太硬.com/tv  → http=000 timeout 5s（remote 198.18.1.33，curl (52) Empty reply）
https://www.饭太硬.com/tv → http=000 timeout 5s（curl (35) schannel TLS handshake failed）
via http://127.0.0.1:7890  → http=502 timeout 5s
```

结论：**BLOCKED（上游服务不可达/返回 502，HTTPS TLS 握手失败）**。未使用 mock 冒充真实配置 PASS；真实 TVBox 站点的完整 spider/parse/live 覆盖仍待上游恢复后另行验收。夹具覆盖（HTTP XML/JSON/Template、JS、JAR、4 类直播、EPG、3 类 parse）为当前可重复证据。

---

## H. Python 运行时 — BLOCKED：`python_runtime_missing`

- 项目 Release 未内置 CPython/QuickJS-Python 运行时；`lib/catvod/runtime_capability.dart` 与站源运行时诊断将 `.py` 站点/解析器标为 `python_runtime_missing`。
- 不将 Python 站点/解析器伪装为可用；`api` 模块因此为 PARTIAL。后续若要支持，需单独引入受控 Python 运行时（包含安全沙箱、ABI、包管理与许可证审计），不属于本轮已交付能力。

---

## I. 自动化测试与静态分析 — PASS

- **全量测试**：`flutter test --no-pub` → `+2881 ~9: All tests passed!`（exit 0；日志 `_p10d_work/p10e_flutter_test_full_5.log`）。9 项 skip 为既有平台/环境跳过。
- **P10-E 专项**：`test/p10_e_runtime_compat_test.dart` 32 项全部通过；`test/p4_live_view_test.dart` 8 项全部通过（全量套件内同样通过）。覆盖配置归一化/回退、ETag/304/rollback、依赖、JAR 双哈希、ext 多种来源/BOM/嵌套/缓存并发、ParseEngine 0-4、M3U/TXT/JSON/EPG/直播 Spider、SiteRegistry、applyConfig 回滚、直链捷径修正、直播错误/重试/切换。
- **静态分析**：`flutter analyze --no-pub lib test` → 0 errors / 120 warnings / 421 infos（541 issues，全部为既有非 P10-E 文件；P10-E 修改/新增文件 0 issue；日志 `_p10d_work/p10e_analyze_lib_test.log`）。定向 analyze 输出 `No issues found!`。
- **原生**：`SpiderJarManagerSelfTest` 13 passed / 0 failed；`gradlew :app:compileReleaseJavaWithJavac` BUILD SUCCESSFUL。
- 说明：全量 analyze 包含 `backup/` 旧快照时出现 17 个既有 error，与当前 `lib`/`test` 无关，已用当前范围复核 0 errors。

---

## J. Fold6 真机验收（含内外屏折叠切换）— PASS

设备：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，`RFCX61NMQQM`），Release APK。

1. **JS 站源全链路（2521/2522）**：home 416B；分类卡片 `P10E ext:p10e-ext`；详情 `FongMi QuickJS fixture: p10e-ext`；第1集播放 `PLAYER state[t6s] ... playing=true ... host=127.0.0.1`（`p10e_2521_js_cat.png`、`p10e_2521_js_detail.png`、`p10e_2521_js_play.png`）。
2. **JAR 站源三解析线（2519/2521）**：首页/分类/详情；jar1/jar2/jar3 日志 `player[p10e_jar] flag=jar1/2/3 ... parse=1`、`SPIDER life ... key=parse:P10E ... result=ok`、Media3 `playing=true`；截图 `p10e_2519_jar1_play2.png`、`p10e_2519_jar2_play2.png`、`p10e_2519_jar3_play.png`。
3. **直播四源（2521）**：
   - M3U 2 频道 + EPG 2 条（`p10e_2521_live2.png`）
   - TXT 3 频道 + EPG 2 条（`p10e_2521_txt_state.png`）
   - JSON 2 频道 + EPG 2 条（`p10e_2521_json_state.png`）
   - Live Spider 日志 `live[p10e_jar] 325B`、`SPIDER life ... p10e_jar ... result=ok`，播放 `PLAYER state[t8s] ... playing=true`（`p10e_2521_live_play3.png`）；失效首址 `http://192.0.2.1/dead.m3u8` 被跳过并播放第二地址。
4. **直播错误态与重试（2521，离线实测）**：
   - 关闭移动数据并冷启动应用后打开直播页：4 个源 chips 仍完整显示，出现「直播源读取失败 / 拉取直播源失败，请重试。」与「重试」按钮（`p10e_live_offline1.png`）；点选 TXT 后仍保留 chips 与错误提示（`p10e_live_offline2.png`）。
   - `svc data enable` 恢复网络后点击「重试」：TXT 加载成功，分组 `P10E 频道 3`、3 个频道、EPG「2 台 / 2 条」（`p10e_live_retry_ok.png`）。证明源切换、错误保留与手动重试链路工作。
5. **折叠屏切换（系统 DeviceStateManager 状态切换，非物理合盖）**：
   - `cmd device_state state 0` → `wm size 968×2376`，实际截图为 2376×968 横屏播放中的直播测试画面（`p10e_2521_fold_outer.png`）；`cmd device_state state 3` → 1856×2160 内屏继续播放，画面计时从 00:39 递增到 01:10（`p10e_2521_fold_inner.png`），日志 `PLAYER state[t22s] ... playing=true ... posture=UNKNOWN host=127.0.0.1` 持续。
   - 2521 外屏直播列表发现源 chips 横向截断（`p10e_2521_live_outer.png` 中 `P10E Live Spide`）；已改 `scrollable:false` 换行；2522 外屏截图 `p10e_2522_live_outer.png`（968×2376）显示四个源 chips 完整显示（首行 M3U/TXT/JSON，次行 Live Spider）且 M3U 频道与 EPG 正常，内屏 `p10e_2522_live_inner.png`（1856×2160）恢复后回归正常。
6. 最终版本 2522 安装与运行记录：`adb install -r` 成功，`versionCode=2522 versionName=0.1.0`；冷启动 2522 恢复 `P10E HTTP XML` 首页分类（`p10e_2522_home.png`）；`cmd device_state state 0/3` 外/内屏切换验证通过。

---

## K. Release APK / R8 / 构建产物 — PASS

- 构建命令（`JAVA_HOME=D:\dev\jdk21`）：
  `flutter build apk --release --no-pub --build-number=2522 --build-name=0.1.0`
- 产物：`M3CatVod/build/app/outputs/flutter-apk/app-release.apk`，`41599815` 字节，SHA-256 `10682DEBD283629130A81260D08C449E4A10C0C112BD112808F6634D7FD6F2BE`。
- 安装：`adb -s RFCX61NMQQM install -r app-release.apk`；`versionCode=2522 versionName=0.1.0`。
- Release 使用 Flutter 默认 Release/R8 流程，未引入新第三方依赖、未关闭混淆；JS FongMi 原生与 JAR 站点均在 R8 后 Release 包实测通过（2518–2522 同构建链）。构建日志：`_p10d_work/p10e_release_build_12.log`。

---

## L. 风险、限制与后续解决方案 — PASS（已给出方案）

1. **真实配置上游不可达**：`www.饭太硬.com/tv` 返回空响应/TLS 失败/代理 502。方案：网络恢复后复测；支持用户手动粘贴内联配置/镜像 URL；不降低 TLS/SSRF 要求。
2. **raw.githubusercontent 慢网抖动**：配置加载 24–49s、单次 ext 曾 45–61s 超时。本轮已加 ext HTTP 缓存/并发去重、30s 直播超时、友好错误与重试、夹具 ext 固定 jsDelivr 镜像。建议下一步加**磁盘 ext 缓存**（跨进程 TTL）与镜像源配置。
3. **Clash fake-IP 与严格 SSRF guard 冲突**：本机解析 `raw.githubusercontent.com` 为 `198.18.0.6`，被 guard 拒绝。方案：默认保持严格；另设显式、持久化、用户可见的“受信任本地代理 DNS 网段”选项（或绕过 fake-IP 由 guard 内解析独立校验原始域名与真实 IP），不能简单关闭 guard。
4. **Python 运行时缺失**：保持 `python_runtime_missing` 明示；后续任务再接入 CPython/QuickJS-Python 并补齐安全沙箱与许可证审计。
5. **配置依赖只列举不预下载**：`TvBoxConfigRepository.dependencies` 列出 global JAR/site JAR/JS/HTTP ext；建议增加依赖预检下载、哈希校验、缓存归档与离线回退，避免首开站点再等待。
6. **JAR 管理诊断/更新 API 未暴露给 UI/MethodChannel**：目前有 `SpiderJarManager` 内部能力；建议增加 `jarStatus/refreshJar/clearJarCache` 桥接与站源运行时诊断展示（版本、来源、哈希、缓存命中、错误分类）。
7. **ext 嵌套限深 2 层**：已支持常见外部指针；超深依赖图建议改为迭代解析与缓存 DAG，提供诊断列表。
8. **配置切换竞态**：曾观察到热切换瞬间 JS home 返回 `{}`（2B），冷启动与稳定后均正常（658B）。建议将 `applyConfig` 与新站点的 probe/初始化串行化并在 UI 上等待就绪，避免切换瞬间误判空源。
9. **原生 `Site` 字段有限**：key/name/api/ext/type/jar 之外字段保留在 Dart/内核 JSON；若后续原生站点逻辑需要 header/playerType 等，需扩展原生 Site 模型。
10. **直播/EPG 缓存仅内存**：建议磁盘缓存上次成功列表与 EPG，离线时提示加载缓存并保留重试。

---

## M. 兼容矩阵索引 — PASS

完整矩阵见 `docs/migration/MAZHA_P10_E_COMPATIBILITY_MATRIX.md`（六模块、外部边界、Fold6、自动化、证据入口与结论）。

---

## N. Git 分阶段提交与推送 — PASS

- 已完成并推送的夹具提交：
  - `4e2955eb9282f1dcdabd1a1ae003c8a72510c3e7` — `test(p10-e): add per-site JAR liveContent fixture`
  - `c848c7eb2976b6376ba9f85c0ff9b5d740193fca` — `test(p10-e): pin JS ext fixture to jsDelivr mirror`
- P10-E 实现提交：`9772a1f7a00a11e2abfac220abe0ad9837681138` — `feat(p10-e): unify tvbox runtime and live compatibility`（26 个显式文件，不含 P9/WIP 与无关改动）。
- 文档提交：本矩阵与报告随最终 `docs(p10-e): add compatibility matrix and delivery report` 提交推送；推送使用 `HTTPS_PROXY=http://127.0.0.1:7890`（直连 TLS 失败时），推送后以三方比对确认 `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main`。

---

## O. P9 保护核对 — PASS

- 预检：`C:\pt\p4\p9_manifest_before.txt`（27 条）；`verify_p9.ps1` 输出 `files=27 same=23 diff=4`，差异仅 `MainActivity.kt`、`lib/ui/navigation_dock.dart`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`（全部为既有 P9 WIP，未暂存、未提交）。
- 每次提交前后均需复核仍为 `files=27 same=23 diff=4`；本轮遵循禁止 `git add -A`/reset/clean/rebase/force push。

---

## P. 复现步骤 — PASS

1. 环境：`JAVA_HOME=D:\dev\jdk21`；Flutter 3.47.8；Windows 跑测试需将 `C:\Users\Administrator\AppData\Local\Pub\Cache\hosted\pub.dev\flutter_js-0.8.7\windows\shared` 加入 PATH（提供 quickjs DLL）。
2. 自动化：`cd M3CatVod && flutter test --no-pub`；定向 `flutter test --no-pub test/p10_e_runtime_compat_test.dart test/p4_live_view_test.dart`；静态分析 `flutter analyze --no-pub lib test`。
3. Release：`flutter build apk --release --no-pub --build-number=2522 --build-name=0.1.0`；`adb -s RFCX61NMQQM install -r build/app/outputs/flutter-apk/app-release.apk`。
4. 设备配置源（固定提交）：`https://raw.githubusercontent.com/zuopie2024/MAZHA/c848c7eb2976b6376ba9f85c0ff9b5d740193fca/docs/migration/fixtures/p10e/tv.json`（raw 慢网可重试；ext 用 jsDelivr 固定镜像）。在「我的→订阅源」粘贴并解析（5 站点）。
5. 验收：首页 chooser 切换 `P10E FongMi JS` / `P10E JAR Spider` / `P10E HTTP XML/JSON/Template`；JAR 详情依次点 jar1/jar2/jar3 第1集；「我的→直播」切换 M3U/TXT/JSON/Live Spider；日志 `adb logcat -s M3CatVod:I flutter:I` 查看 `player[p10e_jar] ... parse=1`、`PLAYER state ... host=127.0.0.1`。
6. 折叠切换：`adb shell cmd device_state state 0`（外屏）→ `state 3`（内屏）；`adb shell wm size` 与截图核对；或 `adb shell svc data disable` 后冷启动应用打开直播页验证错误态，`svc data enable` 后点「重试」。

---

## Q. 最终验收声明 — PARTIAL

- **PASS**：六模块的夹具真实运行链路（spider/sites/api[除 Python]/ext/parses/lives）、统一配置仓库、P10-D 安全与 Media3 保持、自动化 2881 项全通过、静态分析 0 error、Release 构建与 Fold6 真机（含折叠切换/离线错误重试）。
- **BLOCKED**：真实配置 `http://www.饭太硬.com/tv`（上游不可达/502/TLS 失败）、Python 运行时（`python_runtime_missing`）。
- 不以 mock/静态断言冒充真实配置或 Python 能力；以上状态与证据均可按本报告复现。
