# MAZHA P10-F 真实配置源与网盘集成 R3 交付报告

- 任务：`MAZHA-P10-F REAL-WORLD SOURCE & CLOUD DRIVE INTEGRATION R3`
- 日期：2026-12-24
- 仓库：`https://github.com/zuopie2024/MAZHA.git`，分支 `main`
- 任务基线：`21ae9d80c37725385842c70fe1f863ff11b32a75`（P10-E 文档提交）
- 代码交付基线：`89ab4fa1f71cc401cb21475977142f63c94ba848`
- 最终 Release APK：`versionCode=2525`，`versionName=0.1.0`，`41,947,639` B，SHA-256 `82A342B168697AE16637CC776AA42F36C78F4BD5567F18DC8153001731D1C391`
- 配套矩阵：[MAZHA_P10_F_COMPATIBILITY_MATRIX.md](MAZHA_P10_F_COMPATIBILITY_MATRIX.md)
- 综合判定：**PARTIAL**（代码、自动化、Fixture 与 Release 构建/设备 UI 验证通过；真实上游配置、真实网盘授权/播放与 Python 运行时缺少可用外部条件，按 BLOCKED 保留证据，不计作通过）

## 0. 交付摘要

本轮在既有 P10-D/P10-E 底座上完成：

1. **配置源管理器**：主源/备用源/镜像顺序、逐跳连接诊断、ETag/Last-Modified/304、SHA-256 pin、JAR 依赖 MD5/SHA-256、失败保留旧有效配置、版本回滚、状态持久化、网络恢复自动重验、并发刷新串行化。
2. **Spider 运行时**：JAR 缓存状态、强制刷新、缓存清理、错误分类与原生桥接；JVM 自测 18 项通过；JS 持久化缓存与离线回退接入现有 FongMi QuickJS 路径。
3. **统一网盘 Provider**：`CloudDriveProvider` 抽象与 Quark/Aliyun 实现、Keystore 会话加固、分享解析、分页目录、转存后才取下载地址、下载地址刷新、Header、账号隔离缓存与登出清理。
4. **网盘 UI 与播放闭环**：「我的 → 网盘 → 分享解析与播放」进入 `CloudDriveView`，通过 `clouddrive://` 句柄接入统一播放决策与 Media3；真实授权/分享播放因无账号资源保持 BLOCKED，不能用 Fixture 测试替代真实服务结论。
5. **统一持久化缓存**：覆盖 ext、直播播放列表、EPG、JS 脚本、网盘目录和短时下载地址，具备 TTL、SHA-256、原子写、容量淘汰、退避、账号 scope 隔离与 stale 回退。
6. **显式可信 fake-IP 代理**：默认关闭、可持久化、精确域名 + 窄 fake-IP CIDR、仅私网/回环代理端点、peer 与逐跳校验；真实未配置时代理仍按原 SSRF 规则 fail-closed。
7. **自动化、Release 与 Fold6 验证**：Flutter 全量 `2921 passed / 9 skipped`；JVM 自测 `18 passed`；静态分析 0 error；Release 2525 构建、安装、启动、JS 夹具播放、网盘/代理 UI、折叠屏内外屏切换与网络恢复验证完成。
8. **文档与证据**：本报告 + 兼容矩阵 + 设备截图日志（见 §9）。

## 1. F0 基线、工具链与 P9 保护

- 初始 Git 基线：`HEAD=origin/main=ls-remote=21ae9d80c37725385842c70fe1f863ff11b32a75`，ahead/behind `0 0`，仅既有 P9/无关 WIP，无 P10-E 未提交改动。
- 工具链：Flutter `3.47.8` / Dart `3.13.7` / OpenJDK `21.0.12.1` / Gradle wrapper `9.6.0`；Android `compileSdk=37`、`minSdk=24`、`targetSdk=37`。
- 测试设备：Samsung Galaxy Z Fold6（`RFCX61NMQQM`，Android 15，系统 `ro.product.model=SM-W9025`）；内屏 `1856×2160`，外屏 `968×2376`。
- P9 保护清单 `C:\pt\p4\p9_manifest_before.txt`（27 文件）在开工、各阶段提交前及最终提交前均核对；最近一次 `verify_p9.ps1` 输出 `files=27 same=23 diff=4`，差异仅：
  - `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`
  - `lib/ui/navigation_dock.dart`
  - `lib/ui/player/stage_v2/ref_player_stage.dart`
  - `lib/ui/player/widgets/player_stage.dart`
