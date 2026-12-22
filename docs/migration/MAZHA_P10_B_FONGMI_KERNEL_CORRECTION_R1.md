# MAZHA-P10-B — FongMi Kernel 纠偏 R1 交付报告

> 日期：2026-12-23  
> 工作目录：`D:\Programs\DeepSeek Harness\ANDMD3\M3CatVod`  
> 仓库：`https://github.com/zuopie2024/MAZHA.git`
>
> 结论口径只使用 `PASS / PARTIAL / BLOCKED / NOT TESTED / UI_ONLY / CORE_ONLY`。

## 0. 结论摘要

| 项目 | 结果 | 说明 |
|---|---|---|
| B1 Spider 数据与 vipFlags | **PASS** | JVM 自检 17/17；B1 相关 Flutter 测试 76 passed；commit `c7da022` |
| B2 刷新 / 恢复 / 多线路严格匹配 | **PASS** | 纯逻辑与回归测试通过，静态守卫排除首集回退；真机未逐一构造故障路径（真机专项 **NOT TESTED**） |
| B3 错误分类 / 代理一致性 / 格式提示 | **PASS** | 单元与定向回归通过；release 下 Media3 错误对象中的真实 HTTP 状态码透传为 **PARTIAL**（见 K 节） |
| B3 真机追加修复：HLS 清单代理路由 | **PASS** | Fold6 上 APK 2501 真实起播成功（画面+字幕，分段 200/ts）；commit `cc667d2` |
| B4 现代 FongMi Kernel 生产接入只读审计 | **PASS**（审计）；生产接入 **NOT TESTED** | commit `98c47fe`；当前构建保持 `off/probe`，`on` 仍固定拒绝 |
| 自动化回归 | **PASS** | 全量 `flutter test --no-pub`：**+2797 ~9 All tests passed!** |
| 静态分析 | **PASS（0 error）** | `flutter analyze --no-pub lib`：0 error / 90 warning / 293 info（383 条既有 lint） |
| APK / Fold6 真机 | **PASS** | APK 2501 安装成功，观看记录起播 10s 真实视频；SHA-256 `28BC146C…D81AF0` |
| Git 推送与三方核对 | **PASS** | 首次统一推送至 `1b0948d`，三方核验一致（见 J 节）；随后仅回填本报告的 docs 提交 |

## A. 开工基线及保护范围

