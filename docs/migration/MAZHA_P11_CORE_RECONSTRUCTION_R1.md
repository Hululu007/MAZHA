# MAZHA P11 核心源码重建 R1

- 阶段：P11-CORE-RECONSTRUCTION-R1
- 基线 HEAD：`108544529eebc8b44d190d39260d5f96384ad481`
- 实施日期：2026-12-24
- 范围：Dart 数据/解析/播放/云盘/HTTP/诊断主链路；不动 P9 工作区；不启用原生 kernel-vod 作为生产路由；不改 Python/外部 runtime APK 支持面。

## 1. 结论

本轮把源码配置、JS HTTP、播放解析、网盘分享和播放落地收敛到统一入口，并补齐了导致线上表现不稳定的几类结构性问题：

- **最终判定：PARTIAL**（P11 核心重构、自动化、Release/Fold6 与仓库交付已完成；原生 runtime、真实网盘授权和全类型站源覆盖仍有明确缺口，按域判定见 §7；不得把本判定表述为全量 PASS）。

- 配置加载现在会保留 `stale/error` 可信度元数据；配置切换/关闭会话时会释放 JS 客户端；启动时不再在 widget build 里发起夸克凭据网络探活。
- JS 站源的网络请求统一经过受 `TvBoxNetworkGuard` 保护的 `TvBoxHttpClient`，脚本看到真实状态码/响应头/响应体，不再被固定伪装为 `200`；请求头不再在宿主重放时丢失。
- `PlaybackResolver` 统一 direct/parser/sniff 三路解析，parser 失败不再被嗅探兜底静默掩盖；解析头会合并进后续 MediaPlan/代理决策。
- 网盘注册表新增百度、UC Provider；分享展开、选集、`clouddrive://` 句柄和 `quark://` 路径统一走 Provider 与 `_finalizePlayback`，修复了 Quark 路径绕过代理/安全策略的问题。
- 补齐了站点扩展并发上限/超时、站点并发等待超时、JS 脚本缓存 LRU、直播缓存与 Header 上限、直播 stale 错误透传、Aliyun 分享分页、云盘下载缓存敏感头保护。
- 诊断日志统一脱敏 URL query/fragment 与 Cookie/Token/口令；修正 `type=4` 被误当 JS runtime 的健康判定，改按 API 形态判断 JS runtime。
- FongMi 对标审计已完成，见 [MAZHA_P11_FONGMI_COMPARISON_R1.md](MAZHA_P11_FONGMI_COMPARISON_R1.md)。

## 2. 关键实现

### 2.1 P1 配置可信度、会话与生命周期

- `lib/catvod/catvod_repository.dart`
  - `ParsedConfig` 增加 `fromCache/stale/error/version` 与 `hasTrustWarning`；缓存命中、校验失败或 stale 结果会携带元数据返回，不再表现得与新鲜配置一致。
  - `parse()` 支持 `force`、`expectedSha256`、`verifyDependencies`，并向底层配置仓库透传校验参数；应用激活配置时调用 `parse(..., verifyDependencies: true)` 并加 45 秒超时。
  - `applyConfig` 成功后释放旧 JS 客户端；失败保留旧状态。`closeSession` 在 `routeMode=off` 下也会关闭会话并标记关闭，不再静默跳过清理。
- `lib/catvod/quark_pan.dart`
  - `QuarkCredential` 单飞加载、只在本地读取/迁移旧凭据；启动不再做网络探活。
  - 新增 `validateSession()`：仅明确的 `401/20002` 才清除会话；网络异常/超时保留 cookie 并返回未知/有效。
  - 保留测试注入入口 `debugStore`、`debugSessionProbe`、`debugResetForTest`。
- `lib/app.dart`、`lib/main.dart`、`lib/providers/catvod_providers.dart`
  - 移除 build 中的 `unawaited(QuarkCredential.load())`；改为启动时在单文件源加载后执行凭据加载和后台校验。

### 2.2 P2 受保护 HTTP 与 JS 真实响应

- `lib/tvbox/tvbox_http_runtime.dart`
  - `TvBoxHttpClient.request()` 提供通用方法/自定义头/任意 body/超时/最大字节/重定向控制，所有请求经 `TvBoxNetworkGuard`。
  - 重定向时处理 301/302（POST 转 GET、清 body 及相关头）、303（转 GET）、跨 host 剔除 Cookie/Authorization/Referer 重建；request 复制头时屏蔽 `Host`/`Content-Length`。