- P9 未提交 WIP 与未跟踪审计/roadmap 文件均未暂存、未覆盖、未混入 P10-F 提交。

## 2. F1 真实配置源与配置管理

### 2.1 真实上游实测（BLOCKED）

目标：`http://www.饭太硬.com/tv`

- DNS（开发机 Clash fake-IP 环境）：`www.xn--sss604efuw.com A 198.18.1.33`；未取得公网 IPv4/IPv6 结果。
- HTTP 请求：`curl.exe -L -sS --max-time 25 "http://www.饭太硬.com/tv"` 返回 `curl: (52) Empty reply from server`，`EXIT=52`，无响应头/正文。
- HTTPS 请求：`curl.exe -L -sS --max-time 25 "https://www.饭太硬.com/tv"` 返回 `curl: (35) schannel: failed to receive handshake, SSL/TLS connection failed`，`EXIT=35`，无响应头/正文。
- 结论：真实配置内容未取得，`F1.1` 判 **BLOCKED**。未绕过 DNS/TLS/网络策略，未把错误响应伪造为配置；保留原始失败证据。
- 代码路径对上游不可达的保护：`ConfigSourceManager` 按源顺序 failover、失败时保留旧有效缓存并输出 stale 状态；`ConfigSourceAutoRefresher` 离线时不刷新、网络恢复后重验。均为 Fixture/单元证据，不代表真实上游已验证通过。

### 2.2 配置管理实现

- `M3CatVod/lib/tvbox/config_source_manager.dart`：`ConfigSourceEntry`（id/name/url/role/enabled/priority/expectedSha256/timeoutMs）、`ConfigSourceStatus`、`ConfigConnectionDiagnostic`、`ConfigRefreshOutcome`、`ConfigSourceStore`、`ConfigSourceManager`、`ConfigSourceAutoRefresher`。
- 角色排序：`primary → backup → mirror`，同角色按 `priority`、再按 URL 排序；`refresh` 顺序尝试，fresh 成功立即提交状态，失败/stale 继续下一源，全部失败且存在旧缓存时返回 stale，否则抛 `allSourcesFailed`。
- 诊断：DNS 解析（5s 超时）、逐跳 HTTP（最多 5 跳）、逐跳 `TvBoxNetworkGuard.check`、重定向追踪、状态码、Content-Type/Encoding、响应大小、JSON 有效性、配置版本、TLS 证书 Subject/Issuer/有效期、代理状态；URL userinfo/query 脱敏（`redactUrl`）。
- `TvBoxConfigRepository.load(..., expectedSha256, verifyDependencies)`：
  - 同 URL 并发刷新用 `_urlLocks` + Completer gate 串行，旧下载不覆盖新下载；
  - 对 2xx 正文校验 64 位 hex SHA-256；
  - 提交前可选校验全局 `spider` 与站点 `jar` 依赖的 `;md5;...;sha256;...` 摘要，必要时下载并校验，失败不替换旧有效配置；
  - 依赖校验结果短时缓存（10 分钟）；
  - 原始配置、ETag/Last-Modified、304 迁移、历史版本回滚沿用既有 `FileConfigCacheStore`（保留 5 版、原子 temp rename）。
- 启动接入：`main.dart` 启动加载 `TrustedProxyPolicyStore`，并在 `runApp` 后挂 `ConfigSourceAutoRefresher`；`CatVodRepository.configSourceManager()` 与 `configSourceManagerProvider` 统一提供管理器。
- 订阅页 `_ConfigSourceCard`：连接测试、刷新配置、回滚版本、最近成功/失败/沿用缓存状态；设备截图见 §9。

### 2.3 F1 验证

- `flutter test --no-pub test/p10_f_config_source_manager_test.dart` → **9 tests passed**：并发串行 last-writer-wins、SHA pin + stale、JAR MD5/SHA-256 提交前校验、源持久化/校验、重定向诊断与脱敏、默认 fake-IP fail-closed、primary→backup failover、stale+rollback、offline→online 自动刷新。
- 设备 2525 订阅页截图为「最近成功 · 已验证」，属于本地已保存的 Fixture/CDN 源状态，不是 `www.饭太硬.com/tv` 成功证据。

## 3. F2 Spider 运行时与 Python 评估

### 3.1 JAR 管理

