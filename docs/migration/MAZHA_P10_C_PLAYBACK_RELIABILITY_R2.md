# MAZHA-P10-C — 播放可靠性 R2 交付报告

> 范围：C1 Release 播放错误诊断闭环 · C2 Fold6 播放可靠性专项验证 · C3 FongMi Kernel 依赖与三方案审计
>
> 仓库：`https://github.com/zuopie2024/MAZHA.git`（分支 `main`）
>
> 本阶段不替换生产播放引擎，不启用 FongMi Kernel，Dock 保持原样，不纳入 P9 WIP。

## 0. 结论摘要

| 工作线 | 结论 | 摘要 |
|---|---|---|
| C1 Release 错误诊断 | **PASS**（诊断链路）；UI 呈现 **UI_ONLY** | Release 原生桥读到真实 `PlaybackException`、`InvalidResponseCodeException.responseCode`、cause 类与 `HttpDataSourceException.type`；Dart 统一模型、恢复映射、脱敏、白名单与单元测试完成。Fold6 Release 实测 `HTTP_404`、`ERROR_CODE_IO_BAD_HTTP_STATUS`、`request_stage=open`、`error_source=native_bridge`。 |
| C2 播放可靠性专项 | **PASS**（自动化和大部分真机项）；代理成功链路 **PARTIAL/BLOCKED** | 修复 Release DASH 的 R8 XmlPull 裁剪问题；修复 JS 站重放缓存导致的旧播放地址/旧 Cookie；真机验证刷新 403→新地址新 Cookie、严格同集匹配、RecoveryBudget 上限、HLS/DASH 内外屏切换。HLS 经生产代理成功未在本地夹具上复现（生产 SSRF 策略阻止回环），代理器路由已由负向证据证明到位。 |
| C3 Kernel 依赖审计 | **PASS**（只读审计） | 完成签名、元数据、载荷、授权、classloader、许可证与官方产物核查；给出三方案，推荐继续保持 Media3 为生产引擎，不启用 Kernel。 |

**最终交付基线**：`97bb8fb35cfb040d1308afecc5a48ba9d6a43bfa`（C3）之上加入本报告提交与回填提交；完整提交链见 §N。

**最终 APK**：versionCode **2506** / versionName 0.1.0，41,287,571 B，SHA-256 `1C485826F04D57F997AF74D24CE5D4880E7C4F1045BFB67419917297EA027C0F`；已安装 Fold6 并完成 HLS/DASH 最小冒烟（见 §I）。

---

## A. 开工基线、范围与保护

### A.1 基线

- P10-B 已交付并推送，基线为 `a456810f865ca33240b4b7b4fcfa7049dcd530dd`。
- 本阶段开始时工作区存在 P9 未提交内容（10 个已修改文件 + 未跟踪文件），按最高优先级保护。
- C1 在进入 C2/C3 前已独立形成提交 `d2d824e8aa06b6a14e3261b56ebfa6a8ca2826a6`（`MAZHA-P10-C1-RELEASE-ERROR-DIAGNOSTICS`）。
- C2/C3 提交前保护核对（`C:\pt\p4_3\verify_p9.ps1`）：
  - `files=27 same=23 diff=4`
  - DIFF 文件：`MainActivity.kt`、`navigation_dock.dart`、`ref_player_stage.dart`、`player_stage.dart`
  - `worktreeStatusLines=32`（C2 提交前），C2/C3 提交后回到 `25`
  - C2/C3 提交后：`aheadBehind=0 3`，`head=97bb8fb35cfb040d1308afecc5a48ba9d6a43bfa`

### A.2 范围与边界

- 未引入 MPV、ExoPlayer 替换、IjkPlayer 或其他播放器。
- 未修改 `lib/ui/navigation_dock.dart`，未改 Dock。
- 未启用 FongMi Kernel；未绕过 `on_not_authorized`、`kernelVerified` 或签名校验。
- C1/C2 生产改动均避开 P9 的未提交 hunk；`MainActivity.kt` 与 `player_stage.dart` 的 C1 提交使用逐 hunk 隔离。
- 本地测试使用自建 HTTP 夹具与公开测试流（Big Buck Bunny / HLS 测试流），全部请求仅到 `127.0.0.1:8765` 或外部测试流下载阶段，未使用真实用户账号内容。

### A.3 真机环境

- 设备：Samsung Galaxy Z Fold6（型号 SM-W9025）。
- 内屏：1856×2160 px；外屏：968×2376 px。
- 折叠态切换方式：`adb shell cmd device_state state 0/3`（系统 DeviceStateManager，展开态 `OPENED` ↔ 折叠态；属于系统折叠状态切换，非人工物理合盖）。
- 测试前已对应用 `shared_prefs` 与 `files/catvod` 做 root 备份；测试完成后恢复并校验 SHA-256 一致，见 §L。

---

## B. C1 — Release 播放错误诊断闭环

### B.1 问题与目标