- `lib/catvod/catvod_repository.dart`
  - `_getBytes`（订阅/直播清单等）与 `_probeMedia`（媒体 Range 探测）在生产路径改用受保护 HTTP；显式注入 Dio 的测试路径保留以兼容既有 fixture。
  - 重试覆盖 Dio/Timeout/Socket/Http 异常；探测失败不再以“假成功”掩盖。
- `lib/catvod/js/js_http_transport.dart`（新增）
  - `createTvBoxJsHttpFetcher()` 将 `JsHttpRequest` 转为 `TvBoxHttpClient.request()`，复用 cookie jar 与 guard，返回 `JsHttpResponse`（状态码、头、正文、最终 URL）。
- `lib/catvod/js/js_spider_engine.dart`、`js_site_client.dart`、`js_site_probe.dart`、`js_script_cache.dart`
  - 宿主 `http()/request()/fetch()` 返回包含 `status/code/ok/headers/content/body` 的响应对象；`req()` 返回正文。
  - 请求头参与缓存 key（FNV-1a），不同头不会串用响应；POST body/headers/JSON 自动处理。
  - 宿主重放使用 `seedHttp(key, body, statusCode, headers)` 写回真实响应；修复了 `JSON.stringify` 双重转义导致重放请求头全部丢失的问题。
  - 移除旧的 `dioJsHttpFetch` 裸 Dio 路径。

### 2.3 P3/P5 播放解析与统一落地

- `lib/catvod/playback_resolver.dart`（新增）
  - `PlaybackResolver.resolve()` 返回 `PlaybackResolution{url, headers, source, parserName, elapsedMs}`；`source` 为 `direct/parser/sniff`。
  - 统一 direct 识别、`ParseEngine.selectParsers` + `parse` 调用、仅无匹配 parser 时的显式 `sniff`；parser 失败抛出带 code/retryable/cause 的 `PlaybackResolutionException`，不再被嗅探兜底掩盖。
  - 超时、空结果、HTTP、解析失败、嗅探失败分别有稳定错误码；日志摘要不打印完整签名 URL。
- `lib/catvod/catvod_models.dart`
  - `PlayerContent.withHeaders()` 用于合并 parser 返回 headers。
- `lib/catvod/catvod_repository.dart`
  - JS、HTTP、native、cloud 等播放路径统一经 `_resolvePlaybackContent` -> `PlaybackResolver` -> `_finalizePlayback`；空 URL 保留既有内核行为。
  - `SourcePlayException` 增加 `code/stage/cause`；解析/网盘异常向调用方暴露稳定阶段与原因。
  - 原审计提出的独立 `PlaybackSink` 没有再建一层平行抽象；P3 的解析结果 + `_finalizePlayback`（MediaPlan/ProxyDecision/Media3 交接）已被作为 P5 收敛路径，并覆盖 quark/clouddrive/普通站的所有出口。

### 2.4 P4 云盘 Provider、分享与直链

- 新增 `lib/catvod/cloud_http.dart`
  - `CloudHttpTransport` 抽象；`TvBoxCloudHttpTransport` 用 `TvBoxHttpClient.request()` 发请求，每个云盘 API 请求使用独立 siteKey，避免共享 cookie jar 把网页 Cookie 串入云盘会话。
- 新增 `lib/catvod/uc_pan.dart`
  - UC 分享 token、目录分页、`/file/download` 取链；处理 `Set-Cookie` 合并、`pwd`/链接提取码、401/31001 等错误码与提取码错误分类。
- 新增 `lib/catvod/baidu_pan.dart`
  - 百度 `share/init?` 取 `t` 与 `share/verify` 提取码校验、`BDCLND` sekey、分享页 `shareid/uk`、`/share/list` 翻页、登录 uid/签名随机数计算、按 `fs_id` 取 `dlink`；`-7/105` 时交换 shareId/uk 重试一次。
- `lib/catvod/cloud_drive_provider.dart`
  - `CloudDriveProviderRegistry` 默认注册 `quark/aliyun/baidu/uc`。
  - 新增 `BaiduCloudDriveProvider`、`UcCloudDriveProvider`：分享解析、目录列表、直链解析与刷新；下载头只随请求传递，不在 `extra` 中持久化 Cookie/stoken。
  - Quark 的公开分享列表支持未登录列目录（下载仍需授权）。