- `SpiderJarManager.ensure(..., forceRefresh)`：保留原下载/校验/缓存逻辑；`forceRefresh=true` 跳过缓存命中与条件请求头，强制重新下载并校验后再原子替换；失败保留既有文件；新增 `evictAll()` 清理 `root/spider-jars` 内缓存项（保留 root 目录本身）。
- `CatVodEngine`：
  - 记录 `spiderRaw` 与 `jarErrors`；全局 spider 为空时清理 `dexLoader/spiderRef/spiderRaw`，避免旧全局 JAR 被复用；
  - 失败分类：`invalid_spec / checksum / not_jar / cache_io / cancelled / missing_dependency / dex_load / io`；
  - `spiderJarStatus()` 返回 jars 明细（url/md5/sha256/bytes/fromCache/error/path）与错误表；
  - `refreshSpiderJars()` 强制刷新已配置 JAR 并返回状态，`applied=false`（不替换运行中 ClassLoader，需下次应用/重建站点加载新包）；
  - `clearSpiderJarCache()`。
- 桥接：`CatVodBridge` 新增 `spiderJarStatus / spiderJarRefresh / spiderJarClear`；`CatVodApi` 新增对应 Dart API；订阅页 `_JarCacheCard` 展示缓存数量与刷新/清理操作。
- 验证：plain-JVM `SpiderJarManagerSelfTest` **18 passed / 0 failed**（`SpiderJarSpec` 与 `SpiderJarManager` 编译运行，日志见 §9）。说明：该模块不是 Gradle 子项目（`:catvod` 不存在），因此自测走 `javac + java`；初次 `evictAll` 断言误把 root 目录算作残留缓存项，已改为断言 root 下无文件，行为与实现一致。
- 设备 2525 订阅页显示「Spider JAR: 缓存 2 个」，见截图。

### 3.2 QuickJS / 站点运行时审计

- `HybridJsSpider` 每个站点实例独立 `SiteHost` Cookie map；`init` 先 FongMi `Loader` 再 fallback legacy `JsSpider`；`destroy` 关闭两套运行时。
- `SpiderTaskScheduler` 以 run key 保证同站点/同任务串行，`withTimeout` 约束调用时间；不同站点为独立实例与 QuickJS 上下文。未发现跨站点 Cookie/响应复用。
- `js_script_cache.dart` 接入 `TvBoxPersistentCache` 与 `TvBoxHttpClient`：脚本 HTTP 拉取走统一网络守卫；支持 ETag/304、持久化、过期 stale 回退。
- 设备 2525（Fixture，固定 commit 配置源）：
  - 切到 `P10E FongMi JS`，logcat `HOME[p10e_js] rawLen=416 keys=[class, list] classLen=1`；
  - 分类页显示 1 个条目、备注 `P10E ext:p10e-ext`（外部 ext 通过 jsDelivr 镜像解析并传入原生 JS）；
  - 详情页显示 `FongMi QuickJS fixture: p10e-ext`；
  - 播放日志 `PLAYER state[t8s] pos=140774 dur=1800000 init=true playing=true buffering=false host=127.0.0.1 qlen=134`，截图见 §9。证明 FongMi JS + ext + Media3 播放链路在最终 Release 正常；这是 Fixture 证据，不是真实外部站源证据。

### 3.3 Python 运行时评估（BLOCKED）

- APK 与仓库不含 Python 运行时；`python_runtime_missing`。
- 评估：接入 CPython 需新增原生 Python 运行时、JNI/FFI 桥与每 ABI 打包（或引入 Chaquopy 等插件，需适配 AGP 9.4.1、minSdk 24、R8、多 ABI 与包体增长）；工作量和风险独立于当前 Dart/Android 架构，本轮不集成。
- 判定：`BLOCKED: python_runtime_missing`；接入建议 `NOT_RECOMMENDED`（当前轮次）。Python 站源在 UI/运行时中保持明确缺失状态，不伪装已执行。

## 4. F3/F4 网盘 Provider、UI 与播放闭环

### 4.1 统一模型与安全会话

- 新增 `M3CatVod/lib/catvod/cloud_drive_provider.dart`：
  - 模型：`CloudDriveAccount / CloudDriveSession / CloudDriveShare / CloudDriveFile / CloudDriveDownload / CloudDrivePlaybackSource`；`toString` 不输出令牌；`CloudDriveDownload.needsRefresh()`（提前 2 分钟）。
  - 抽象 `CloudDriveProvider`：`authenticate / currentSession / refreshToken / validateSession / logout / revokeSession / resolveShare / listFiles / selectFile / resolveDownload / refreshDownloadUrl / getPlaybackHeaders`。
  - `CloudDriveProviderRegistry` 默认注册 `quark`、`aliyun`。