Release（R8/minify）下 `video_player_android` 只把 `PlaybackException` 的字符串形式通过 `EventChannel` 送给 Flutter，生产包中常见到 `Video player had error ... Source error`，真实 HTTP 状态码与 Exo 错误码在日志中不可恢复。C1 的目标是在不 fork 第三方插件的前提下，补齐 Release 可用的结构化错误读取，并让恢复策略基于真实错误而不是文本猜测。

### B.2 原生最小桥

新增 `android/app/src/main/kotlin/com/m3catvod/PlaybackErrorBridge.kt`，通道 `mazha/playback_error`，方法 `read`，参数 `{playerId:int}`：

1. 复用 `QualityProbeBridge` 的反射路径找到 Flutter engine 的 `VideoPlayerPlugin`，再取得 `LongSparseArray videoPlayers`，按 `playerId` 取 `VideoPlayer`，调用公开的 `getExoPlayer()`。
2. 读取 `Player.getPlayerError()`（Media3 1.9.2）得到 `PlaybackException`。
3. 输出：
   - `available` / `hasError`
   - `errorCode`（`PlaybackException.getErrorCodeName(error.errorCode)`）
   - `errorCodeNumeric`
   - `errorMessage`（截断）
   - `causes[]`（`className` + `message`，最大深度 8）
   - `httpStatusCode`（沿 cause 链找到 `HttpDataSource.InvalidResponseCodeException.responseCode`，仅接受 `100..599`）
   - `requestStageHint`（`HttpDataSourceException.type` 映射 `open/read/close`）
   - `reason`（如 `no_error`、`resolve_failed` 等）
4. 日志仅输出错误码、状态码、cause 数量、阶段，不输出错误原文、URL、header。
5. 任何反射步骤失败均 fail-closed，返回 `available=false` 与原因。

`android/app/proguard-rules.pro` 保留既有插件规则，并由 C2 增补 `-keep class org.xmlpull.** { *; }` 与 `-keep class org.kxml2.** { *; }`（背景见 §C）。

### B.3 Dart 统一模型与恢复映射

新增 `lib/catvod/playback_error_diagnostics.dart`：

- `PlaybackErrorCategory`：HTTP 分类（`HTTP_401`/`403`/`404`/`408`/`429`/`5XX`/`4XX`）+ `DNS`/`TLS`/`CONNECTION`/`TIMEOUT`/`PARSE`/`PROXY`/`DECODE`/`DRM`/`UNKNOWN`。
- `PlaybackErrorDiagnostics`：`category`、`httpStatusCode`、`errorCode`、`errorMessage`、`requestStage`、`mediaType`、`isRetryable`、`sourceType`、`occurredAt`、`errorSource`、`causes`。
- **真实状态码只来自原生桥**：`diagnosePlaybackError()` 不解析异常文本中的 `Response code`；原生桥不可用或未提供状态码时 `httpStatusCode=null`，保持 `UNKNOWN`，不生成伪 HTTP 分类。
- `displayText` 仅组合真实状态码与已知错误提示。
- `toPlaybackFailure()` 将诊断映射到 `PlaybackFailureKind`（401→unauthorized、403→forbidden、404/IO_FILE_NOT_FOUND→notFound、408→timeout、429/5xx→network、DNS/connection→network、TLS→tls、PROXY→proxy、PARSE→format、DECODE→decoder 等）。
- 错误文本统一经 `redactText` 脱敏；Cookie/Proxy-Authorization/Authorization 及其 Bearer/Basic/Digest 形式被清除。

`lib/ui/player/controller/playback_error_bridge.dart` 提供 `PlaybackErrorBridge` 抽象与 `MethodChannel` 实现，平台非 Android 或通道缺失时返回 unavailable。

`lib/ui/player/controller/player_facade.dart`：

- 初始化与播放中错误均按真实 `playerId` 读取原生状态。
- 在诊断完成前先保持 UI 无错误文本，避免裸 `Source error` 提前触发旧恢复逻辑；诊断完成后一次性发送带 `errorDiagnostics` 的快照。
- 错误回调保留旧字符串接口，同时新增 `onPlaybackErrorDiagnostics`；`PlayerView._onPlaybackErrorDiagnostics()` 以诊断驱动 `RecoveryPlanner`，并与旧入口共享去重键与预算。
- `lib/ui/player/controller/player_snapshot.dart` 新增 `errorDiagnostics` 与 `clearErrorDiagnostics`。

`lib/diag/diag_event.dart` 的 `playback_error` 字段白名单扩展为：`cls, code, msg_digest, stage_name, contract, category, http_status, error_code, request_stage, media_type, retryable, source_type, error_source, occurred_at_ms`，全部经过既有 sanitize/redact。

**`source_type` 修正（C2）**：`PlayerFacade._isLocalProxyUrl` 只在 host 为 loopback **且 path 以 `/proxy` 开头**时判为 `localProxy`，与 Android `ProxyUrls.isLocalProxy` 一致，避免本地直链夹具被误报为代理来源。

### B.4 自动化测试

`test/p10_c1_error_diagnostics_test.dart`（22 项）覆盖：

