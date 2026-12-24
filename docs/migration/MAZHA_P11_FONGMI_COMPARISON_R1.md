# MAZHA P11 FongMi 技术对标报告 R1

- 日期：2026-12-24
- MAZHA 审计基线：`108544529eebc8b44d190d39260d5f96384ad481`（`main`）
- FongMi/TV：`230763ca99d8f99d25f7674d6845210d01cbd397`（本地只读克隆 `_p11/upstream/FongMi-TV`）
- FongMi/CatVodSpider：`9d387321898c0e62e8185a73b65d866683328cd1`（本地只读克隆 `_p11/upstream/FongMi-CatVodSpider`）
- 方法：按真实源码逐文件追踪；本报告只记录源码可核对事实，不以 README 或配置页面代替源码证据。克隆只用于本地研究，不进入 MAZHA 仓库。

## 1. 结论摘要

1. FongMi 的核心优势是「配置加载 → 站点运行时（JAR / QuickJS / Python / Node）→ Spider SDK → Host API → Parse → Live → 播放器 → 本地代理」形成一条完整链路；MAZHA 当前最强的是配置源管理、备份回滚、自有夸克/阿里云盘实现与 Flutter 适配层。两者主路径不同，不能按目录逐项搬运。
2. FongMi/TV 宿主自身没有原生网盘 Provider；`FongMi/CatVodSpider` 当前仓库只有 7 个 Java 文件（AList、Demo、Market、MQiTV、Proxy、Push 等），网盘能力主要由下游 Spider/JAR 提供。MAZHA 的网盘 Provider 必须按实际分享协议继续自研并真实验证。
3. MAZHA 的 FongMi 内核移植当前只完成 `off / probe / selfTest` 形态（`KernelBridge` 未进入生产主路由）。P11 没有把内核移植伪装成已完成生产接入。
4. 两项必须先处理的不兼容：
   - FongMi 的 `type == 4` 是 HTTP 扩展协议；站源 `type == 3` 才是 Spider 槽位（FongMi/TV `app/src/main/java/com/fongmi/android/tv/api/SiteApi.java:107-109` `isSpider` 仅判 `site.getType() == 3`）。MAZHA 旧代码把 `type == 4` 当 JS，把 `type == 3` 当直播；P11 已修正运行时判定与空结果分类（`lib/catvod/runtime_capability.dart`、`lib/catvod/aggregate_search_coordinator.dart`）。
   - FongMi 的 Spider 可通过 `Runtime.dialog` / `Activity` 弹输入框、选择和二维码；MAZHA 旧引擎主动禁用了 dialog 与 Activity，依赖弹窗的 JAR/JS 爬虫会静默返回空结果。P11 尚未恢复该宿主能力，列入后续路线。
5. 运行时能力差距：FongMi 通过 `RuntimeModule` / 外部独立 Runtime APK 提供 QuickJS、Python、Node、Thunder、MPV、BDJ 等入口；MAZHA 当前只有 JAR（DexClassLoader）与旧 JsSpider（quickjs-android），Python/Node 仍为 `MISSING`，FongMi QuickJS 在 MAZHA 为 `BLOCKED_UPSTREAM`（需要同签名外置 `com.fongmi.runtime.quickjs` APK，`kernel-quickjs/libs/runtime-release.aar` 未接入 gradle）。
6. 播放侧：FongMi 同时维护 Exo 与 MPV 播放器并带自研 Media3 扩展 API；MAZHA 的 Media3 1.9.2 公开依赖不具备这些自定义 API，且 P11 明确不得改播放器 UI/P9 能力。因此只借鉴策略与接口，不搬 FongMi 播放器实现。
7. 许可证：FongMi/TV 根目录为 GPLv3；CatVodSpider 的 kernel/crawler 同源，使用或改写上游代码时需要按 GPLv3 处理分发义务。P11 对上游只做语义对照与独立实现，不粘贴 GPL 代码。

## 2. 两条链路的结构对照

### 2.1 FongMi/TV

- 配置与站点：`api/SiteApi` 管理站点加载，`Site.getType()` 对应加载槽位；`runtime` 包下 `PythonRuntime`、`QuickJsRuntime`、`NodeRuntime`、`ThunderRuntime`、`MpvRuntime` 等通过 `RuntimeModule` 统一探测与加载。
- Spider SDK：`catvod` 模块提供 `crawler/Spider`、Host、Runtime、Net、Bean；JAR 以 DexClassLoader 加载，JS/Python 以独立 runtime 执行。
- Parse / Live：`parse`、`impl` 下有 Parse 引擎与 live 解析；`ParseJob` 类型区分 WebView、HTTP JSON、jsonExt、jsonMix、super 等；`LiveParser`/`Live` 支持 EPG、catchup、header 等。
- 播放：`player` 下有 Exo 与 MPV 两套实现；`playback`、`player` 与本地代理协作；对 Media3 使用了带自定义 API 的构建（普通 `androidx.media3` 无法直接编译其播放器代码）。
- HTTP：`catvod/net/Net`、`NetCache`、`NetStore`、`NetTrace` 构成统一网络栈；Cookie/超时/TLS/代理/并发取消在 Net 内统一处理。
- Host API：JS Host 暴露 `req`、`http`、DOM/编码/加密等工具，并支持 `Runtime.dialog`、`Activity` 等宿主交互。