- 夸克：
  - `QuarkCredential` 改用 `KeystoreSecureStore`（键 `cloud.quark.session.v1`），读取失败 fail-closed，不再回退明文；首次可读取旧 SharedPreferences `quark_cookie`，校验含 `__pus` 后迁移并删除旧键；`QuarkPan.adoptCookie` 支持复用会话；`listShare` 支持分页参数（clamp 1..100）。
  - 分享解析、分页目录、视频筛选、转存到 `'0'` 后才取下载地址（`persistToDrive=true` 必需，否则 `persist_required`）；下载地址 20 分钟过期，`refreshDownloadUrl` 用转存后的 fileId 重新获取；播放 Header 含 UA/Referer；logout/revoke 清安全存储与缓存并 best-effort 调用夸克退出。
- 阿里云盘：
  - 复用 `AliyunAuth`（refresh_token 轮换回存）与 `AliyunTokenStore`（Keystore）及 `AliyunPan`；匿名分享元数据、会话列目录、`copyShareFile` 转存、`downloadUrlOfOwnFile` 取自有盘直链（15 分钟或服务端过期时间）；有提取码或服务端标记加密时显式 `passcode_required/passcode_unsupported`；`revokeSession` 清 Keystore 与内存（官方无撤销接口，报告如实说明）。
- 缓存隔离：`CachedCloudDriveProvider`（见 §5）以 `providerId + accountId` 为缓存 scope，避免账号间串数据。

### 4.2 UI 与播放路径

- `M3CatVod/lib/ui/pan/pan_accounts_view.dart` 新增「分享解析与播放」按钮，进入 `CloudDriveView`。
- `M3CatVod/lib/ui/pan/cloud_drive_view.dart`：夸克/阿里云切换、未授权状态卡与「授权登录」跳转、分享链接/提取码输入、解析分享、目录分页、仅视频筛选、排序、转存确认、播放。
- 播放句柄：`M3CatVod/lib/catvod/cloud_drive_playback.dart` 注册 `clouddrive://` 句柄；`CatVodRepository` 在既有网盘检测前处理该句柄，`_playCloudDrive` 解析并取下载地址及 Header 后进入 `_finalizePlayback(MediaRefreshSource.panAuthorization)`，沿用 P10-D HeaderPolicy/ProxyDecisionEngine/Media3，不绕过安全决策与刷新机制。
- 设备 2525：网盘账号页、夸克/阿里云分享解析页均成功打开并呈现未授权状态与输入框（截图见 §9）；真实网盘授权、真实分享密码、真实列表/转存/下载地址刷新/真实云盘播放因没有合法账号与资源，**全部 BLOCKED**，不把 Fixture 测试当作真实服务通过。

### 4.3 测试

- `test/p10_f_cloud_drive_test.dart` 5 tests、`p10_f_cloud_drive_cache_test.dart` 2 tests、`p10_f_persistent_cache_test.dart` 中的网盘/缓存相关断言通过；覆盖 Provider 解析/下载/刷新/错误分类、播放句柄、缓存 scope 清理等 Fixture 行为。
- 本次设备无任何授权令牌或 Cookie 写入证据；截图与日志未包含账号、Token、Cookie、分享密码、签名 URL。

## 5. F5 统一持久化缓存

### 5.1 实现

- 新增 `M3CatVod/lib/tvbox/tvbox_persistent_cache.dart`（`TvBoxPersistentCache`）：
  - 命名空间：`config` 之外覆盖 `ext / lives / epg / js / cloud`（配置/JAR 继续沿用既有缓存）；
  - 条目含写入时间、TTL、SHA-256、scope、payload/元数据；
  - 原子写（temp + rename）、容量上限与淘汰、过期拒绝、损坏文件隔离、`getOrFetch` 并发去重、304 条件请求回调、失败 stale 回退、指数退避（30s 起，最大约 6 分钟）、写入顺序防旧盖新、读取/写入/命中/失败诊断计数、内存 fallback；
  - `clearScope` 支持账号级清理。
- 接入点：
  - `SpiderExtResolver`：5 分钟内存缓存 + `TvBoxPersistentCache` 磁盘 ext 缓存（24h TTL）、stale 回退、`clearPersistentCache`；
  - `LiveSourceManager`：播放列表持久缓存与 EPG 持久缓存（`TvBoxCacheNamespaces.lives/epg`），30s playlist 超时、20s EPG 超时，网络失败时返回 stale，EPG 失败不阻塞频道（`force` 刷新固定路径）；
  - `JsScriptCache`：脚本正文/ETag 持久化与离线回退，HTTP 抓取改用 `TvBoxHttpClient` 走统一 guard；
  - `CachedCloudDriveProvider`：目录/下载地址缓存，账号 scope 隔离，clearScope 清理；下载地址短 TTL，播放前刷新逻辑保留。
  - `CatVodRepository` 向上述组件注入同一 `TvBoxPersistentCache` 实例。