- 原生真实状态优先、无桥时状态保持 null、409/422 等未单列 4xx 保留真实码。
- 401/403/404/408/410/416/429/500/503 映射。
- DNS/TLS/connection/timeout/parse/decode/DRM/proxy/unknown 分类。
- 旧符号 `ERROR_CODE_IO_BAD_HTTP_STATUS` 无真实状态时不伪造。
- 脱敏、Native 通道映射、fail-closed、初始化与播放中错误、`localProxy` 仅在 `/proxy`。

### B.5 Fold6 Release 实测（APK 2505）

- 夹具线路 D 第 2 集返回 `/status/404`；清 logcat 后点击播放。
- logcat（pid 19645，Release 包）：

```text
12-23 09:47:38.999 19645 19645 I M3C     : read ok code=ERROR_CODE_IO_BAD_HTTP_STATUS status=404 causes=1 stage=open
12-23 09:47:39.000 19645 19645 I flutter : PLAYER phase initializing -> failed err=present diag=HTTP_404
```

- `playback_diag.jsonl` 原字段（节选）：

```json
{"evt":"playback_error","stage_name":"media3_prepare","contract":"playback_error.v2","category":"HTTP_404","http_status":"404","error_code":"ERROR_CODE_IO_BAD_HTTP_STATUS","request_stage":"open","media_type":"unknown","retryable":"false","source_type":"remote","error_source":"native_bridge"}
```

证据：`M3CatVod/docs/evidence/p10_c/c1_release_404_diag.txt`（已提交）。

**UI 呈现说明**：本阶段测试工作区包含 P9 未提交的 `ref_player_stage.dart`，播放器阶段实际使用 P9 的 Ref 布局，错误卡片文本未在截图路径中呈现；C1 的结构化诊断由 `playback_error` 事件与原生 logcat 验证。此项记为 **UI_ONLY（受 P9 WIP 影响，不作为 C1 失败）**。

---

## C. C2 — Release DASH 的 R8 XmlPull 修复

### C.1 现象

APK 2502（C1 首版）在 Fold6 上播放本地 DASH 清单时黑屏，未发出 MPD 请求。logcat：

```text
java.lang.RuntimeException: Couldn't create XmlPullParserFactory instance, Cause: by1: ... resource not found: /META-INF/services/org.xmlpull.v1.XmlPullParserFactory
  at androidx.media3.exoplayer.dash.DashMediaSource$Factory...
  at io.flutter.plugins.videoplayer.VideoPlayerPlugin.createForTextureView...
```

`android/app/build.gradle.kts` 的 release 配置启用 `isMinifyEnabled = true` 与资源收缩；R8 删除了 `kxml2`/`xpp3` 实现并裁掉 `META-INF/services/org.xmlpull.v1.XmlPullParserFactory` 服务文件。只保留工厂类仍会在混淆后出现 `NoSuchMethodError: newPullParser`，因此最终规则按整包 API 保留：

```proguard
-keep class org.xmlpull.** { *; }
-keep class org.kxml2.** { *; }
```

### C.2 验证

- `gradlew.bat :app:minifyReleaseWithR8` 后 `minifyReleaseWithR8/base.jar` 中包含 `META-INF/services/org.xmlpull.v1.XmlPullParserFactory`。
- APK 2504 起 DASH 真机可起播（详见 §I）；APK 2506 重测 DASH 成功：
  - `/__state.dash_hits`：`manifest=1`，`v0..v8` 与 `a0..a8` 初始化/分段请求存在。
  - 截图显示视频帧：`c2_dash_fold_inner_1.png`、`c2_dash_fold_outer.png`、`c2_dash_fold_inner_2.png`。

### C.3 影响

- 修复前任何使用 Media3 DASH 的 Release 包都会在创建播放器阶段失败；该修复属生产必要条件，不引入新依赖。

---

## D. C2 — JS 站重放缓存与刷新真实生效

### D.1 根因

`lib/catvod/js/js_spider_engine.dart` 的网络重放机制用 JS 侧 `__m3HttpCache` 让快速引擎内的 `req()` 在当前顶层调用的多个 round 间复用响应；此前该缓存跨顶层调用残留，导致同一 URL（特别是 `playerContent` 的刷新请求）永远返回旧正文，播放地址、Cookie 代际变化不生效。

### D.2 修复

- 顶层 `invokeWithHttp` 入口调用 `_resetHttpReplayCache()`；JS 侧注入：

```js
function __m3HttpReset() { __m3HttpCache = {}; __m3HttpMissing.length = 0; return true; }
```

- 只清理上一次顶层调用的缓存，单次调用内多 round 的缓存行为保持不变。
- `_runtime == null` 时直接返回，不因清缓存提前初始化 runtime（避免影响冷启动探针路径）。
- 新增 `test/p4_js_http_replay_test.dart` 回归测试：跨顶层调用必须拿到新的播放地址与 header/cookie。

### D.3 Fold6 真机刷新验证（APK 2505）

夹具 epA3 首次 `/api/play` 返回 `/hls/expired.m3u8`（HTTP 403）与 `X-P10C: ok`、`Cookie: p10c=old; gen=1`；第二次返回 `/hls/master.m3u8?try=2` 与 `Cookie: p10c=refreshed; gen=2`。

实测结果（`c2_refresh_403_200.txt`）：