- `lib/catvod/cloud_drive_playback.dart` 与 `lib/catvod/catvod_repository.dart`
  - 网盘分享统一走 `_expandPanShare`/`_playPanShare`：递归列目录（深度 3、文件上限 200、每目录最多 5 页）生成选集；Quark 保留 `quark://shareId/fileId` 兼容原有扫码/转存链路，其余 provider 使用 `clouddrive://play/<opaque>` 句柄。
  - `quark://`、`quarkown://`、`clouddrive://` 以及站点返回的网盘分享 URL 全部进入 `_finalizePlayback`，修复 Quark 路径绕过代理与私网策略的问题。
  - 已知网盘 scheme 缺少分享信息时返回稳定 `pan_scheme_unsupported`，不再只报笼统“只接入了夸克”。

### 2.5 P6 并发、缓存、刷新与分页

- `lib/catvod/catvod_repository.dart`
  - `_resolveSiteExts` 改为固定 4 worker 有界队列并保持站点顺序；单个扩展解析 30 秒超时。
- `lib/tvbox/site_registry.dart`
  - 并发槽等待增加 `acquireTimeout`（默认 30 秒）；超时移除 waiter，并把已获得的槽转交/释放。
- `lib/catvod/js/js_script_cache.dart`
  - 内存缓存改为 `maxMemoryEntries=64` 的 LRU；读取命中会刷新最近使用。
- `lib/tvbox/live_source_manager.dart`、`lib/catvod/live/live_probe.dart`
  - `LiveHeaderRegistry` 上限 5000；`_cache` 上限 64、EPG 缓存上限 16，按插入顺序淘汰。
  - `LiveLoad` 增加 `fromCache/error`；磁盘 stale 回退会保留错误，并由 `CatVodRepository.loadLive` 返回给调用方。
- `lib/catvod/cloud_drive_cache.dart`
  - 含 Cookie/Authorization/Proxy-Authorization/Set-Cookie 的下载结果不写入持久缓存；旧缓存读回时剥离敏感头并强制 `expiresAt=fetchedAt` 触发刷新。
- `lib/catvod/aliyun_pan.dart`
  - `listShareWithSession` 按 `next_marker` 聚合最多 20 页，修复超过首 100 条后列表为空。

### 2.6 P7 诊断脱敏与 type4 语义

- `lib/diag/diag_log.dart`
  - 新增 `redactDiagnosticLine()`：URL 的 query/fragment/路径 token 与 userInfo 脱敏；Cookie、Authorization、Proxy-Authorization、token/stoken、BDUSS、__puus、pwd/password/passcode、sign/signature、access_token/refresh_token 等键值脱敏；Bearer token 脱敏。
- `lib/catvod/aggregate_search_coordinator.dart`
  - `SourceDescriptor.isJsRuntime` 按 API 形态判断（`js_` 前缀、`.js` 后缀/带查询的 `.js` URL），不再以 `type == 4` 判断，避免把 CMS 扩展接口误当 JS 引擎；健康状态/告警随之修正。
- `test/source_health_e2e_test.dart` 更新 type4 扩展站点样例。

## 3. 自动化验证

- 全量测试（最终）：`flutter test --no-pub`（PATH 前置 quickjs DLL 目录，单独运行，不并行构建）→ `04:59 +3011 ~9: All tests passed!`，exit 0。完整日志名为 `_p11/full_tests_p11_stage3.log`（`*.log` 被仓库忽略），摘要见 `docs/evidence/p11/full_tests.txt`。
- P11 相关文件静态分析：`dart format` 41 文件 0 变更；`flutter analyze --no-pub` 41 项 `No issues found!`。
- P1–P4 核心契约与协议测试：`p11_core_p1_test.dart`(6)、`p11_core_p2_transport_test.dart`(4)、`p11_core_p3_playback_resolver_test.dart`(6)、`p11_core_p4_cloud_providers_test.dart`(14)；既有 JS/云盘/兼容测试批次全部通过。
- P6 稳定性测试：`p11_core_p6_stability_test.dart`(5) 与 `aliyun_pan_session_test.dart` 分页用例通过。
- P7 诊断测试：`p11_core_p7_diagnostics_test.dart`(4) 通过。
- type4 runtime 语义回归：`source_health_e2e_test.dart`(15) 通过，见 `docs/evidence/p11/type4_source_health_test.txt`。
- 证据文件位于 `docs/evidence/p11/`（`device_release.md`、`device_sweep.md` 为真机验收说明）。

## 4. 真机验收（Fold6）