### 2.2 MAZHA（P11 基线）

- Source/配置：`ConfigSourceManager` + `TvBoxConfigRepository` + `CatVodRepository`。P11 已让 `ParsedConfig` 透传 `fromCache/stale/error/version`，并在切源/启动路径启用 `verifyDependencies`。
- 运行时：生产主路由在 Dart `CatVodRepository`：
  - JAR：Dart → `CatVodApi` → `CatVodBridge` → `CatVodEngine` → DexClassLoader → `SpiderTaskScheduler`。
  - JS：`JsSiteClient` → `JsSpiderEngine`（旧 quickjs-android）→ `JsSpider`；P11 新增真实 HTTP 响应语义与 `TvBoxHttpClient.request()` 接入。
  - HTTP CMS：`TvBoxHttpSiteRuntime` → `TvBoxHttpClient`，统一 guard、Cookie、重定向与超时。
  - 网盘：`CatVodRepository._expandPanShare` + CloudDriveProvider Registry + `CloudDrivePlaybackRegistry` + Media3。
- Kernel：`kernel`/`kernel-quickjs`/`kernel-vod` 存在但未成为默认生产运行时；FongMi QuickJS 需要外置同签名 APK。
- Parse：`ParseEngine` + `CatVodApi.loadParse/sniff` 两套并存；P11 将播放解析集中到 `PlaybackResolver`。
- 播放：Media3 单栈；`PlayerFacade`/`PlayerView`/`MediaPlanBuilder`；P9 双层播放 UI 与折叠屏能力是保护资产。

## 3. 能力对照矩阵

| 能力域 | FongMi/TV | FongMi/CatVodSpider | MAZHA P11 前 | MAZHA P11 后 | 责任/结论 |
|---|---|---|---|---|---|
| 配置拉取与缓存 | 有配置加载与缓存 | 不负责 | 有，但 `parse` 丢弃 stale/error | `ParsedConfig` 透传信任元数据；启动切源校验依赖 | PASS（配置态） |
| CMS HTTP 站点 | 有 HTTP 扩展/解析 | 部分 | 有，JS/配置 fallback 绕过统一 guard | `_getBytes/_probeMedia` 走 guard；JS host 走 `TvBoxHttpClient.request` | PASS（单测） |
| Java Spider/JAR | 有 | 示例仓库 | 可用；destroyAll 不调 close、错误吞 | 未改变 JAR 调度；记录缺口 | PARTIAL |
| QuickJS/JS | 完整 runtime + host API | quickjs-api.jar | 旧 quickjs-android；伪 ESM；错误变 `"{}"`；HTTP 伪 200 | 真实 status/header/cookie 传入 JS；ESM/动态 import/超时仍未完全实现 | PARTIAL |
| Python/drpy2 | 有 PythonRuntime（外置模块） | 无 Python 实现 | MISSING | 未引入 Chaquopy/外部 Python runtime | MISSING |
| Node | 有 NodeRuntime 入口 | 无 | MISSING | 未引入 | MISSING |
| 独立 Runtime APK | 有 `RuntimeModule` 机制 | 不负责 | 有接口，无资产 | 未改变 | BLOCKED_UPSTREAM |
| Spider dialog/Activity | 有 `Runtime.dialog`、Activity | 部分 Spider 使用 | 禁用，调用返回异常/空 | 未恢复 | PARTIAL（阻塞 UI 交互型爬虫） |
| HTTP/Cookie/代理 | 统一 Net 栈 | 依赖宿主 | 自有 guard + `TvBoxHttpClient`；代理层有 URL h 凭据泄漏 | P2 统一部分；代理 URL h 仍存在（原生侧未改） | PARTIAL |
| 网盘聚合识别 | 宿主无原生网盘 Provider | 无 | 仅 Quark 正则展开、非夸克直接报错、Registry 分裂 | 新增 Baidu/UC Provider 与 Registry 注册；分享/播放统一走 Provider | PARTIAL（真实账号需扫码） |
| Cloud Drive Provider | 无 | 仅 AList 等 Spider | 仅 Quark/Aliyun | Quark/Aliyun/Baidu/UC；115/tianyi/123 仍只规格 | PARTIAL |
| 网盘账号与 Token | 不在 TV 仓库 | 无 | 四路登录、无多账号；启动抖动清会话 | 启动单次 load + 探活；网络错误保留 Cookie；多账号仍未实现 | PARTIAL |
| 二维码授权 | 由 Spider 弹 QR（Runtime.dialog） | 无 | Quark 原生 QR；Aliyun/Baidu/UC 多走 WebView；Aliyun QR 无法拿 refresh_token | 未改 UI/后端 QR 流程；记录阻塞 | PARTIAL/BLOCKED_AUTH |
| 分享/文件/选集 | 由 Spider/JAR 实现 | 部分 Spider 负责 | 仅 Quark 正则 + 失败回原 vod | Provider `resolveShare/listFiles/resolveDownload`；Baidu/UC 直链；Aliyun 分页 | PARTIAL |
| 播放解析 Parse | ParseJob 多类型 | 不负责 | 两套解析并存、错误被 sniff 掩盖、丢 headers | `PlaybackResolver` 统一 direct/parse/sniff、保留 headers、失败抛出带 code/stage 的异常 | PASS（单测）/PARTIAL（真实样本有限） |
| Live/EPG/catchup | 有 Live 解析与 catchup | 不负责 | stale/error 被丢弃、缓存无上限 | 写回 stale error、缓存上限与 LRU；catchup/EPG 能力未扩展 | PARTIAL |
| 播放器 | Exo + MPV + 自研 Media3 | 不负责 | Media3 单栈（P9 资产） | 不改播放器 UI；P3 解析出口统一 | PASS（保留）/PARTIAL（FongMi 高级能力未搬） |
| 原生代理 | 有 | 不负责 | 有 HLS/DASH/MediaStream 代理与安全策略；`totalBudgetMs` 未生效、h 泄漏 | P11 未改原生代理 | PARTIAL |
| 诊断/日志 | 统一事件与 Host 日志 | 部分 | 字符串分类、日志打印 URL/凭据风险 | `sourceLog` 全局脱敏 URL query/Token/Cookie；保留阶段前缀 | PARTIAL（原生侧未改） |
| 测试 | 上游工程化 | 少 | 有 2900+ Dart 测试 | 3011 测试通过、P11 37 项定向分析零问题；P11 新增 34 测试 | PASS（自动化） |