- `play_counts={"epA3":2}`。
- `manifest_hits={"expired":4,"master":1}`（4 次为 Media3 对首个 403 的连接重试）。
- 刷新后 `variant` 与 `seg1..seg5` 全部携带 `p10c=refreshed; gen=2` 与 `X-P10C`。
- `playback_diag.jsonl` 同一 `sid=ee9d5ca7`：`HTTP_403` → `media_type_detected hls` → `player_initialized ms=318 dur_ms=50000 width=320 height=184`。
- 截图：`c2_hls_refresh_playback.png`（可见视频画面）。

结论：刷新后新地址、新 header、新 Cookie 已实际用于后续全部 HLS 请求，不再沿用旧响应缓存。

---

## E. C2 — 严格同集匹配与有限恢复预算

### E.1 同集匹配

- 单元测试：线路 B 的 `EP02` 归一化命中当前「第2集」；线路 C 缺第 2 集时返回 `unmatched`，不回落到第 1 集；重复等价集名不猜测；空集名/空线路不匹配。
- 真机：从线路 B 第 2 集播放（`epB2`，带 header/cookie，服务端 `epB2=1`，`master/variant/seg1..5` 均 `has_x=true`、`cookie=p10c=1; gen=1`），手动触发「更多 → 切换线路」到缺第 2 集的线路 C：
  - 界面提示：**「目标线路没有找到当前集，已保持当前播放」**（`c2_line_match_missing.png`）。
  - 服务端计数保持 `epB2=1`，未发出其它集或首集的 `/api/play`。

### E.2 RecoveryBudget

代码常量（`lib/catvod/playback_recovery.dart`）：`maxRefreshes=2`、`maxReResolves=2`、`maxSwitches=2`、`window=20s`；`beginNewTask()` 重置计数并开启新窗口；`tryConsume(action)` 才实际扣减；404 属于地址问题，走 `reResolveAddress`，不反复 `retrySame`。

真机：单线路全 404 的「P10C 预算测试片」第 1 集（`epF1`），单任务内只发出 3 次 `/api/play`（初始 + 2 次重解析），随后停止并交给用户；logcat 三次失败时间 09:26:06.072 / 09:26:09.185 / 09:26:12.337，服务端 `play_counts={"epF1":3}`。证据：`c2_budget_exhausted.txt`、`c2_budget_exhausted.png`。

说明：设备端这次验证的是「单任务上限与停止」；「`beginNewTask` 后重置」由自动化测试（C1/C2 断言）覆盖。Media3 单个 403 可产生 4 次原始 HTTP 重试，但 RecoveryBudget 统计的是恢复动作次数，二者不混用。

---

## F. C2 — HLS/DASH 内外屏切换

### F.1 HLS

- 线路 A 第 2 集 `epA2`（带 header/cookie）起播后执行 `cmd device_state state 0`（外屏）再 `state 3`（内屏）。
- 外屏 968×2376 与回到内屏 1856×2160 均显示连续视频画面；服务端日志持续收到 master/variant/segments 请求与 header/cookie（带内平台切换，未新增 `/api/play`）。
- 截图：`c2_hls_fold_outer.png`、`c2_hls_fold_inner_after.png`。

### F.2 DASH

- 线路 A 第 1 集 `epA1` 起播后同样切换内→外→内。
- 三张截图显示视频内时间码连续推进：**PTS 00:00:05.467 → 00:00:11.367 → 00:00:17.397**，证明切换屏幕期间播放未中断、未回到 00:00。
- 截图：`c2_dash_fold_inner_1.png`、`c2_dash_fold_outer.png`、`c2_dash_fold_inner_2.png`。

### F.3 说明

- `cmd device_state` 是系统 DeviceStateManager 的折叠态切换，不等同人工物理折弯；已在证据说明中注明。
- DASH 仍走仓库既有的直链降级口径（本地代理不做 MPD 重写）；此轮验证的是 DASH 在 Release 与屏幕切换下的播放连续性，而非 DASH 代理改写。

---

## G. C2 — 代理路径与生产 SSRF 策略

- 为不经过 JS 站的直返路径，构造了最小 csp/jar 站点：`type=3`、`sitekey=p10c_csp`、`api=csp_p10c`，`spider` 指向本地 `spider.jar`。该站点在 `_api.player` → `_finalizePlayback` → `_attachProxy` 链路中真正创建了本地媒体代理。
- 由于夹具把 HLS 地址放在 `http://127.0.0.1:8765/...`，生产 `ProxySecurity` 按 SSRF 策略阻断回环上游：

```text
PROXY hls blocked url_len=46 reason=blocked address 127.0.0.0/8
PROXY request do=m3u8 url_len=62 status=403 ms=2
```

- Media3 收到本地代理返回的 403，Release 诊断正确记录 `HTTP_403`、`source_type=localProxy`、`error_source=native_bridge`（`c2_csp_proxy_403.txt`）。
- 结论：**代理路由与错误链路已验证；HLS 经本地代理成功转发在本地回环夹具上为 BLOCKED**。未修改 `ProxySecurity` 的 loopback 策略来制造成功证据；真实外网源的 HLS 代理成功证明沿用 P10-B 的既有证据，不在本阶段重复声称。