### 5.2 测试与设备

- `test/p10_f_persistent_cache_test.dart` **8 tests passed**：写入/SHA/校验、过期与 scope 隔离、并发去重与 304、失败 stale/退避/恢复、写序保护与淘汰、ext resolver 持久/离线、直播列表+EPG 持久/离线（后续 JS 用例已补齐并通过）。
- `test/p10_f_cloud_drive_cache_test.dart` **2 tests passed**。
- 设备 2525 网络中断实验：
  - 关闭 Wi-Fi 与移动数据后强制停止并冷启动应用：首页保留已保存配置标题 `P10E HTTP XML`，内容区加载，截图 `p10f_2525_offline_launch.png`；
  - 恢复 Wi-Fi/移动数据后等待网络恢复：首页渲染出 `P10E JAR Spider` 分类内容，截图 `p10f_2525_recovered.png`；
  - 该实验证明配置缓存与网络恢复后的可用性，未在设备上完整验证 30 秒直播超时、所有缓存命名空间的离线自动刷新；这部分仅记为单元/集成验证，综合 F5 判 **PARTIAL**。

## 6. F6 显式可信 fake-IP 代理

- `lib/tvbox/trusted_proxy_policy.dart`：
  - `TrustedProxyRule{host, cidrs}` 要求精确域名、至少一个 CIDR，且 CIDR 必须在 `198.18.0.0/15` 内且前缀长度 ≥24（拒绝整段 `/15`、过宽 `/23` 等）；拒绝重复 host；最多 32 条规则；
  - `TrustedProxyPolicy` 默认 `enabled=false`、`proxyHost=127.0.0.1`、`proxyPort=7890`；请求代理端点必须是 IP 字面量且在回环/私网内，端口 1..65535；启用时必须至少一条规则；合法 JSON 往返；`TrustedProxyPolicyStore` 使用 SharedPreferences（键 `tvbox_trusted_proxy_policy_v1`）持久化，非法/损坏内容回退 disabled；`TrustedProxyRuntime.active` 支持运行时切换。
- `TvBoxNetworkGuard`：新增 `trustedProxy` / `trustedProxyProvider` / DNS `lookup` 注入；默认严格行为不变；仅当策略合法、目标 host 有对应规则、解析地址命中该规则 CIDR 时放行指定 host 的 fake-IP；其余地址继续按 SSRF 规则拒绝；`proxyPolicyFor(Uri)` 只在 host 有规则时返回代理策略。
- `TvBoxHttpClient`：未配置可信规则时保持原逐跳 `guard.check`；命中规则时设置 `findProxy` 并在 `connectionFactory` 中校验代理端点与代理 peer 地址（`matchesProxyEndpoint` / `matchesPeer`）；逐跳重定向仍重新执行 guard，跨 host 继续移除 Cookie/Authorization/Proxy-Authorization。
- UI：`lib/ui/settings/trusted_proxy_view.dart` 挂在「我的」；默认关闭开关、代理 IP/端口、域名/CIDR 规则列表、添加规则弹窗、保存并应用、关闭并清除配置；不启用时保存保留规则但 disabled。
- 验证：
  - `test/p10_f_fake_ip_proxy_test.dart` **13 tests passed**：默认 disabled/validate、拒绝 `/15` 与 `/23`、host 匹配大小写、端点/peer 校验、持久化/加载/清除/无效回退、默认 guard 拒绝 fake-IP、显式规则只放行对应 host、动态关闭、本地 HttpServer 代理访问 `example.test`（fake-IP 198.18.0.6）、未授权 host/重定向回环拒绝、超出规则 fake-IP 代理前拒绝；
  - `test/p10_f_trusted_proxy_view_test.dart` **3 tests passed**；模拟器/设备设备弹窗无 disposed 控制器异常；
  - 设备 2525 设置页与添加规则弹窗见 §9，默认关闭、规则为空；本轮未在设备上配置真实 Clash 代理做 fake-IP 真实链路验证，故该子项只能标 Fixture 通过、真实设备代理链路 NOT TESTED。

## 7. F7 自动化、静态分析、构建与设备验证

### 7.1 自动化与静态分析

