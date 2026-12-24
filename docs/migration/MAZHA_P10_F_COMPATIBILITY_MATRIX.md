# MAZHA P10-F 真实配置源与网盘集成兼容矩阵（R3）

- 任务：`MAZHA-P10-F REAL-WORLD SOURCE & CLOUD DRIVE INTEGRATION R3`
- 日期：2026-12-24
- 基线：`b7ef516`（P10-F F1/F6 已推送基线）之上的 P10-F 独立提交，代码基线 `89ab4fa1f71cc401cb21475977142f63c94ba848`；最终 APK `versionCode=2525`
- 状态口径：`PASS` 有可复现证据；`PARTIAL` 部分环境或部分字段已验证；`BLOCKED` 缺少外部运行时或真实资源，保留真实错误证据；`NOT TESTED` 未执行。
- 所有 Fixture 服务、JVM 自测、Flutter 自动化、Release 构建与 Fold6 真机证据分开记录，不将 Fixture 通过写成真实服务通过。

| # | 能力 | 判定 | 单元 / 集成 / Fixture | Fold6 Release 真机 | 真实外部服务 | 证据与说明 |
|---|---|---|---|---|---|---|
| F1.1 | 真实 TVBox/FongMi 配置源 `http://www.饭太硬.com/tv` 获取与解析 | BLOCKED | 不可用（无真实响应） | 见 §10 | BLOCKED | 开发机 DNS 返回 fake-IP `198.18.1.33`；`curl.exe -L -sS --max-time 25` 对 HTTP 返回 `curl: (52) Empty reply from server`，HTTPS 返回 `curl: (35) schannel: failed to receive handshake, SSL/TLS connection failed`；无响应头/正文可解析。未绕过 DNS/TLS/网络策略，保留原始错误。 |
| F1.2 | 主/备源顺序、失败切换、旧有效配置保留、版本历史与回滚 | PASS | 通过 | 配置源卡片可见「最近成功 · 已验证」（`p10f_2525_subscription.png`） | 不涉及（Fixture） | `ConfigSourceManager` + `ConfigSourceEntry`；`p10_f_config_source_manager_test.dart` 9 tests 覆盖 primary→backup failover、stale+rollback v1、status 持久化。 |
| F1.3 | ETag/Last-Modified/304、SHA-256 pin、JAR 依赖 md5/sha256 提交前校验 | PASS | 通过 | 不涉及 | 不涉及（Fixture） | `TvBoxConfigRepository.load(..., expectedSha256, verifyDependencies)` 与 `p10_f_config_source_manager_test.dart`；依赖不通过时不替换有效缓存。 |
| F1.4 | 连接诊断（DNS/IPv4/IPv6/逐跳/重定向/TLS 证书/状态码/内容类型/脱敏）与网络恢复自动重验 | PASS | 通过 | 配置源卡片可见；离线冷启动保留配置标题，恢复网络后首页内容渲染（`p10f_2525_offline_launch.png` / `p10f_2525_recovered.png`） | BLOCKED（上游不可达） | `testSource` 诊断模型与 `ConfigSourceAutoRefresher`；`p10_f_config_source_manager_test.dart` 覆盖重定向、query 脱敏、offline→online 刷新；真实上游失败按 BLOCKED 记录。 |
| F2.1 | Spider JAR 全局/站点独立：下载、MD5+SHA-256、缓存、强制刷新、异常分类、清缓存、失败保留旧 Dex | PASS | 通过（plain-JVM `SpiderJarManagerSelfTest` 18 passed / 0 failed） | 2525 订阅页显示「Spider JAR: 缓存 2 个」；既有 2520/2521 JAR 真机回归 | 不涉及 | `SpiderJarManager.ensure(..., forceRefresh)`、`CatVodEngine.spiderJarStatus/refreshSpiderJars/clearSpiderJarCache`、`CatVodBridge`、`CatVodApi`；订阅页 `_JarCacheCard` 展示/刷新/清理。 |
| F2.2 | FongMi QuickJS：初始化、home/category/detail/search/player、全局模块、Cookie/Header、超时、并发隔离、异常上下文、ext | PASS | 通过（P10-E/P10-F 回归 + 全量 2921） | 2525 FongMi JS 首页/分类/详情/播放通过；分类显示 `P10E ext:p10e-ext`；Media3 `playing=true`（`p10f_2525_js_*.png`） | 不涉及（Fixture） | `HybridJsSpider` 每站点独立实例/QuickJS 上下文；`SpiderTaskScheduler` 同 key 串行、超时释放；`js_script_cache.dart` 支持持久化/离线回退；`CatVodEngine` 调用均经超时封装。 |
| F2.3 | HTTP 站源 type 0/1/4：Header/Cookie/Referer、GET/POST、编码、错误与播放路径 | PASS | 通过 | 既有 2520/2521 夹具播放回归 | 不涉及（Fixture） | `TvBoxHttpSiteRuntime` / `TvBoxHttpClient`；P10-E 夹具测试与全量测试；未改 P10-D 安全决策。 |
| F2.4 | Python 站源运行时（CPython/Chaquopy 等评估与集成） | BLOCKED | 不可运行 | 不适用 | BLOCKED: `python_runtime_missing` | 仓库与 APK 均无 Python 运行时；P10-F 未引入 Chaquopy/CPython。评估：需新增原生/native 运行时与插件（增大 APK、AGP 9.4.1 兼容与多 ABI 维护成本高），属于独立运行时工程；当前判定 `NOT_RECOMMENDED` 于本轮接入，保留 `BLOCKED: python_runtime_missing`。 |
| F3.1 | 统一 `CloudDriveProvider` 模型/注册表与夸克 Provider（安全会话、分享解析、分页、转存、下载地址刷新、Header、登出清理） | PASS（代码/夹具） / BLOCKED（真实账号） | 通过（`p10_f_cloud_drive_test.dart` 等） | 网盘账号页→「分享解析与播放」→夸克未授权提示可见（`p10f_2525_cloud_view.png`）；真实授权/播放 BLOCKED | BLOCKED（无真实已授权账号与分享资源） | 新增 `cloud_drive_provider.dart`；`QuarkCredential` 改 `KeystoreSecureStore`（旧明文 `quark_cookie` 读取后迁移并删除）；`QuarkPan` 支持分页与 Cookie 注入。 |
| F3.2 | 阿里云盘 Provider（OAuth refresh token、匿名分享元数据、转存后自有盘直链、错误分类） | PARTIAL（代码/夹具） / BLOCKED（真实账号） | 通过 | 分享解析页切换阿里云盘，未授权提示与提取码限制文案可见（`p10f_2525_cloud_aliyun.png`）；真实授权/播放 BLOCKED | BLOCKED（无授权 refresh_token/分享资源） | `AliyunCloudDriveProvider` 复用 `AliyunAuth`/`AliyunTokenStore`（Keystore）与 `AliyunPan`；匿名分享有提取码或官方接口不支持时显式 `passcode_required/passcode_unsupported`；分享直链已下线，必须显式 `persistToDrive=true` 转存到自有盘。 |
| F3.3 | 真实分享密码、目录分页排序、视频筛选、下载 URL 过期刷新、账号隔离与退出清理 | PARTIAL | 通过（Fixture 提供 fake provider/cache） | 真实流程 BLOCKED | BLOCKED | `CloudDriveView` 支持分享链接/提取码、刷新、分页加载、视频筛选、目录进入、转存确认、播放；`CachedCloudDriveProvider` 以 provider+accountId 作 scope，logout/revoke 清 scope；真实账号未验证，不能宣称真实网盘闭环通过。 |
| F4.1 | 网盘 UI → FileBrowser → PlaybackSourceResolver → HeaderPolicy → ProxyDecisionEngine → Media3 | PARTIAL（Fixture 闭环）/ BLOCKED（真实云盘） | 通过（`p10_f_cloud_drive_test.dart` 5 tests） | 2525 `CloudDriveView` 可打开并展示输入/未授权态；真实云盘播放 BLOCKED；同一 Release 的 JS 夹具经 Media3 播放通过 | BLOCKED | `cloud_drive_playback.dart` 注册 `clouddrive://` 句柄并调用 `CatVodRepository._playCloudDrive`，经既有 `_finalizePlayback(MediaRefreshSource.panAuthorization)` 进入 P10-D 播放决策与 Media3；不绕过安全决策。 |
| F5.1 | 统一持久化缓存：ext / lives / EPG / JS 脚本 / 网盘目录与短时播放地址 | PARTIAL | 通过（`p10_f_persistent_cache_test.dart` 8 tests + `p10_f_cloud_drive_cache_test.dart` 2 tests） | 离线冷启动保留配置标题（`p10f_2525_offline_launch.png`），恢复网络后首页内容渲染（`p10f_2525_recovered.png`）；ext 分类显示 `p10e-ext`；完整离线自动恢复仅单元验证 | 不涉及 | `TvBoxPersistentCache`：命名空间、TTL、SHA-256、原子写、容量淘汰、退避、旧写不得覆盖新写、scope 隔离、损坏/过期读取诊断；`SpiderExtResolver` 5 分钟内存缓存 + 磁盘持久缓存与 stale 回退；`LiveSourceManager` 播放列表/EPG 持久化与离线回退；`JsScriptCache` 持久化/ETag/304/失败回退；`CachedCloudDriveProvider` 网盘缓存。 |
| F5.2 | 配置/JAR 既有缓存 | PASS | 通过 | 既有 2520/2521 真机 + 2525 启动 | 不涉及 | 配置走 `FileConfigCacheStore`（SHA-256 命名、保留 5 版、原子 temp rename、ETag/Last-Modified）；JAR 走 `SpiderJarManager`（校验后原子替换、强制刷新失败保留旧文件）。 |
| F6.1 | Clash fake-IP 可信代理显式配置（默认关闭、持久化、审计、仅精确 host + ≥/24 规则、仅回环/私网代理端点、peer 校验、逐跳校验） | PASS | 通过（`p10_f_fake_ip_proxy_test.dart` 13 tests） | 设置页默认关闭、规则为空可见（`p10f_2525_proxy.png`）；真实代理链路未在设备启用 | 不涉及（Fixtures 本地代理） | `trusted_proxy_policy.dart` 拒绝整段 `198.18.0.0/15` 与 `/23` 等宽网段；`TvBoxNetworkGuard` 未配置时保持严格拒绝；显式规则只放行指定 host+Cidr；`TvBoxHttpClient` 校验代理端点与 peer 地址，重定向跨 host 重新校验；不可信 host/回环重定向仍拒绝。 |
| F6.2 | 可信代理设置 UI（开关、规则增删、错误反馈） | PASS | 通过（`p10_f_trusted_proxy_view_test.dart` 3 tests） | 2525 设置页与添加域名规则弹窗可见（`p10f_2525_proxy.png` / `p10f_2525_proxy_dialog.png`） | 不涉及 | `TrustedProxyView` 挂在「我的」；默认关闭；读取/保存/关闭走 `TrustedProxyPolicyStore`；弹窗控制器归 StatefulWidget 管理，退出动画不触发 disposed。 |
| F7.1 | 自动化测试与静态分析 | PASS | Flutter 全量 `2921 passed, 9 skipped`；P10-F 定向 40 tests；JVM 自测 18 passed | 不适用 | 不适用 | `flutter test --no-pub` exit 0（日志 `_p10d_work/p10f_full_test_2.log`）；`flutter analyze --no-pub lib test` 0 error、537 warnings/infos（既有基线，P10-F 相关文件定向 analyze No issues found）。 |
| F7.2 | Release APK / R8 / 最终产物 | PASS | 通过 | 已安装 2525 并验证启动、首页、JS 分类/详情/播放、网盘页、代理页、内外屏切换（`p10f_2525_*.png`） | 不适用 | APK `41,947,639` B，SHA-256 `82A342B168697AE16637CC776AA42F36C78F4BD5567F18DC8153001731D1C391`，versionCode 2525，versionName 0.1.0；`flutter build apk --release --no-pub --build-number=2525 --build-name=0.1.0` 输出 `√ Built ... (40.0MB)`；日志见 `_p10d_work/p10f_release_build_2525.log`。 |
| F8.0 | P9 保护清单 | PASS | `files=27 same=23 diff=4` | 不适用 | 不适用 | `verify_p9.ps1`；差异仅 `MainActivity.kt`、`navigation_dock.dart`、`ref_player_stage.dart`、`player_stage.dart`；P9 WIP 未暂存、未覆盖。 |
| F9.0 | 报告与证据 | PASS | 通过 | 不适用 | 不适用 | 主报告 `MAZHA_P10_F_REAL_WORLD_SOURCE_CLOUD_DRIVE_INTEGRATION_R3.md` + 本矩阵；日志与截图见 `_p10d_work/` 与 `docs/evidence/`（如生成）。 |

## 最终判定

- 代码级交付与自动化/Fixture 验证：**PASS**
- 真实外部服务 / 真实网盘账号 / Python 运行时：**BLOCKED**（不是测试通过项）
- 综合判定：**PARTIAL**