---

## H. 自动化测试与静态分析

### H.1 Flutter 测试

- 修复后全量：`flutter test --no-pub` → **2840 passed，9 skipped**（`All tests passed!`）。运行环境需将 `C:\Users\Administrator\AppData\Local\Pub\Cache\hosted\pub.dev\flutter_js-0.8.7\windows\shared` 加入 `PATH`。
- 本阶段定向回归（3 文件）：`test/p10_c1_error_diagnostics_test.dart`、`test/p10_c2_playback_reliability_test.dart`、`test/p4_js_http_replay_test.dart` → **51 passed**。
- C2 新测试 `test/p10_c2_playback_reliability_test.dart` 共 20 项：
  - 播放地址刷新：4（新 URL/Cookie、仅 header 变化、空地址不覆盖、内容一致 changed=false）
  - 严格同集匹配：4（EP02 归一化、缺集 unmatched、重复等价集名、空输入）
  - 404 有限预算：5（2 次重解析→换线→askUser、手动钉线不自动换、无下一线路、换线不恢复重解析次数、新任务重置）
  - TLS/代理/无真实状态码：3
  - 媒体传输计划：4（带 header HLS、无 header HLS、DASH MPD、query/mimeHint）
- 全量首次运行曾暴露 4 个 JS 探针失败，原因是 `_resetHttpReplayCache` 在 runtime 尚未加载时尝试求值；加入 `_runtime == null` 守卫后恢复，重跑全量通过。

### H.2 静态分析

- `flutter analyze --no-pub lib`：**0 error / 90 warning / 293 info**（共 383 issues）。
- `gradlew.bat :app:compileDebugKotlin --console=plain`：BUILD SUCCESSFUL。
- `gradlew.bat :app:minifyReleaseWithR8 --console=plain`：BUILD SUCCESSFUL，服务文件保留。

---

## I. APK 构建与 Fold6 验收

### I.1 构建记录

| versionCode | 构建目的 | 大小（B） | SHA-256 | 备注 |
|---|---:|---:|---|---|
| 2502 | C1 初版 | 41,196,916 | `5EE59C0E53C45E12546DEB098CFA01F1107883AFF27F8799512475EE65431C42` | DASH 触发 R8 XmlPull 问题；C1 404 首次诊断 |
| 2505 | C1+C2 主验证包 | 41,287,411 | `0162FFE6E6DE131F76B79D9F6D599AD240BB3BFF4FBDD357DCC883400897B928` | 2505 为主证据包（刷新/线路/预算/折叠/404） |
| 2506 | C2 最终源码包 | 41,287,571 | `1C485826F04D57F997AF74D24CE5D4880E7C4F1045BFB67419917297EA027C0F` | 含最后的 runtime-null 守卫；HLS/DASH 冒烟通过 |

- 2504 为放宽 R8 keep 后的首个 DASH 成功包；2503 用于定位 `newPullParser` 二次失败。
- APK 2506 安装：`versionCode=2506`、`versionName=0.1.0`、`minSdk=24`、`targetSdk=37`。

### I.2 最终 APK 2506 最小冒烟

- **HLS**：`play_counts={"epA2":1}`，`manifest_hits={"master":1}`，variant 与 seg1..seg5 均收到；`has_x=true`、`cookie=p10c=1; gen=1`；截图可见视频画面。
- **DASH**：`play_counts={"epA1":1}`，`dash_hits` 含 manifest 与 `v0..v8`/`a0..a8` 初始化与分段请求；截图可见视频画面（PTS 00:00:05.467）。

### I.3 观看记录与设备状态

- 测试前数据备份 SHA-256：`8C4060E9D858D771237FC1155CEC28152104CC2FDB486894DCD0340BF7278ED9`。
- 测试后恢复备份并复核：`shared_prefs/FlutterSharedPreferences.xml` SHA-256 与备份一致；`watch_history` 为 2 条原记录（position 2856440 / 796294），当前订阅恢复为原 `http://www.饭太硬.cc/tv`。
- 最终设备已 force-stop 应用并恢复展开态（`cmd device_state` 为 `OPENED`）；`adb reverse tcp:8765` 与本地夹具服务已停止/移除。

---

## J. 证据清单（`M3CatVod/docs/evidence/p10_c/`）

| 文件 | 内容 |
|---|---|
| `README.md` | 证据索引、脱敏说明（设备型号保留、序列号移除） |
| `c1_release_404_diag.txt` | APK 2505 Release 真实 404 诊断（logcat + JSON 节选） |
| `c2_refresh_403_200.txt` | epA3 403→刷新新地址/新 Cookie 后 HLS 成功（服务端计数与诊断） |
| `c2_budget_exhausted.txt` | 单线路全 404：3 次尝试后停止 |
| `c2_csp_proxy_403.txt` | csp jar 进入代理→SSRF 回环阻断（HTTP 403）链路证据 |
| `c2_fixture_detail.png` | 本地测试片详情页（线路 A–E） |
| `c2_csp_fixture_detail.png` | csp 代理夹具详情页（线路 P，2 集） |
| `c2_line_match_missing.png` | 缺集时保持当前播放的提示 |
| `c2_budget_exhausted.png` | 预算耗尽后的播放器界面 |
| `c2_hls_refresh_playback.png` | 刷新后 HLS 视频画面 |
| `c2_hls_fold_outer.png` | HLS 外屏画面 |
| `c2_hls_fold_inner_after.png` | HLS 回到内屏后的画面 |
| `c2_dash_fold_inner_1.png` | DASH 内屏（PTS 5.467） |
| `c2_dash_fold_outer.png` | DASH 外屏（PTS 11.367） |
| `c2_dash_fold_inner_2.png` | DASH 回内屏（PTS 17.397） |