## 4. FongMi 可复用经验（不是代码搬运）

1. **运行时能力先探测再路由**：`RuntimeModule` 将 Python/QuickJS/Node/Thunder 的可用性作为显式能力，而不是失败后静默 fallback。P11 采纳为方向：MAZHA 的 `capabilityOf` 区分 `pythonMissing`、`jarPresent`；下一步应把 QuickJS 与外部 Runtime APK 状态同样暴露到 `runtimeStatus()`。
2. **统一 Net/HTTP 语义**：FongMi 的 `Net` 统一 Cookie、header、超时、缓存、取消；P11 已把 JS 请求与配置 fallback 收口到 `TvBoxHttpClient`，后续应继续覆盖 `HttpJsScriptFetcher`、parse/sniff、播放探测等遗漏点。
3. **JS/Python Host API 约定**：FongMi JS Host 的 `req/http/request/fetch` 返回结构化响应并有 host 超时；P11 已把 MAZHA JS host 的 `http/request/fetch` 改为真实 `{content, body, code, status, ok, headers}`，`req` 仍返回正文。动态 import、ESM 循环、top-level await、宿主 dialog 仍未实现。
4. **Parse 类型分层**：FongMi 以 ParseJob 类型区分 WebView/HTTP/jsonExt/jsonMix/super；MAZHA 的 `PlaybackResolver` 先按 `ParseEngine.selectParsers`，有解析器时失败直接抛出错误，无解析器时才嗅探，避免 sniff 掩盖解析错误。
5. **Live 解析带 catchup/EPG**：P11 只修了异常与缓存边界，FongMi `LiveParser` 的 catchup/EPG 解析可作为 P12 目标。
6. **独立 runtime 资产与许可证管理**：FongMi 的 Runtime APK 机制解决体积与签名问题，但 MAZHA 若引入必须做签名/哈希校验与 APK 分发。上游 GPLv3 代码只可参考语义，直接复用需评估发布合规。

## 5. 被确认不可直接移植的部分