- 开工基线：`origin/main = f56a5f1`（R3 回填提交）；分支 `main`。
- 本阶段本地提交链：`c7da022`（B1）→ `f6dff9e`（B2）→ `3084934`（B3）→ `98c47fe`（B4）→ `cc667d2`（B3 HLS 代理追加修复）→ 本报告提交。
- 保护的 P9 WIP：未 `git add -A`；所有提交逐文件暂存。P9 修改文件清单保持 10 个：
  `android/app/build.gradle.kts`、`MainActivity.kt`、`docs/p9/P9_1_VISUAL_AUDIT.md`、`lib/l10n/surface_strings.dart`、`lib/ui/about/about_view.dart`、`lib/ui/navigation_dock.dart`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/stage_v2/scrub_preview.dart`、`lib/ui/player/widgets/player_stage.dart`、`test/p9_1_scrub_preview_test.dart`，以及既有未跟踪 P9/P10 草稿。
- P9 保护核验（B3 追加修复后）：`verify_p9.ps1` 输出 `files=27 same=23 diff=4`、`worktreeStatusLines=26`、`aheadBehind=0 5`、`head=cc667d2`；与 R3 基线差异一致，未被本任务改变。
- 本任务未触碰：`docs/MAZHA-P10-DOCK-AUDIT.md`、`docs/MAZHA-P10-FONGMI-KERNEL-AUDIT.md`、`docs/evidence/p10_r3/**`、P9 的全部未提交修改。

## B. B1 — Spider 数据完整性（多 ID 详情、vipFlags 透传、flags 配置）

提交：`c7da022 MAZHA-P10-B1-SPIDER-DATA-FIX`（12 files, +655/−9）

修复内容：
1. 新增 `android/catvod/src/main/java/com/m3catvod/catvod/SpiderPayloads.java`：
   - `normalizeIds`：trim、去空/去重且保序；
   - `normalizeVipFlags`：仅去 null，保留顺序与原文；
   - `mergeDetailJson`：单 ID 保持旧返回原样；多 ID 逐个合并 `list`（支持 `{list:[…]}` 与裸数组，损坏条目跳过，全部失败返回 `{}`）；
   - `listSize`。
2. `JsSpider.java`：
   - `detailContent(List<String>)` 逐 ID 在 JS 线程调用 `detail` 并按序合并，单条失败只记录类名并跳过；
   - `playerContent(flag,id,vipFlags)` 使用 QuickJS `JSArray` 构造真正的 JS 数组传给 `play(flag,id,flags)`（此前固定传字符串 `"[]"`）。
3. `CatVodEngine.fillMissingPlayUrl`：多 ID 缺 `vod_play_url` 时按 `vod_id`/位置映射补齐分享占位，不再全部使用 `ids[0]`。
4. `lib/config/tvbox_config.dart` 新增 `flags`，`fromJson`/`merge`/`withSites`/`replacedSpider` 全链路保留；
   `lib/config/config_fingerprint.dart` 将 flags 纳入配置指纹；`kernelConfigJson` 非空时下发 `flags`。
5. `lib/catvod/catvod_repository.dart` 保存 `_vipFlags` 并在 `player(..., List<String>? vipFlags)` 缺省时使用订阅 flags（显式空列表可覆盖）；向 native `CatVodApi.player(vipFlags:)` 与 JS 站 `JsSiteClient.play` 第三参透传；`lib/catvod/js/js_site_client.dart` 的 `playerContent` 传 `[flag,id,vipFlags]`。
6. `lib/providers/catvod_providers.dart` 禁用站点过滤路径保留 `flags`；测试 fake 的 `player` 覆盖同步加可选参数。

验证：`SpiderPayloadsSelfTest` → `passed=17 failed=0 RESULT=PASS`；`:app:compileDebugJavaWithJavac` BUILD SUCCESSFUL（JDK21）；B1 相关 6 个测试文件 76 passed；`flutter analyze` 改动 Dart 文件无新增 error。

## C. B2 — 刷新结果真正应用、恢复预算与严格多线路匹配

提交：`f6dff9e MAZHA-P10-B2-PLAYBACK-RECOVERY-FIX`（9 files, +1043/−173）

1. **RecoveryBudget 生命周期**（`lib/catvod/playback_recovery.dart`）：
   - `startedAt` 可空、从首次实际消耗恢复动作起算；新增 `beginNewTask({now})`、`tryConsume(action,{now})`、`noteProgress(now)`；
   - `RecoveryPlanner.plan` 改纯决策函数（不再直接修改预算）；只有实际执行的重试/重解析/换线消耗预算，`askUser/stop/refreshAuthorization` 不消耗；
   - 新播放任务重置预算，自动换线/重解析/引擎重建共享同一任务预算；播放进度跨窗口后 `noteProgress` 重置，避免正常播放被过期计数阻断。
2. **刷新逻辑**（新 `lib/catvod/playback_refresh.dart`）：
   - `playbackContentSignature` 覆盖 parse/url/playUrl/jx/header 与 transport 字段（不写日志）；
   - `planPlaybackRefresh` 明确拒绝空地址，计算是否变化；`_reparse` 捕获当前 task generation/query key，使用
     `ref.read(catVodRepositoryProvider).player(...).timeout(25s)` 获取新内容（避免 provider 错误态替换正在播放的舞台）；
   - 过期结果丢弃；成功后 `_refreshedContent/_refreshedKey` 覆盖渲染并 `_sessionEpoch++`、清 attempts/pending/failed/switchError；失败保留脱敏错误 `_reparseError`、不 `sessionEpoch++`、不销毁当前播放/进度；日志只写长度/变化/header 数。
3. **严格集匹配**（`lib/ui/player/controller/next_line.dart`、`lib/catvod/auto_line_switch.dart`）：
   - 新增 `EpisodeMatchKind {exact, normalized, unmatched}`、`EpisodeMatchResult`、`matchEpisodeInGroup`：精确唯一名 → exact；否则按 `episodeSignatureViaNormalizer`（第N集/EPn/SxxExx/裸数字/清晰度后缀）唯一 → normalized；重复或无匹配 → unmatched；
   - 彻底移除 `episodes[idx >= 0 ? idx : 0]` 首集回退与 `matchEpisodeIndex` 的 fallback 0 兜底；
   - `_switchToRanked` / `_switchToNextLine` 未匹配时提示“目标线路没有找到当前集，已保持当前播放”，不切换。
4. **换线保护与进度保持**（`lib/ui/player/player_view.dart`）：
   - 新增 `_queryKeyOf/_resumeKeyFor/_effectiveContent/_prefetchAndSwitch`；`_switchTo(..., {manual, lineSwitch})` 区分新任务/换线：换线保留预算并携带 `_livePositionMs`，新任务 `beginNewTask()` 并清 carry；
   - `_prefetchAndSwitch` 先 `ref.invalidate + ref.read(playerProvider(targetQuery).future)` 预取目标线路；失败给目标线路加 `_lineFailures` 并保持当前播放，`QuarkAuthRequired` 仍进入授权页；`_lineSwitchInFlight` 防并发；
   - `_onPlaybackError` 按 `taskGeneration|flag|episodeId|sessionEpoch` 去重，`_reparsing` 期间忽略错误风暴，执行动作前 `_recovery.tryConsume`；
   - build 中 data 回调使用 `_effectiveContent`；`initialPosition` 取 `_resumeCarryKey` 对应 carry 与已保存进度的较大值；`onPositionChanged` 更新 `_livePositionMs` 并保留原保存逻辑；`_onStageEpisodeSelected` 统一选集入口。

测试：更新 `playback_recovery_test.dart`（planner 纯函数+`tryConsume` 契约）、`p8_next_line_test.dart`（移除越界退回首集）、`p8_line_switch_policy_test.dart`（二参严格匹配）；新增 `test/p10_b2_playback_recovery_fix_test.dart`。相关回归 76/113 passed（含额外恢复/刷新文件）。

## D. B3 — HTTP 错误分类、代理一致性、HLS/DASH 格式提示

提交：`3084934 MAZHA-P10-B3-NETWORK-FORMAT-FIX`（9 files, +797/−80）

1. `lib/catvod/playback_recovery.dart`：
   - 新增 `parsePlaybackHttpStatus(raw)` 提取 `response code/http status/status code/HTTP NNN` 等显式状态；
   - 分类支持 408→timeout、429→network、5xx→network（保留 401/403/404/410/416 既有语义），并补限流/请求超时/服务器错误/DNS/TLS/连接失败等文本分类；`PlaybackFailure` 带 effective status；
   - planner 与 B2 的纯函数/`tryConsume` 契约保持一致。
2. `lib/catvod/media_plan.dart`：
   - `MediaTransportPlan` 新增 `proxyFallbackReason`、`probeStatusCode`、`proxyActive`、`probeBlocked`、`withProxyUnavailable(reason)`；`withUrl/withProbe` 保留新字段；
   - `summary()` 明确区分 `proxy=on/off/degraded` 与 probe/fallback，不输出 URL/headers；
   - `detectKind` 扩展 MIME（含 `dash.mpd` 等）及查询参数 `format/type/ext`，识别 m3u8/hls/mpegurl 与 mpd/dash。
3. `lib/catvod/catvod_repository.dart`：
   - `_finalizePlayback` 注入 probe 状态；抽出 `_attachProxy` 统一处理：不代理 → `withTransport(plan)`；代理失败/抛错 → `withProxyUnavailable('proxy-unavailable')` 的降级计划并返回原始直链；成功 → `withProxiedUrl`；
   - `_directMediaContent` 改为 async 并同样经过代理一致性处理；`playbackContentSignature` 同步涵盖新 transport 字段。
4. `lib/ui/player/controller/player_facade.dart`、`lib/ui/player/widgets/player_stage.dart`、`lib/ui/player/player_view.dart`：
   - `MediaKind`（hls/dash/directFile/unknown）提升为 `VideoFormat` 提示（transport 优先，否则 URL `.m3u8/.mpd`/`do=` 识别）；`isDashSourceUrl` 与 HLS URL 判定统一；
   - `VideoPlayerFacade`/`PlayerStage` 增加可选 `mediaKind`；`initialize` 的 `mediaTypeDetected` 记录 `kind/by/hint`；`player_view` 将 `effective.transport?.kind` 传入 `PlayerStage`，`onPlaybackError` 传入 `parsePlaybackHttpStatus(message)`。
5. `lib/ui/player/controller/playback_error_text.dart`：
   - 改为复用 `parsePlaybackHttpStatus`；新增 408 超时网络分支；既有 401/403/404/410/429/5xx 文案保持不变。
6. 新测试 `test/p10_b3_network_format_test.dart`：覆盖状态解析（含 408/429/5xx 与“第404集”不误判）、MediaPlan 检测/降级汇总/probe、repository 代理成功/失败/异常/直链 DASH 降级、facade HLS/DASH hint。初次 15 passed，追加修复后 17 passed。

## E. Fold6 真机发现的 HLS 代理问题与追加修复

提交：`cc667d2 MAZHA-P10-B3-HLS-PROXY-ROUTE-FIX`（4 files, +84/−5）

- **现象（APK 2500）**：光影源 `bfzym3u8` HLS 线路起播黑屏 00:00；logcat 显示 `do=segment` 请求实际返回 `application/vnd.apple.mpegurl` 清单，随后出现 `PROXY request do=- url_len=0 status=400`，Exo 报 `Source error ... Response code: 400`；diag 记录 `playback_error` 与 `recover kind=unknown ... action=askUser`。
- **根因**：`CatVodBridge.proxyMediaUrl` 对所有 URL 都走 `ProxyUrls.mediaUrl`（`do=segment`），HLS 清单未经过 `ProxyUrls.manifestUrl`（`do=m3u8`）重写，Media3 把相对分片地址解析到本地代理根路径导致 400。
- **修复**：
  - `lib/catvod/catvod_api.dart`：`proxyMediaUrl(..., String? kind)` 下发 `kind`；
  - `lib/catvod/catvod_repository.dart`：HLS/直链传 `kind: plan.kind.name`；DASH 因本地代理无清单重写能力，不调用代理而保留直链并标注降级原因 `dash-proxy-unsupported`；
  - `android/app/src/main/kotlin/com/m3catvod/CatVodBridge.kt`：`kind == "hls"` 使用 `ProxyUrls.manifestUrl`，其余仍用 `mediaUrl`（附根因注释）；
  - 新测试补充 kind 透传（HLS=`hls`、强代理 MP4=`directFile`）、DASH 降级、MethodChannel `kind` 参数断言。
- **验证（APK 2501）**：观看记录《多喜一家人》第1集（光影 `bfzym3u8`）起播成功。diag：`media_type_detected kind=hls by=transport hint=hls`；`hls_variant_received bytes=23179 segments=953 ms=1327`；`player_initialized ms=4389 dur_ms=2856440 width=1920 height=1080`；分段 200/ts。logcat：`PROXY hls status=200 in=23179 out=131209 base=v.fengbao14.com manifest=0 segment=953`、`PROXY request do=m3u8 ... status=200`，随后 `do=segment` 200；截图见 `docs/evidence/p10_b/after_2501_history_play_10s.png`。

## F. B4 — 现代 FongMi Kernel 生产接入只读审计

提交：`98c47fe MAZHA-P10-B4-KERNEL-PRODUCTION-AUDIT`（1 file, +145）；报告：`docs/migration/MAZHA_P10_B4_KERNEL_PRODUCTION_AUDIT.md`。

审计结论（只读，不改生产代码/依赖/路由默认值）：
- **未在生产订阅业务中生效（PASS 审计结论）**：默认 `RouteMode.off`；KernelBridge 只暴露观测与自检方法（`setMode/setConfig/routes/route/observe/probeAll/state/close/selfTest`）；`setMode("on")` 固定返回 `on_not_authorized`；Dart 侧仅诊断页做 `probe`。
- **Kernel 轨道无法被选中**：`ProductionSiteRouter(kernelVerified = emptySet())` 的默认集合为空，任何站点都不会被判定为 `KERNEL`；`VerifiedSites` 仅为证据表，不自动授权。
- **双轨只有声明未接线**：`FongMiKernelFacade` 实现五出口并调用 `kernel-vod` 的 `SiteLoader/VodApi`；`DualTrackKernelFacade` 无生产实例化，`LegacyBridgeImpl` 仅被诊断用 `LegacyProbeBridge` 使用；`UnavailableLegacyBridge` 失败时显式抛错，不静默伪装成功。
- **`kernel-vod` 能力边界**：`SiteLoader` 支持 `csp_*`（DexClassLoader jar）、含 `.js` 的站点（需外部 Runtime 模块）与内置 spider；python/node 抛 `UnsupportedOperationException`；`FongMiKernelFacade.loadConfig` 将站点简化为 `type=3, header=emptyMap()`，不保留 Guard/header 等细节；`VodApi.Trace` 日志含原始响应片段，生产接入前须脱敏限长。
- **外部 QuickJS Runtime 依赖**：`RuntimeModule.QUICKJS` 需要独立签名 APK `com.fongmi.runtime.quickjs`（兼容 ID `fongmi-quickjs-ng-0.17-v13`、native `libquickjs-wrapper.so`、`assets/js/lib/net.js`+`spider.js`）；app 内置 `quickjs-android:1.4.6` 不满足校验，Kernel JS 站当前 **BLOCKED**（缺独立模块），生产启用前必须先判定不可用并回退 Legacy。
- **唯一真实 Kernel 调用是自检**：`KernelBridge.selfTest → KernelSelfTest → FongMiKernelFacade`，仅三硬编码 Case（2 本地 JS + 1 JAR），非用户订阅业务数据流。
- 报告 H1–H4 给出后续生产接入建议（授权会话、按站能力白名单、KernelBridge 业务出口、失败回退 Legacy、日志脱敏与指标）；本阶段未实现、未在真机启用 `on`，故生产接入 **NOT TESTED**。

## G. 自动化测试与静态分析

- B1：`SpiderPayloadsSelfTest` 17 passed；B1 定向 Flutter 测试 76 passed；`:app:compileDebugJavaWithJavac` SUCCESS。
- B2：定向回归 76/113 passed（含 `p10_b2_playback_recovery_fix_test.dart`、既有恢复/线路测试）。
- B3：新增 `p10_b3_network_format_test.dart` 17 passed（HLS 代理追加修复后）；定向回归 9 文件 120 passed。
- **全量回归（最终，cc667d2 之后）**：使用
  `$env:PATH = 'C:\Users\Administrator\AppData\Local\Pub\Cache\hosted\pub.dev\flutter_js-0.8.7\windows\shared;' + $env:PATH`
  运行 `flutter test --no-pub` → **+2797 ~9 All tests passed!**（Windows 上不加该 DLL 路径时 `flutter_js` 相关用例会因找不到 quickjs 桥接 DLL 失败，属环境依赖）。
- 静态分析：`flutter analyze --no-pub lib` → **0 error / 90 warning / 293 info（383 issues）**；`test/p10_b3_network_format_test.dart` 单独 analyze → No issues found。Kotlin 编译在 APK 2501 构建中成功（JDK21）。

## H. APK 构建与 Fold6 真机验收

- 设备：Samsung Galaxy Z Fold6（SM-W9025），Android 15，420dpi；本次验收处于**展开态（内屏）**，`wm size` 1856×2160 px（707.0×822.9 dp）；未做外屏/合盖真机验收。
- **APK 2500**（B1–B4 首轮构建）：`--build-number 2500`，`app-release.apk` 41164468 B；用于首轮真机验证。发现 HLS 线路黑屏 400 问题（见 E 节）。
- **APK 2501**（追加 HLS 代理修复后构建）：`flutter build apk --release --build-number 2501`；`build\app\outputs\flutter-apk\app-release.apk`，**41165184 B**，LastWriteTime **2026-12-23 01:13:16（本地）**，**SHA-256 `28BC146CD86DDA5C2D5D89A7A19DEF1A609EE993AACA895BDBA79C9794D81AF0`**；`adb install -r` Success；`versionCode=2501`，`versionName=0.1.0`。
- 真机流程与结果：
  1. 启动/首页/源切换正常；聚合搜索「多喜」可看到源芯片及「光影｜不卡」筛选结果；
  2. 光影源《多喜一家人》详情正常（34 集，继续观看·第1集），进入播放；
  3. APK 2500 起播失败（黑屏；代理 400，见 E 节），证明 B3 修复前的问题可复现；
  4. APK 2501 重装后从观看记录起播同集成功：10s 截图 `docs/evidence/p10_b/after_2501_history_play_10s.png` 显示真实视频与字幕；诊断 diag/logcat 见 E 节。B3 `media_type_detected kind=hls by=transport hint=hls` 说明 transport 格式提示链路在真机生效。
- 覆盖限制（诚实声明）：
  - B1 的 JS 多 ID 详情与 vipFlags 透传仅在 JVM/Flutter 自动化覆盖，真机未单独触发该路径；
  - B2 的自动重解析/预算耗尽/自动换线/失败保持当前播放以纯逻辑与静态守卫测试为主，真机未逐条构造故障注入；
  - B3 的 DASH 格式/代理降级仅单测；release Media3 经由 video_player 返回 Flutter 的错误字符串只保留 `Source error`，真实 HTTP 状态码提取仍受插件限制（分类器在拿到 raw/statusCode 时生效，真机仅有现有分类路径）；
  - B4 只读审计；未启用 on、未安装独立 QuickJS Runtime 模块，真机 Kernel 生产接入未测。

## I. 证据清单（`docs/evidence/p10_b/`）

| 文件 | 内容 |
|---|---|
| `before_2500_home.png` | 安装 2500 前旧包观看记录（多喜一家人 第1集 42%，光影源） |
| `after_2500_search_guangying_filtered.png` | 聚合搜索「多喜」筛选「光影｜不卡」结果 |
| `after_2500_guangying_detail.png` | 光影源《多喜一家人》详情（34 集、继续观看·第1集） |
| `after_2500_guangying_play_8s.png` | APK 2500 起播失败黑屏 00:00（HLS 400 问题现场） |
| `after_2501_launch.png` | APK 2501 启动首页（比特｜不卡） |
| `after_2501_history.png` | APK 2501 观看记录页 |
| `after_2501_history_play_10s.png` | APK 2501 起播成功：真实视频画面 + 字幕 |
| `README.md` | 证据说明、日志路径、脱敏与保留范围 |

未提交的原始诊断日志（设备 `/sdcard/Android/data/com.m3catvod/files/playback_diag.jsonl`、`source_03_b.log` 等）含内部 URL、host 与剧集 id，仅留存于设备/本地临时目录，不纳入仓库。

## J. Git 提交、推送与三方核对

已知本地提交：

| 提交 | 说明 | 文件/变更 |
|---|---|---|
| `c7da022` | `MAZHA-P10-B1-SPIDER-DATA-FIX` | 12 files, +655/−9 |
| `f6dff9e` | `MAZHA-P10-B2-PLAYBACK-RECOVERY-FIX` | 9 files, +1043/−173 |
| `3084934` | `MAZHA-P10-B3-NETWORK-FORMAT-FIX` | 9 files, +797/−80 |
| `98c47fe` | `MAZHA-P10-B4-KERNEL-PRODUCTION-AUDIT` | 1 file, +145 |
| `cc667d2` | `MAZHA-P10-B3-HLS-PROXY-ROUTE-FIX` | 4 files, +84/−5 |
| `1b0948d` | `MAZHA-P10-B-FONGMI-KERNEL-CORRECTION-R1`（本报告 + 7 PNG 证据 + 证据 README） | 9 files, +258 |

- 开工时 `origin/main = f56a5f1`；以上 5 个代码/审计提交与报告提交 `1b0948d` 随本次统一推送到 `origin/main`（推前 `git fetch origin` 显示 `origin/main...HEAD = 0 6`，远端无新提交）。
- 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `1b0948dbe7d48ba0691d1c6f38c4cc8bada975eb`。
- 推送后 P9 核验：`verify_p9.ps1` → `files=27 same=23 diff=4`（差异仍为 MainActivity.kt、navigation_dock.dart、ref_player_stage.dart、player_stage.dart，与开工基线一致）、`worktreeStatusLines=25`、`aheadBehind=0 0`、`head=1b0948d…`；`git status --short` 仅剩 P9 既有未提交修改/未跟踪文件，无本任务残留。
- 随后仅执行本报告回填提交（`docs(p10-b): 回填最终报告 SHA、推送三方核验与 P9 检查结果`）；其提交 SHA 与再次推送后的最终三方核对结果记录在交付回复中，并再次核对 P9 保持 `files=27 same=23 diff=4`。

## K. 风险、限制与未决事项

1. **release 错误文本限制**：Media3/video_player 在 release 下给 Flutter 的错误消息只有截断的 `Source error`，缺少 HTTP response code；当前 `parsePlaybackHttpStatus` 只能从插件提供的文本/参数中提取。需要真实状态码透传时须改造原生插件/桥层（本阶段未做，标为 PARTIAL）。
2. **DASH 代理能力**：Kotlin 代理当前有 HLS 清单重写，无 DASH 清单重写；`_attachProxy` 对 DASH 走直链降级（`needsProxy=true` 但 `proxyActive=false`）。如果 CDN 要求特定 Referer/UA，直链可能仍失败（单测覆盖降级语义，真机 DASH 未测）。
3. **HLS 追加修复依赖 `kind`**：`CatVodApi.proxyMediaUrl` 省略 `kind` 时 Kotlin 仍走旧的 `ProxyUrls.mediaUrl`（兼容旧调用）；目前生产唯一调用点（repository）已传 `kind`，后续新增调用方需显式传 HLS kind 否则仍会复现 400。
4. **Flutter 全量测试环境**：Windows 需把 `flutter_js-0.8.7\windows\shared` 放到 PATH，否则 flutter_js 用例因缺少 DLL 报 29 个失败（与业务代码无关）。
5. **既有 lint**：`flutter analyze lib` 仍有 90 warning + 293 info（无 error），本阶段未批量清理，避免扩大范围。
6. **B4 生产接入**：Kernel `on` 未授权、`kernelVerified` 为空、DualTrack 未实例化、独立 QuickJS Runtime 模块缺失（JS 站 BLOCKED）；`VodApi` 日志原文片段需脱敏后才能在后续阶段接入。
7. **真机范围**：仅 Fold6 展开态内屏；外屏/合盖、长时间播放、自动换线的真机故障注入未测。原站源分类/搜索仍受外部站点可用性与网络影响（例如「片单｜<Fix所有>」详情返回“站源里没有匹配到这部作品”，属于源行为，不是本阶段引入）。

## L. 复现步骤（查看与验收）

```powershell
# 1) 全套自动化（注意先加 flutter_js DLL 路径）
$env:PATH = 'C:\Users\Administrator\AppData\Local\Pub\Cache\hosted\pub.dev\flutter_js-0.8.7\windows\shared;' + $env:PATH
D:\dev\flutter\bin\flutter.bat test --no-pub

# 2) 静态分析
D:\dev\flutter\bin\flutter.bat analyze --no-pub lib

# 3) 构建 APK（需 JDK21）
$env:JAVA_HOME = 'D:\dev\jdk21'
D:\dev\flutter\bin\flutter.bat build apk --release --build-number 2501

# 4) 安装与起播验证（设备已连接）
D:\dev\android-sdk\platform-tools\adb.exe install -r build\app\outputs\flutter-apk\app-release.apk
# 真机：主页点击底部「记录」→ 点击《多喜一家人》记录 → 10s 内可见视频与字幕
# 证据可拉取：/sdcard/Android/data/com.m3catvod/files/playback_diag.jsonl
```

## M. 验收状态对照

- B1 自动化/JVM 自检：**PASS**；真机多 JS 路径：**NOT TESTED**（未单独触发）。
- B2 纯逻辑/回归/静态守卫：**PASS**；真机故障恢复逐路径：**NOT TESTED**。
- B3 分类/代理/格式提示 + HLS 真机起播：**PASS**；release 真实 HTTP 状态码透传：**PARTIAL**；真机 DASH：**NOT TESTED**。
- B4 只读审计：**PASS**；生产接入：**NOT TESTED**（保持 off/probe，on 拒绝）。
- 构建/安装/Fold6 起播：**PASS**（APK 2501，内屏展开态）。
- 提交前工作区：仅 P9 既有 WIP 与本次证据/报告待提交，P9 文件未混入本任务提交。

## N. 本阶段文件清单（代码/测试）

- B1：`android/catvod/src/main/java/com/m3catvod/catvod/SpiderPayloads.java`（新）、`JsSpider.java`、`CatVodEngine.java`、`android/catvod/src/test/.../SpiderPayloadsSelfTest.java`；`lib/config/tvbox_config.dart`、`lib/config/config_fingerprint.dart`、`lib/catvod/catvod_repository.dart`、`lib/catvod/js/js_site_client.dart`、`lib/providers/catvod_providers.dart`；`test/p10_b1_spider_data_test.dart`、`test/pan_provider_test.dart`、`test/provider_retry_policy_test.dart`。
- B2：`lib/catvod/playback_recovery.dart`、`lib/catvod/playback_refresh.dart`（新）、`lib/catvod/auto_line_switch.dart`、`lib/ui/player/controller/next_line.dart`、`lib/ui/player/player_view.dart`；`test/p10_b2_playback_recovery_fix_test.dart`（新）、`test/playback_recovery_test.dart`、`test/p8_next_line_test.dart`、`test/p8_line_switch_policy_test.dart`。
- B3：`lib/catvod/media_plan.dart`、`lib/catvod/playback_recovery.dart`、`lib/catvod/playback_refresh.dart`、`lib/catvod/catvod_repository.dart`、`lib/ui/player/controller/player_facade.dart`、`lib/ui/player/controller/playback_error_text.dart`、`lib/ui/player/player_view.dart`、`lib/ui/player/widgets/player_stage.dart`、`test/p10_b3_network_format_test.dart`（新）；追加：`lib/catvod/catvod_api.dart`、`android/app/src/main/kotlin/com/m3catvod/CatVodBridge.kt`。
- B4：`docs/migration/MAZHA_P10_B4_KERNEL_PRODUCTION_AUDIT.md`（新）。
- 本报告：`docs/migration/MAZHA_P10_B_FONGMI_KERNEL_CORRECTION_R1.md`；证据 `docs/evidence/p10_b/`（7 PNG + README）。

## O. 声明与边界

1. 本报告所有“PASS”均对应列出的测试/构建/真机证据；未执行项明确标注 NOT TESTED/PARTIAL，不将自动化结果冒充真机结果。
2. P9 工作区修改、两份 P10 审计草稿、R3 证据与报告保持原样，未提交、未删除、未修改；与 `player_stage.dart` 重叠的 B3 改动已按 hunk 隔离提交。
3. 本次只修改与本任务直接相关的文件；未升级 Flutter/依赖，未修改 UI 视觉规范与无关页面。
4. 真机验收为 Samsung Galaxy Z Fold6 展开态内屏，Android 15，2026-12-22 至 2026-12-23 本地时间；未覆盖外屏、合盖态与其它机型。
5. 原始设备诊断日志含内部 URL/host/id，未纳入仓库，仅提交便于复核的截图与脱敏摘要。