夹具脚本（`test_server.py`、本地公开媒体片段、`spider.jar` 源码/构建物、原始日志）保留在本机 `_p10c_work/`，未纳入仓库；原始设备日志含内部 URL/host，未提交。

---

## K. C3 — FongMi Kernel 依赖与三方案审计

完整审计见 `M3CatVod/docs/migration/MAZHA_P10_C3_KERNEL_DEPENDENCY_AUDIT.md`（提交 `97bb8fb`）。

### K.1 关键事实

- MAZHA host：minSdk 24、targetSdk 37；release 开启 minify，签名来自 `signingConfig = debug`（`android/app/build.gradle.kts:44-46`）。
- 仓库本地 `android/kernel-quickjs/libs/runtime-release.aar` 1,261,894 B、`wrapper-java.jar` 768,688 B；独立工程 `quickjs_runtime_host` 的 debug APK 3,618,820 B。
- 设备曾安装的 `com.fongmi.runtime.quickjs` 为 versionCode 112/1.1.2，flags 含 DEBUGGABLE，签名 `f075bf18`（对应当前 debug 签名）。
- 官方 catalog（FongMi/Release `module` 分支，HEAD `ca6641c0f9bb61a001f6c11c78debbd94e6403a9`）：quickjs **1.1.6 / versionCode 116**，arm64 2,429,061 B（sha256 `1e53cf0b...6050c78`），armv7 1,949,413 B（sha256 `9cfd0d51...e9d9f`）；本轮只核对 catalog 元数据，未下载/安装官方 116 包，未核对官方签名。
- 上游许可证：FongMi/TV `LICENSE.md` 为 GPL-3.0；HarlonWang/quickjs-wrapper 为 Apache-2.0；quickjs-native 为 MIT；许可证义务需随发行形态一并核对。
- MAZHA 侧 `RuntimeModule.java`：模块 `quickjs`、包名 `com.fongmi.runtime.quickjs`、native `libquickjs-wrapper.so`、compatId `fongmi-quickjs-ng-0.17-v13`、entryClass `com.fongmi.quickjs.RuntimeEntry`；要求 runtime APK 签名与 host 匹配、`assets/runtime.json` 精确匹配、`assets/js/lib/net.js` 与 `spider.js` 存在且 native 为 STORED、`createEntry` 的 classloader 必须为 PluginLoader；`on` 仍返回 `on_not_authorized`。
- `KernelBridge.kt` 对 `on` 返回 `on_not_authorized`；`RouteCore.kt` 的 `kernelVerified=emptySet()`（S5 0/48）。

### K.2 三方案

| 方案 | 内容 | 结论 | 前置条件 |
|---|---|---|---|
| A 保持 Media3（推荐） | 不启用 Kernel；本阶段可靠性修复均可独立生效 | **推荐/当前选择** | 无新增 |
| B Media3 + Kernel 双轨 | 在 Media3 之外按需评估外部 runtime 模块 | **PARTIAL/BLOCKED（待条件）** | 生产签名方案与 runtime 签名匹配；metadata/compatId/ABI/minSdk 一致；授权与 `kernelVerified` 白名单机制；GPL/Apache/MIT 合规评审；独立 audit 通过 |
| C 全量替换为 FongMi Kernel | 以 Kernel 取代 Media3 | **BLOCKED** | 上述全部条件 + 完整功能对齐/回滚方案；本阶段不启动 |

C3 未修改任何运行时行为，未启用 `on`，未扩展 `kernelVerified`，未修改代理安全策略。

---

## L. 风险、限制与未决事项