- Flutter 全量：`flutter test --no-pub` → **`+2921 ~9: All tests passed!`**（exit 0，日志 `_p10d_work/p10f_full_test_2.log`；运行前 PATH 前置了 `flutter_js-0.8.7/windows/shared`）。
- P10-F 定向补充：`p10_f_fake_ip_proxy_test.dart` 13、`p10_f_config_source_manager_test.dart` 9、`p10_f_cloud_drive_test.dart` 5、`p10_f_trusted_proxy_view_test.dart` 3、`p10_f_persistent_cache_test.dart` 8、`p10_f_cloud_drive_cache_test.dart` 2，以及既有 subscription/l10n/guard 测试通过（日志见 §9）。
- JVM 自测：`SpiderJarManagerSelfTest` **18 passed / 0 failed**。
- 静态分析：`flutter analyze --no-pub lib test` → **0 error / 537 warnings+infos**（既有基线警告，日志 `_p10d_work/p10f_analyze_final.log`）；所有 P10-F 相关文件定向 analyze `No issues found!`。
- 全量测试首次运行出现 39 失败，已逐项修复并复跑：
  - `l10n_coverage_test`：新页单引号中文字面量违规 → `mine_view.dart` 接入 l10n key，新增 `mine_r43_strings.dart` 七语言文案；
  - guard/legacy 扫描：`cloud_drive_view.dart`、`trusted_proxy_view.dart` 使用 `SnackBar/ScaffoldMessenger/CircularProgressIndicator/TextButton/FilledButton` → 替换为 `ExpressiveFeedback`、`ExpressivePageLoading`、`ExpressiveButton`；
  - 两个 mine 测试因 `_ConfigSourceCardState._activeUrl()` 触发 `activeSourceProvider` 45s 定时器残留 → 改为直接读 `subscriptionListProvider.activeUrl`；
  - JS 相关 30+ 测试因 PATH 缺少 `flutter_js` Windows DLL 导致，补齐 PATH 后通过（非代码回归）；
  - `FilledButton` 替换等最终由 `89ab4fa` 提交。

### 7.2 Release 构建与 APK

- 命令（工作目录 `M3CatVod`）：

```powershell
$env:JAVA_HOME='D:\dev\jdk21'
$env:PATH='D:\dev\jdk21\bin;D:\dev\flutter\bin;'+$env:PATH
flutter.bat build apk --release --no-pub --build-number=2525 --build-name=0.1.0
```

- 输出：`Running Gradle task 'assembleRelease'... 538.1s`，`√ Built build\app\outputs\flutter-apk\app-release.apk (40.0MB)`。
- 说明：后台 job 被 PowerShell 记为 exit 1，原因是 `2>&1 | Tee-Object` 将 Flutter/Gradle 的 KGP 警告 stderr 记为 NativeCommandError；构建日志明确成功，产物经 `aapt`/`apksigner` 校验并安装成功，不能把 wrapper 退出码当构建失败，也不能把警告隐藏。
- 产物：`build/app/outputs/flutter-apk/app-release.apk`
  - 字节数：`41,947,639`
  - SHA-256：`82A342B168697AE16637CC776AA42F36C78F4BD5567F18DC8153001731D1C391`
  - `aapt dump badging`：`package com.m3catvod versionCode=2525 versionName=0.1.0`，`minSdk=24`，`targetSdk=37`
  - `apksigner verify`：V2 签名存在，证书 DN `C=US, O=Android, CN=Android Debug`（项目既有 debug 签名配置，非生产发布签名）
- 安装：`adb -s RFCX61NMQQM install -r ...app-release.apk` → `Success`，`dumpsys package` 确认 `versionCode=2525`。

### 7.3 Fold6 设备验收（Release 2525）

截图均在 `_p10d_work/`：

1. 冷启动内屏首页：`p10f_2525_home.png`（1856×2160，`P10E HTTP XML`，Fixture 源，5 类站点可用）。
2. 我的页：`p10f_2525_mine.png`（库/偏好条目完整，出现「可信代理（Fake-IP）」行）。
3. 订阅源页：`p10f_2525_subscription.png`（配置源校验卡「最近成功 · 已验证」、连接测试/刷新配置/回滚版本、Spider JAR 缓存 2 个）。
4. 网盘账号页：`p10f_2525_pan_accounts.png`（夸克/阿里云/百度/UC/优汐状态；新增「分享解析与播放」按钮）。
5. `CloudDriveView`：`p10f_2525_cloud_view.png`（夸克未授权提示 + 链接/提取码输入 + 解析按钮）；`p10f_2525_cloud_aliyun.png`（切换阿里云，未授权提示与提取码限制说明）。
6. 可信代理页：`p10f_2525_proxy.png`（默认关闭、127.0.0.1:7890、规则为空）；`p10f_2525_proxy_dialog.png`（添加域名规则弹窗，无崩溃/无 disposed 异常）。
7. FongMi JS Fixture 验收：
   - `p10f_2525_js_home.png`（P10E FongMi JS 首页 `P10E JS 分类`）
   - `p10f_2525_js_cat.png`（分类条目 `P10E ext:p10e-ext`）
   - `p10f_2525_js_detail.png`（详情 `FongMi QuickJS fixture: p10e-ext`）
   - `p10f_2525_js_play.png`（Media3 测试画面，日志位置/播放状态）