- 设备：Samsung Galaxy Z Fold6 `SM-W9025`，Android 15 / API 35；使用既有真实订阅/源配置，安装 `adb install -r`，仅删除应用私有开发状态 `files/compat_sweep_state.json`（root），未清空用户配置/观看数据。
- Harness 包：versionCode 2527，`--dart-define=M3_COMPAT_SWEEP=true`；APK 大小 42,103,227 B，SHA-256 `39B1CCE80D098198CB927CC10D528296D9DCFA1F950DCCA0F8502489D3B2AB7B`。
- 真实 49 站 sweep 结果：49/49 完成，`ms=543134`，`fatal=[]`；home 28 PASS/16 EMPTY/5 FAIL，category 23 PASS/2 FAIL/3 EMPTY/21 N/A，search 14 PASS/10 FAIL/8 EMPTY/17 N/A，detail 23 PASS/1 FAIL/2 EMPTY/23 N/A；线路解析 29/74，播放运行 21 次，最终 play 11 PASS / 2 FAIL / 36 NOT_TESTED。11 个 PASS 站：MTV1、韩剧、光影、奶酪、风云、皮蛋、多多、Aid、虎牙js、斗鱼js、dr_兔小贝。2 个 FAIL 分别是花生（3 条线路均 HTTP 403 → Media3 Source error）与九五（3 条均 HTTP 404）；36 个 NOT_TESTED 是未产出可试线路/无可播候选，不等同 PASS。与 P10-H 同为 11/49 PASS；本轮 PASS 集合替换了上游变化的瓜子、有声小说（i14/i31），新增多多、虎牙js（i28/i33，i43 延续）；play FAIL 由 4 降为 2，NOT_TESTED 由 34 升为 36。sweep 日志无应用 FATAL/ANR。
- 播放 PASS 明细与证据：见 `docs/evidence/p11/device_sweep.md`、`p11_matrix.txt`、`p11_summary.json`。
- 普通 Release 包：`flutter build apk --release --build-number 2528`，APK 42,061,579 B，SHA-256 `67703ADD5595CDBF446F4EBD70C1850E8876A623BB852C906C56EB49DA3B42E5`；`adb install -r` 成功（versionCode 2528，保留既有订阅/配置/观看数据）。使用真实 `MTV1` 点播源：首页 6 分类 → 高清MV（30 部）→ 首条 MV → “继续观看”，Media3 1.9.2 初始化成功；`PLAYER init ok dur=0:03:56.600000 size=1916x1080 aspect=1.7740740740740741`，t2s–t8s `playing=true` 且进度 35885→41686 ms。证据：`docs/evidence/p11/device_release.md`、`release_apk_build.txt`、`release_playback_log.txt`、`screenshots/release_play_inner.jpg`。
- Fold6 内/外屏：播放中 `cmd device_state state 0` 切至外屏（`wm size` 968×2376），`topResumedActivity=com.m3catvod/.MainActivity`，外屏画面正常；`cmd device_state state 3` 回展开态 1856×2160，t26s 出现一次瞬态暂停后 t28s 恢复 `playing=true pos=61623`；全程无 FATAL/ANR。该切换为系统 DeviceStateManager 的真实外屏/内屏切换，非人工物理合盖。证据：`docs/evidence/p11/device_release.md`、`release_fold_log.txt`、`screenshots/release_play_outer.jpg`。

## 5. FongMi 对标与未完成项

完整审计见 [MAZHA_P11_FONGMI_COMPARISON_R1.md](MAZHA_P11_FONGMI_COMPARISON_R1.md)。要点：

- 已修：type4 语义误判；配置/HTTP/JS/播放/云盘主链路的结构性问题。
- 现状仍存在的缺口（未在本轮强行掩盖）：
  - 原生 `kernel-vod` 仍是自检/未授权模式，不作为生产路由；原生审计提出的 RuntimeAdapter SPI、统一 `EngineRequest` deadline/取消、`totalBudgetMs` 真实执行、代理 URL 中凭据参数移除等未在本轮全部实现。
  - Python runtime 与外部 QuickJS runtime APK 仍未接入；Node/Thunder 不支持；JS host 缺 FongMi 的缓存/流/socket/htmlQuery/dialog/openWeb/cookie 全量 API。
  - Spider dialog/openWeb/QR 通道未全面接通；依赖弹窗的旧 JAR/JS 爬虫仍可能拿空结果。
  - 云盘：Baidu/UC 本轮实现了分享列目录/直链，但“我的云盘”自有文件 UI 未扩展，多账号与统一账号存储未完成；Aliyun 分享提取码与网页 QR 的 refresh_token 链路仍是既有缺口；真实账号授权下的云盘直链验收受凭据条件限制。
  - FongMi 定制 Media3 类无法在 stock 1.9.2 API 上直接移植；其 GPLv3 代码只做行为对照，未复制。