1. **P9 WIP 与构建工作区**：C1/C2/C3 提交均未暂存或修改 P9 内容；但本轮真机 APK（2502–2506）从包含 P9 未提交修改的工作区构建，因此 Dock/Ref 播放器布局与截图中的 UI 呈现含 P9 WIP。P10-C 的验收结论以传输计划、HTTP 请求、日记事件、原生 logcat 与播放器帧/时间码为准，不将 P9 UI 现象归因于本阶段。最终代码提交与 P9 隔离校验见 §N。
2. **HLS 经代理成功未在本轮复现**：JS 站的 HLS 直返路径不经过 `_finalizePlayback`；csp 站成功进入 `_attachProxy` 但被生产 `ProxySecurity` 的 loopback 阻断规则拦下（HTTP 403）。真实外网源的 HLS 代理证据沿用 P10-B，未在本地夹具上重复证明。
3. **DASH 代理改写**：仓库既有行为为 DASH 计划 `needsProxy=true` 但 `_attachProxy` 直链降级；本轮 DASH 真机验证为直链/Release 播放，不是 MPD 代理改写。
4. **Release 错误 UI 卡片**：受 P9 Ref 播放器布局影响，本轮未在屏幕看到错误卡片正文；诊断事件与原生桥已验证。C1 的 UI 呈现标为 UI_ONLY。
5. **RecoveryBudget 新任务重置**：真机确认单任务上限与停止；`beginNewTask` 重置由单元测试覆盖，未另做真机跨任务序列。
6. **状态码真实性**：`httpStatusCode` 只接受原生 `InvalidResponseCodeException` 的 `100..599`；无原生桥时保持 null，不伪造。`errorMessage` 经脱敏后可能保留纯主机名，但不含完整 URL/凭据。
7. **反射依赖**：原生桥依赖 `VideoPlayerPlugin`/`VideoPlayer` 的 proguard keep 规则；任何插件升级或额外混淆规则收紧都需重新验证 Release。
8. **测试夹具**：公开测试流仅在本地 127.0.0.1 使用；生产代理的 SSRF 策略未为测试放宽。

---

## M. 复现步骤

### M.1 自动化

```powershell
cd "D:\Programs\DeepSeek Harness\ANDMD3\M3CatVod"
$env:JAVA_HOME = "D:\dev\jdk21"
$env:PATH = "C:\Users\Administrator\AppData\Local\Pub\Cache\hosted\pub.dev\flutter_js-0.8.7\windows\shared;" + $env:PATH

flutter test --no-pub
flutter test --no-pub test/p10_c1_error_diagnostics_test.dart test/p10_c2_playback_reliability_test.dart test/p4_js_http_replay_test.dart
flutter analyze --no-pub lib
cd android
.\gradlew.bat :app:compileDebugKotlin --console=plain
.\gradlew.bat :app:minifyReleaseWithR8 --console=plain
cd ..
flutter build apk --release --no-pub --build-number 2506
```

### M.2 真机（需本地夹具，夹具未入库）

1. 启动 `_p10c_work/test_server.py`（127.0.0.1:8765）并执行 `adb reverse tcp:8765 tcp:8765`；本机媒体片段位于 `_p10c_work/media/`。
2. 安装 APK：`adb install -r build\app\outputs\flutter-apk\app-release.apk`。
3. 在「我的 → 订阅源 → 添加点播源」添加 `http://127.0.0.1:8765/config.json`（主夹具）或 `config_csp.json`（csp 夹具）。
4. 首页 → 测试分类 → P10C 本地测试片 → 线路 A 第 2 集（HLS）/ 第 1 集（DASH）/ 第 3 集（403 刷新）；线路 B 第 2 集后「更多 → 切换线路」验证严格匹配；P10C 预算测试片验证 404 上限。
5. 折叠态：`adb shell cmd device_state state 0`（外屏）、`state 3`（内屏）。
6. 日志：`adb shell su -c 'cat /sdcard/Android/data/com.m3catvod/files/playback_diag.jsonl'`（含内部 URL，勿直接入库）；logcat 过滤 `M3C|PLAYER phase`。

---

## N. Git 提交、推送与三方核对

（报告提交与推送结果已回填；最后的回填提交为 docs-only 修订。）

- 基线与保护：`a456810f865ca33240b4b7b4fcfa7049dcd530dd`；P9 核对见 §A。
- 提交链：
  1. `d2d824e8aa06b6a14e3261b56ebfa6a8ca2826a6` — `MAZHA-P10-C1-RELEASE-ERROR-DIAGNOSTICS`
  2. `570077af824c447731021f225036c76178e8a91e` — `MAZHA-P10-C2-PLAYBACK-RELIABILITY`
  3. `97bb8fb35cfb040d1308afecc5a48ba9d6a43bfa` — `MAZHA-P10-C3-KERNEL-DEPENDENCY-AUDIT`
  4. 本报告提交：`ed92a8b9cb6226073fce19118e06d3065280d37a` — `MAZHA-P10-C-PLAYBACK-RELIABILITY-R2-REPORT`
  5. 回填提交：docs-only 修订（标题 `docs(p10-c): 回填报告提交与推送三方核对`；SHA 见最终 `git log -1`）
- 远端：`https://github.com/zuopie2024/MAZHA.git`，分支 `main`，`git push origin main`（非强制）。
- 三方核对命令：

```powershell
git rev-parse HEAD
git rev-parse origin/main
git ls-remote origin refs/heads/main
```

- 报告提交推送后核对结果：`HEAD=origin/main=ls-remote=ed92a8b9cb6226073fce19118e06d3065280d37a`；仓库 `origin/main` 由 `a456810` 快进到 `ed92a8b`（4 个提交 C1/C2/C3/报告）。回填提交为随后的 docs-only 提交，推送后以 `git log -1` 为最终 HEAD。
- P9 核对（报告提交推送后、回填前）：`files=27 same=23 diff=4`（MainActivity.kt、navigation_dock.dart、ref_player_stage.dart、player_stage.dart）；`worktreeStatusLines=25`；`aheadBehind=0 0`。