8. 折叠屏切换（系统 `cmd device_state state 0/3`，非物理合盖；内屏 1856×2160 / 外屏 968×2376）：
   - 首页外屏 `p10f_2525_outer.png`；回到内屏 `p10f_2525_inner_back.png`，状态保持。
   - JS 播放中切外屏 `p10f_2525_play_outer.png`，再回内屏 `p10f_2525_play_inner2.png`；播放画面时间码从约 `00:02:21` 延续至 `00:02:49`/`00:03:22`，无退出/重载。
9. 网络中断恢复：
   - `svc data disable` + `svc wifi disable` 后冷启动：`p10f_2525_offline_launch.png`（保留配置标题、内容加载）；
   - 恢复 `svc data enable` + `svc wifi enable` 后：`p10f_2525_recovered.png`（首页出现 `P10E JAR Spider` 分类内容）；设备当前网络已恢复启用。

说明：折叠屏验收使用系统 DeviceStateManager 状态切换至真实外屏/内屏面板，不是人工物理合盖；不得写成物理折叠寿命/铰链测试。真实上游配置、真实网盘资源与真实设备代理链路未验证，见 §10 限制。

## 8. 兼容矩阵摘要

完整逐项见 [MAZHA_P10_F_COMPATIBILITY_MATRIX.md](MAZHA_P10_F_COMPATIBILITY_MATRIX.md)。

| 模块 | 判定 | 关键证据 |
|---|---|---|
| F1 真实上游配置 | BLOCKED | HTTP 52 / HTTPS 35，无头/正文；DNS fake-IP 198.18.1.33 |
| F1 配置源管理/Failover/校验/回滚 | PASS | 9 tests + 设备订阅页卡片 |
| F2 JAR 管理 | PASS | JVM 18 passed + 设备缓存 2 个 |
| F2 QuickJS 运行时 | PASS（Fixture） | 全量回归 + 设备 JS 首页/详情/播放/内外屏 |
| F2 Python 运行时 | BLOCKED | `python_runtime_missing`，评估 NOT_RECOMMENDED |
| F3 网盘 Provider | PASS（代码/夹具）/ BLOCKED（真实账号） | 安全会话、分享/分页/转存/刷新/Header；设备未授权 UI 可见 |
| F4 网盘 UI/播放闭环 | PARTIAL（Fixture）/ BLOCKED（真实云盘） | UI 截图、5 tests；真实账号资源缺失 |
| F5 持久化缓存 | PARTIAL | 10 tests；设备离线标题+联网恢复 |
| F6 可信 fake-IP 代理 | PASS（规则/单测/Fixtures） | 13+3 tests；设备开关/弹窗；真实代理链路 NOT TESTED |
| F7 自动化/构建/设备 | PASS | 2921 tests、0 error、APK 2525 校验安装、设备证据 |
| F8 P9 保护 | PASS | 27 文件 same=23 diff=4 |
| F9 文档/证据 | PASS | 本报告 + 矩阵 + `_p10d_work` 截图日志 |
| F10 提交/推送 | 待最终 docs commit 核对 | 代码提交到 `89ab4fa`；报告文档提交后在最终核对中记录三方一致结果 |

## 9. 证据日志与复现命令

主要日志（`_p10d_work/`）：

- `p10f_full_test_2.log`：Flutter 全量 `2921 passed / 9 skipped`
- `p10f_analyze_final.log`：全量 analyze（0 error / 537 warnings+infos）
- `p10f_release_build_2525.log`：Release 2525 构建日志（含 KGP 警告与构建成功行）
- `p10f_2525_*.png`：最终 Release 2525 Fold6 截图（首页、我的、订阅源、网盘、分享解析、代理、代理弹窗、JS 首页/分类/详情/播放、外屏、内屏、播放外/内屏、离线/恢复）
- JVM 自测输出：`SpiderJarManagerSelfTest: 18 passed, 0 failed`（见执行记录；临时 class 目录 `_p10d_work/jvmtest_p10f`）