| 项 | 原因 | P11 决策 |
|---|---|---|
| FongMi MPV 播放器 / 自定义 Media3 API | MAZHA 依赖公开 Media3 1.9.2；P9 播放器 UI/交互受保护；无自定义构建 | 继续 Media3 单栈，不搬播放器代码 |
| 外置 QuickJS/Python/Node Runtime APK | 需要同签名 APK、payload 白名单与发布链；本仓未接入 `runtime-release.aar` | 维持 `BLOCKED_UPSTREAM`，显式标记不伪装可用 |
| FongMi `SiteApi` type 语义 | 上游 type=3 Spider / type=4 HTTP 扩展 | P11 已修 MAZHA 的 type=3/4 误判 |
| FongMi `Runtime.dialog` / Activity | MAZHA 原生桥当前禁用；恢复需修改宿主与安全白名单 | 列入后续 P12，不在 P11 强行开权限 |
| FongMi 网盘 Provider | 上游 TV 仓库无原生网盘 Provider；CatVodSpider 仅示例/AList | 自行实现 Baidu/UC 协议并按真实设备验证 |

## 6. P11 实际落地对应表

| FongMi 对照点 | P11 实现 | 证据/测试 |
|---|---|---|
| 运行时能力显式化 | `runtime_capability.dart` 修正 type=3 误判；`aggregate_search_coordinator.dart` 以 api 形态判 JS | `test/runtime_capability_test.dart`、`test/source_health_e2e_test.dart` |
| 统一 HTTP | `TvBoxHttpClient.request()` + 重定向方法改写；`js_http_transport.dart`；`_getBytes/_probeMedia` 走 guard（可注入测试 Dio） | `test/p11_core_p2_transport_test.dart`、`test/p10_e_runtime_compat_test.dart` |
| JS 真实响应 | `JsSpiderEngine` host 返回 status/headers/content；`JsHttpResponse`；`seedHttp(status, headers)` | `test/p4_js_http_replay_test.dart`、`test/p4_js_site_client_test.dart` |
| Parse 分层 | `playback_resolver.dart` + `PlaybackResolver`；headers 保留；空 URL 兼容 | `test/p11_core_p3_playback_resolver_test.dart`、`test/p10_b1_spider_data_test.dart` |
| 网盘 Provider | `baidu_pan.dart`、`uc_pan.dart`、`cloud_http.dart`；`BaiduCloudDriveProvider`/`UcCloudDriveProvider` 注册 | `test/p11_core_p4_cloud_providers_test.dart`、`test/pan_provider_test.dart` |
| 资源/并发/缓存 | `_resolveSiteExts` 4 worker+30s；`SiteRegistry` acquire timeout；`JsScriptCache` LRU；live header/playlist/epg 上限；Aliyun 分页；缓存敏感头剔除 | `test/p11_core_p6_stability_test.dart`、`test/aliyun_pan_session_test.dart` |
| 日志脱敏 | `diag_log.dart` `redactDiagnosticLine` 统一处理 URL query/fragment/userinfo、Cookie/Token/Bearer | `test/p11_core_p7_diagnostics_test.dart` |

## 7. 仍未解决 / 责任层

| 项 | 状态 | 责任层 | 原因 |
|---|---|---|---|
| Python / drpy2 / Node | MISSING | MAZHA Runtime | 无对应 runtime 资产与加载器 |
| FongMi QuickJS 外部 runtime | BLOCKED_UPSTREAM | MAZHA 构建/发布 | 需外置同签名 APK 与 `runtime-release.aar` 接线 |
| Spider dialog / Activity | PARTIAL | MAZHA 原生桥 | 安全与宿主接口未恢复；依赖弹窗的爬虫会空结果 |
| 原生代理 URL `h` 凭据、`totalBudgetMs` | PARTIAL | MAZHA android/proxy | P11 范围未改原生代理；留待 P12 |
| 网盘真实扫码授权（Baidu/UC/夸克） | BLOCKED_AUTH（现场） | 账号/上游 | 需要真实账号扫码；自动化只能验证协议夹具与单元测试 |
| 多账号隔离 | 未实现 | MAZHA Cloud session | 当前凭据存储仍单账号键；P11 未改存储结构 |
| Live catchup/EPG | PARTIAL | MAZHA Live | 仅修错误/缓存边界，未接 FongMi 完整解析 |
| Baidu/UC 真实分享全链路 | 待真机 | 上游接口 | 本机无真实可用授权/分享；需在 Fold6 验收时记录具体账号结果 |

## 8. 结论

P11 在「统一运行时判定、HTTP 语义、JS 响应、播放解析出口、网盘 Provider、缓存/并发/日志脱敏」上已经把 MAZHA 从单点 Quark/ASCII 链路推进到可扩展合同；FongMi 的成熟 runtime/parse/live/player 实现仍不能整体移植，尤其是 GPLv3 与自定义 Media3 依赖使其只能作为设计参考。当前最明确的后续优先级是：① 恢复或明确下线 Spider dialog 能力；② 原生代理凭据 URL 与 totalBudget 修复；③ Python/Node/QuickJS runtime 的真实资产接入；④ 网盘多账号与真实扫码验收。