---

## O. 验收状态对照

| 项目 | 状态 | 说明 |
|---|---|---|
| C1 统一错误模型与恢复映射 | **PASS** | 22 项测试 + 全量回归 |
| C1 Release 原生真实状态/错误码 | **PASS** | Fold6 APK 2505 `HTTP_404` + `native_bridge` |
| C1 Release 错误卡片 UI | **UI_ONLY** | 受 P9 Ref 舞台布局影响；诊断事件已验证 |
| C2 Release DASH R8 修复 | **PASS** | APK 2504/2505/2506 DASH 起播与分段请求 |
| C2 JS 响应缓存/刷新地址与 Cookie | **PASS** | 真机 403→200、新 Cookie 全链路生效 |
| C2 严格同集匹配 | **PASS** | 真机缺集提示并保持当前播放；单元测试覆盖 |
| C2 RecoveryBudget 上限 | **PASS** | 真机 3 次尝试后停止；单元测试覆盖重置 |
| C2 HLS 内外屏切换 | **PASS** | 外屏/内屏连续画面，带 header/cookie 请求持续 |
| C2 DASH 内外屏切换 | **PASS** | PTS 5.467→11.367→17.397 连续 |
| C2 HLS 经本地代理成功转发 | **BLOCKED** | 生产 SSRF 策略阻断回环上游（403） |
| C2 DASH 代理改写 | **PARTIAL** | 既有直链降级口径；本轮未实现 MPD 改写 |
| C3 三方案与依赖审计 | **PASS** | 文档提交 `97bb8fb` |
| 设备观看记录保护与恢复 | **PASS** | 恢复后 prefs SHA-256 与备份一致，2 条原记录 |
| P9 保护 | **PASS** | 无暂存/提交 P9；verify_p9 一致 |
| 不引入 MPV / Dock 未改 / 不启用 Kernel | **PASS** | 生产代码与提交范围确认 |

---

## P. 本阶段文件清单

### 生产代码

- `android/app/src/main/kotlin/com/m3catvod/PlaybackErrorBridge.kt`（新）
- `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`（仅 C1 挂载 hunk 入提交）
- `android/app/proguard-rules.pro`（C2 保留 XmlPull/kxml2）
- `lib/catvod/playback_error_diagnostics.dart`（新）
- `lib/catvod/playback_recovery.dart`（tls/proxy 与映射）
- `lib/catvod/js/js_spider_engine.dart`（重放缓存清理）
- `lib/ui/player/controller/playback_error_bridge.dart`（新）
- `lib/ui/player/controller/player_facade.dart`（诊断接入、`localProxy` 判定）
- `lib/ui/player/controller/player_snapshot.dart`（`errorDiagnostics`）
- `lib/ui/player/player_view.dart`（诊断回调与恢复驱动）
- `lib/ui/player/widgets/player_stage.dart`（诊断回调，hunk 隔离）
- `lib/diag/diag_event.dart`（白名单与脱敏）

### 测试

- `test/p10_c1_error_diagnostics_test.dart`
- `test/p10_c2_playback_reliability_test.dart`（新）
- `test/p4_js_http_replay_test.dart`（追加回归）

### 文档与证据

- `docs/migration/MAZHA_P10_C_PLAYBACK_RELIABILITY_R2.md`（本报告）
- `docs/migration/MAZHA_P10_C3_KERNEL_DEPENDENCY_AUDIT.md`
- `docs/evidence/p10_c/`（README + 4 个文本证据 + 10 张 PNG）

---

## Q. 关键决策与理由

1. **不 fork `video_player_android`**：用 Media3 已保存的 `playerError` 做只读反射读取，降低第三方维护分叉成本；proguard 保留 + fail-closed 与既有 `QualityProbeBridge` 一致。
2. **状态码只认真实原生响应**：任何来自异常字符串的 `Response code` 都保留为未验证信息，不生成伪 HTTP 分类；避免旧问题回归。
3. **JS 缓存按顶层调用清理**：只修复跨调用旧响应，单次调用内多 round 的重放机制保持原样，避免影响现有 JS 站兼容性。
4. **严格同集匹配优先于自动换线**：缺集时保持当前播放并向用户提示，避免跳集造成错集观看。
5. **C3 保持 Media3**：FongMi runtime 在签名、metadata、classloader、授权白名单与许可证方面均存在明确门槛，生产启用前需单独审计，不宜在可靠性阶段引入变量。

## R. 交付声明

- 本报告中的状态码、错误分类、刷新结果、预算次数与内外屏画面均来自实际运行的 APK 或自动化测试；未伪造、未用截图替代动效/真机结论。
- 本地回环代理被生产 SSRF 策略阻断属于观察到的真实结果，已标为 BLOCKED，未通过修改生产策略获取成功证据。
- P9、旧 P10 报告、R3 证据与无关工作区内容未被暂存、提交或删除。
- 本阶段提交不含 MPV、不含 Dock 修改，不启用 FongMi Kernel。