## 6. Git 与 P9 保护

- 提交前 P9 基线校验：27 个受保护文件 `changed=0 missing=0`；P11 改动不包含 `lib/ui/**`、P9 文档/证据、Android P9 文件。
- 提交记录：
  - `a3cd716b1d5ccce3db12c64eb6d162b4b7b379ce` — `feat(p11): unify config, transport, playback and cloud providers`（41 文件，代码/测试）。
  - 报告与证据：`docs(p11): add reconstruction report and device evidence`（本文件、FongMi 报告与 `docs/evidence/p11/`；SHA 见 `git log -1` 与最终交付回复）。
  - 最终覆盖率判定补齐：`docs(p11): record final coverage verdict`（本报告 §1/§7；SHA 见 `git log -1`）。
- 推送后三方核对：2026-12-24 推送 `origin/main` 后核对 `git rev-parse HEAD`、`git rev-parse origin/main`、`git ls-remote origin refs/heads/main` 三值一致；最终交付 HEAD 为包含本报告最终判定补充提交的最新 `main`，具体 SHA 见最终交付回复与 `git log -1`（本段不嵌入会随提交变化的 SHA）。

## 7. 覆盖率与最终判定

**最终判定：PARTIAL。** 本次 P11 的审计、重构、自动化、Release/Fold6 验收与仓库交付动作已经完成；产品能力按真实覆盖率和真实限制分别判定，不把“流程完成”写成“全部能力 PASS”。

| 能力/交付域 | 判定 | 真实覆盖与证据 |
|---|---|---|
| P11 Dart 主链路：配置/Source、Request/HTTP、JS HTTP、PlaybackResolver、Diagnostics | **PASS**（自动化与 Release 主路径） | 全量测试 `+3011 ~9` 通过、41 文件 analyze 无问题；普通 Release 2528 在 Fold6 使用真实 MTV1 点播源起播 |
| 网盘聚合/Provider/授权（P4 与云盘/QR 专项） | **PARTIAL** | Quark/Aliyun/Baidu/UC 已进入统一 Registry；Baidu/UC 分享协议以注入 transport 的夹具测试验证；真实账号扫码/refresh、Aliyun 提取码与 refresh_token、多账号、“我的云盘”自有文件 UI 仍未完成，真实账号直链未做全量验收 |
| 全类型站源真实样本 | **PARTIAL** | 真实配置 49/49 完成 sweep；最终 play 11 PASS / 2 FAIL / 36 NOT_TESTED。2 个 FAIL 为花生（上游 403）与九五（上游 404）；36 个 NOT_TESTED 不计为通过，因此真实播放覆盖不是 49/49 |
| 原生 kernel-vod、代理与外部 runtime | **BLOCKED** | kernel-vod 仍仅 off/probe/selfTest，未作为生产路由；原生代理 URL `h` 凭据与 `totalBudgetMs` 未修；外部 QuickJS runtime APK、Python/Node runtime 资产缺失，FongMi QuickJS 兼容链路按上游资产阻塞 |
| FongMi 宿主/SDK/Spider 能力对标 | **PASS**（审计交付） | FongMi/TV `230763ca99d8f99d25f7674d6845210d01cbd397`、CatVodSpider `9d387321898c0e62e8185a73b65d866683328cd1` 的源码跟踪、能力矩阵、缺口表见本报告与 `MAZHA_P11_FONGMI_COMPARISON_R1.md`；仅作行为对照，未复制 GPL 代码 |
| 自动化/Release/Fold6/仓库与 P9 保护 | **PASS**（交付证据） | 全量测试、静态分析、Release 2528 构建与安装、Fold6 播放/内外屏切换；提交 `a3cd716b1d5ccce3db12c64eb6d162b4b7b379ce` 与 `0cb5a2a9485b07ca7b4b41008725fd5a1513260b` 已推送，三方 SHA 一致；P9 27 文件 `changed=0 missing=0` |

结论边界：本报告的 `PASS` 只指向对应证据覆盖的自动化或真机范围；`PARTIAL` 表示主链路已可用但真实账号/全类型样本/后续能力仍有缺口；`BLOCKED` 表示当前仓库与上游资产条件下缺少可交付路径。`FAIL` 的 2 个真实站点保留在 sweep 结果中，未伪装成 `NOT_TESTED` 或 `PASS`。