复现：

```powershell
# 工作目录: M3CatVod
flutter.bat test --no-pub test\p10_f_fake_ip_proxy_test.dart test\p10_f_config_source_manager_test.dart test\p10_f_cloud_drive_test.dart test\p10_f_trusted_proxy_view_test.dart test\p10_f_persistent_cache_test.dart test\p10_f_cloud_drive_cache_test.dart
flutter.bat analyze --no-pub lib test
flutter.bat build apk --release --no-pub --build-number=2525 --build-name=0.1.0
adb -s RFCX61NMQQM install -r build\app\outputs\flutter-apk\app-release.apk
```

真实上游诊断命令（已执行，失败）：

```powershell
curl.exe -L -sS --max-time 25 "http://www.饭太硬.com/tv"
curl.exe -L -sS --max-time 25 "https://www.饭太硬.com/tv"
```

## 10. 已知限制与未通过项（不得宣称）

1. **真实配置源 BLOCKED**：`www.饭太硬.com/tv` 在开发环境只有 fake-IP 198.18.1.33，HTTP 返回空响应（curl 52），HTTPS 握手失败（curl 35）；未取得真实响应，不满足 F1.1 通过条件。
2. **真实网盘 BLOCKED**：没有合法夸克/阿里云授权账号、真实分享链接或提取码，真实登录→分享→目录→转存→下载地址→Header→播放→刷新→登出全链路未在设备执行；仅完成 Provider 代码、安全存储、UI 与 Fixture 自动化。
3. **Python 运行时 BLOCKED**：APK 无 Python 运行时，`BLOCKED: python_runtime_missing`；未引入 CPython/Chaquopy，评估结论为 `NOT_RECOMMENDED` 于本轮。
4. **真实设备 fake-IP 代理链路 NOT TESTED**：设备设置页仅验证默认关闭与弹窗，未实际配置 Clash/198.18 解析链路；F6 的通过范围限于策略校验、unit/widget 与本地 HttpServer Fixture 代理。未放宽任何全局 SSRF 规则。
5. **F5 设备级完整离线恢复 PARTIAL**：只验证离线冷启动保留配置标题与联网恢复渲染，未在设备上逐一验证直播 30s 超时、EPG 离线、JS/stale 全命名空间自动刷新；相关行为由 10 项定向测试覆盖。
6. **Release 签名**：沿用项目既有 debug keystore（`CN=Android Debug`），不是上架签名；APK 产物与 SHA-256 仅供本轮验证。
7. **PowerShell 构建包装退出码**：job 因 stderr 警告被判 exit 1，但 Flutter 构建日志明确 `Built`、APK 已通过 aapt/apksigner 校验并安装，报告按构建成功与警告并存如实记录。
8. **P9 工作区**：仍有既有未提交 WIP（4 个 diff 文件与若干未跟踪文件），本任务未触碰、未清理、未混入提交；最终推送前后继续维持 `files=27 same=23 diff=4`。

## 11. F10 提交与推送记录

任务基线 `21ae9d8` 之后的代码提交（均已推送至 `origin/main`，截至本报告完成前）：

| 提交 | 说明 |
|---|---|
| `098a7bc` | `feat(p10-f): add explicit trusted fake-IP proxy for config HTTP` |
| `b7ef516` | `feat(p10-f): add resilient TVBox config source manager` |
| `802294f` | `feat(p10-f): expose spider jar cache status and refresh controls` |
| `d2711ac` | `feat(p10-f): add unified cloud drive providers and secure quark session` |
| `34c4b4d` | `feat(p10-f): add cloud drive browser and guarded playback handle` |
| `d3ece9c` | `feat(p10-f): persist ext live and JS cache with offline fallback` |
| `0c91de1` | `test(p10-f): cover cloud drive browser and playback flow` |
| `fb2e383` | `fix(p10-f): keep network guard constructor lint clean` |
| `34ab519` | `feat(p10-f): add auditable trusted fake-IP proxy settings UI` |
| `89ab4fa` | `fix(p10-f): align cloud and proxy UI guards with l10n` |

本轮最终文档（本报告与矩阵）作为独立 docs 提交追加在 `89ab4fa` 之后；文档提交推送后在最终核对步骤记录 `git rev-parse HEAD = git rev-parse origin/main = git ls-remote origin refs/heads/main`。P9 清单核对与最终工作区状态以最终交付核对为准。
