# MAZHA-P10-B4 现代 FongMi Kernel 生产接入只读审计

> 状态：**只读审计 + 接口设计**。本阶段不修改生产代码、不修改依赖、不修改 Android 配置，也不改变任何路由默认值。
>
> 审计基线：`3084934 MAZHA-P10-B3-NETWORK-FORMAT-FIX`（本地 `main`）。本报告只新增文档；开工前工作区的 P9 WIP 与两份 P10 审计报告保持原样。

## 0. 结论摘要

| 事项 | 结论 |
|---|---|
| 现代 FongMi Kernel 是否已在生产订阅业务中生效 | **PASS（审计结论：否，未生效）**。默认 `RouteMode.off`；`KernelBridge` 没有可供业务调用的站点出口；唯一真实调用链是 `selfTest` 诊断 |
| Kernel 轨道是否能在当前构建中被选中 | **PASS（审计结论：不能）**。`ProductionSiteRouter` 在生产构造时使用默认空 `kernelVerified`；`RouteMode.on` 被原生桥固定拒绝（`on_not_authorized`） |
| Legacy 与 Kernel 双轨是否生产接线 | **PASS（审计结论：仅声明，未接线）**。`DualTrackKernelFacade`/`LegacyBridgeImpl` 均存在，但 `DualTrackKernelFacade` 无生产实例化；`LegacyBridgeImpl` 只接到诊断用的 `LegacyProbeBridge` |
| 独立 QuickJS Runtime 模块依赖是否满足 | **BLOCKED**。Kernel 的 JS spider 依赖独立签名 APK `com.fongmi.runtime.quickjs` 及匹配的 `fongmi-quickjs-ng-0.17-v13` 模块；app 内置的 `quickjs-android` 不满足 `RuntimeModule` 校验 |
| 生产接入建议 | **只读设计**，见 §6。建议分阶段：先建立 KernelBridge 业务出口 + 显式授权开关 + 逐站白名单/能力验证，再接 `DualTrackKernelFacade(legacy = LegacyBridgeImpl)`；任何阶段失败回退 Legacy；当前构建保持 `off/probe` |
| B4 交付状态 | 审计 **PASS**；生产接入实现 **NOT TESTED**（本阶段明确不改代码）；真机生产切换 **NOT TESTED** |

## A. 基线、保护与范围

| 项 | 值 |
|---|---|
| 工作目录 | `M3CatVod`（`D:\Programs\DeepSeek Harness\ANDMD3\M3CatVod`） |
| 分支 | `main` |
| HEAD | `3084934`（B3）← `f6dff9e`（B2）← `c7da022`（B1）← `f56a5f1`（R3 回填） |
| origin/main | `f56a5f1`（B1–B3 尚未 push，最终阶段统一推送并三方核对） |
| 只读对象 | `android/app/src/main/kotlin/com/m3catvod/kernel/**`、`android/adapter/**`、`android/kernel-vod/**`、`android/kernel/**`、`android/kernel-quickjs/**`、`lib/catvod/kernel_route.dart`、`lib/catvod/catvod_repository.dart`、`lib/ui/settings/site_runtime_view.dart` |
| 未触碰 | 所有 P9 WIP 文件、`docs/MAZHA-P10-DOCK-AUDIT.md`、`docs/MAZHA-P10-FONGMI-KERNEL-AUDIT.md`、`docs/evidence/p10_r3/**` |
| 本阶段代码改动 | 无（仅新增本报告） |

## B. 当前生产播放架构（审计事实）

1. **Dart 生产默认走 Legacy**：`lib/catvod/catvod_repository.dart:76-77` 默认 `KernelRouteClient` + `RouteMode.off`（`routeModeFromEnv()` 缺省 `off`，可用 `--dart-define=M3_KERNEL_ROUTES=probe` 查看观测，不允许 `on`）。`catvod_repository.dart:261-300` 仅在非 `off` 时向原生 `com.m3catvod/kernel` 下发配置/探测；`_dispatch` 中各业务出口在 `off` 时直接执行既有 CatVod 路径（L320 起）。
2. **Dart JS 站与旧引擎在 Legacy 中**：`lib/catvod/catvod_repository.dart` 的 JS 站分支使用 Dart 侧 `JsSiteClient`（进程内 flutter_js/QuickJS），非 Kernel 侧 `SiteLoader`；普通站走 `CatVodBridge`/`CatVodEngine`（`android/catvod/**`）。
3. **Kernel 侧仅有观测/自检桥**：`android/app/src/main/kotlin/com/m3catvod/kernel/KernelBridge.kt`（channel `com.m3catvod/kernel`）只暴露 `setMode`、`setConfig`、`probeAll`、`route(s)`、`observe`、`state`、`close`、`selfTest`。`setMode("on")` 在 `KernelBridge.kt:153` 固定返回 `on_not_authorized`；`setConfig`/`observe` 做纯路由决策与观测，不调用 `VodApi`。
4. **适配层已具备业务实现但未接线**：`FongMiKernelFacade`（`android/adapter/.../FongMiKernelFacade.kt:26`）实现 `KernelFacade` 五出口，内部调 `kernel-vod` 的 `SiteLoader`/`VodApi`；`KernelFacade` 只被 `FongMiKernelFacade` 与 `DualTrackKernelFacade` 实现，`DualTrackKernelFacade`（`DualTrack.kt:128`）未在任何生产桥中构造。
5. **诊断自检是唯一 Kernel 真实调用**：`MainActivity.kt:28` 注册 `KernelBridge(applicationContext)`；`KernelBridge.kt:106` 的 `selfTest` → `KernelSelfTest.run(context)`（`KernelSelfTest.kt:41`）→ `FongMiKernelFacade`。`KernelSelfTest` 为三个硬编码 Case（2 个本地 JS 站 + 1 个 JAR 站），不是用户订阅站点，不参与首页/详情/播放业务数据流。Dart 侧仅 `kKernelSelfTest`（`lib/dev/kernel_selftest.dart:10`，默认 `false`）可触发。
6. **诊断页只做 probe**：`lib/ui/settings/site_runtime_view.dart:78-79` 调 `KernelRouteClient.setMode(RouteMode.probe)`，随后 `applyConfig`/`probeAll`/`routes`；不消费任何 Kernel 业务结果。

## C. 模块与文件盘点

| 模块 | 文件（代表） | 作用 |
|---|---|---|
| `:kernel` | `android/kernel/src/main/java/com/github/catvod/**`（crawler/Spider、net/OkHttp、runtime/QuickJsRuntime、utils/RuntimeModule 等） | 上游 CatVod 核心源码（共享 Spider 抽象、网络、Runtime 模块机制） |
| `:kernel-quickjs` | `QuickJSLoader`、`RuntimeEntry`、`crawler/Spider`、`method/{Global,Invocation,Network,ProxyBody,Sockets,Streams,Cache,Dialogs}` | QuickJS Runtime 的宿主对接与 JS 方法实现 |
| `:kernel-vod` | `SiteDef.kt`、`api/VodApi.kt`、`bean/**`、`loader/SiteLoader.kt`（`src/main/kotlin/com/fongmi/vod`） | FongMi VOD 业务层最小子集：站点加载、五出口调用、结果/DTO 转换 |
| `:adapter` | `FongMiKernelFacade.kt`、`KernelFacade.kt`、`DualTrack.kt`、`RouteCore.kt`、`DtoMapper.kt`、`KernelDtos.kt`、`QuickJsProbe.kt`、`SiteCompat.kt` | UI/业务 DTO ↔ 内核 facade；路由决策与双轨框架 |
| app kernel bridge | `android/app/src/main/kotlin/com/m3catvod/kernel/{KernelBridge.kt, KernelSelfTest.kt, ZxingRuntimeProbe.kt}` | Flutter MethodChannel 桥；自检；诊断 |
| app legacy bridge | `android/app/src/main/kotlin/com/m3catvod/legacy/{LegacyBridgeImpl.kt, LegacyProbeBridge.kt}` | 将旧 `CatVodEngine` 适配为 `LegacyBridge`（真实实现只用于 probe） |
| Dart 路由客户端 | `lib/catvod/kernel_route.dart` | `RouteMode` 解析、channel 调用、`SiteRouteInfo`/`SiteRouteStore` |
| Dart 诊断页 | `lib/ui/settings/site_runtime_view.dart` | 站源运行时探针（Kernel/Dart JS/Live 三类） |

## D. 路由规则与“已验证”状态

`android/adapter/src/main/kotlin/com/m3catvod/adapter/RouteCore.kt`：

- `ProductionSiteRouter(kernelVerified = emptySet())`（L155-156）按站点规则输出 `LEGACY`/`DIRECT`/`KERNEL`/`UNKNOWN`；`decideAll`（L173）只做纯函数决策。
- `VerifiedSites`（L88）hardcode 6 个 guard 站的已知 key/api 及已验证能力；这些只是**证据表**，未自动授予 `KERNEL` 轨道（仍须 `kernelVerified` 集合命中，L237）。
- 当前 `KernelBridge.kt:51` 用 `ProductionSiteRouter()` 默认构造，`kernelVerified` 为空；因此任何站点都不会被判为 `KERNEL`。即使未来注入集合，也须满足能力验证/API 未漂移等前置条件。
- `DualTrack.kt` 的 `DefaultSiteRouter` 只是另一套（更宽松的）kernelCanRun 判定；`DualTrackKernelFacade` 的 `legacy` 默认 `UnavailableLegacyBridge`（L106-118），未传真实 `LegacyBridgeImpl` 时会明确抛错而非静默退回。`LegacyBridgeImpl`（`android/.../legacy/LegacyBridgeImpl.kt:27`）已实现 `supports/home/category/search/detail/play/close`（`supports` 在 L51），但只在 `LegacyProbeBridge` 诊断中使用。

**结论**：路由核心与双轨 facade 的设计雏形已存在，但生产“决策 → 业务调用 → 失败回退”的闭环缺失；当前 `RouteMode.on` 被硬拒绝，`kernelVerified` 为空，KernelBridge 没有业务方法。

## E. `kernel-vod` 实现事实与边界

- `SiteLoader`（`android/kernel-vod/.../loader/SiteLoader.kt:33`）：
  - `csp_*` → DexClassLoader jar spider；`*.js`（`contains(".js")`）→ QuickJS；Python/Node → `UnsupportedOperationException`；其余按内置 spider 查找。
  - JS 路径 L171 调 `RuntimeModule.QUICKJS.entry(QuickJsRuntime::class.java)` → `Session.spider(...)`；因此没有独立 QuickJS 模块时 JS 站直接失败。
  - jar 与 JS 文件缓存位于 `filesDir/kernel-vod-jars`、`filesDir/kernel-vod-js`，包含 md5/只读处理；`close` 清理会话。
- `VodApi`（`api/VodApi.kt`）：`home`（L64）合并 `homeContent(true)` 与 `homeVideoContent()`；`category`（L74）、`search`（L89，随 `page` 切换 2/3 参数调用）、`detail`（L101，`detailContent(listOf(id))` 后 `setFlags`）、`play`（L109，`playerContent(flag,id,vipFlags)` 后 `setFlags`，返回 `PlaySpec` 语义）。`Trace` 记录 `rawHead`/`rawSample` 并写入 `M3KernelVod` 日志（含响应片段；生产接线前需接入脱敏/限长策略）。
- `FongMiKernelFacade`（`android/adapter/.../FongMiKernelFacade.kt:43`）：
  - `loadConfig` 构造 `SiteDef(type=3, header=emptyMap())`，不保留原订阅 header/type 细节；`home` L110、`category` L115、`search` L123、`detail` L126、`play` L144 仅做 DTO 映射。
  - `state()` L78 使用 `quickJsProbe()` 判断 `quickJsAvailable`；不对 Guard 私有 jar、python/node 做兜底。
- `KernelSelfTest`（`KernelSelfTest.kt:41-…`）：三 Case `js-dytt`、`js-lz`、`jar-m3`；`jar-m3` 从 assets `kernel-test/spider.jar` 复制到可写目录；结果要求 `okSteps >= 5 && detail != null` 才算 pass。此自检只代表硬编码样例可用性，不等价于生产订阅站全部可用。

## F. 外部 QuickJS Runtime 模块约束

`android/kernel/src/main/java/com/github/catvod/utils/RuntimeModule.java`：

- `QUICKJS`（L40）要求 APK 包名 `com.fongmi.runtime.quickjs`、兼容 ID `fongmi-quickjs-ng-0.17-v13`、native 库 `libquickjs-wrapper.so`、入口类 `com.fongmi.quickjs.RuntimeEntry`、apt 资产 `assets/js/lib/net.js` + `assets/js/lib/spider.js`（具体 meta 在 manifest 校验中）。
- `verifyPackage` 要求外部模块签名与宿主包签名匹配；`createEntry` 通过 child-first `PluginLoader` 防止实现类被宿主捆绑；不匹配/未安装会抛 `MissingException`（`QuickJS module is not installed`）或 `Runtime implementation is bundled in the host`。
- app 的 `quickjs-android:1.4.6`（Dart JS 宿主）**不是**该 Runtime 模块；因此即使自检/生产接入 Kernel，未安装独立模块时所有 Kernel JS 站会明确失败，必须把该依赖判为不可用并回退 Legacy，而不是伪装成功。

## G. 缺口清单（供后续生产接入任务）

| # | 缺口 | 影响 | 证据 |
|---|---|---|---|
| G1 | KernelBridge 无业务出口（home/category/search/detail/play） | 生产无法通过 channel 使用 Kernel | `KernelBridge.kt` 方法仅观测/自检 |
| G2 | `setMode("on")` 硬拒绝，缺少明确授权/开关协议 | 无法合法启用 Kernel 轨道 | `KernelBridge.kt:153` |
| G3 | `kernelVerified` 生产为空 | 无站点可被判 `KERNEL` | `RouteCore.kt:155-156`、`KernelBridge.kt:51` |
| G4 | `DualTrackKernelFacade` 未实例化/未注入 `LegacyBridgeImpl` | 无“Kernel→Legacy”回退闭环 | 全仓 grep；`DualTrack.kt:128-130` |
| G5 | Dart 生产业务未走 Kernel 路径 | Kernel 只停留在诊断/自检 | `catvod_repository.dart` `off` 默认；`site_runtime_view.dart` probe |
| G6 | 独立 QuickJS Runtime 模块依赖与签名校验 | JS 站 Kernel 路径不可用/不可复现 | `RuntimeModule.java`；`QuickJsProbe.kt` |
| G7 | 站点类型/header/Guard/py/node 覆盖不完整 | 部分站只能停留 Legacy/直连 | `FongMiKernelFacade.loadConfig`、`SiteLoader` |
| G8 | Kernel 日志可能包含原始响应片段 | 生产接入需脱敏/长度预算 | `VodApi.Trace` 日志 |
| G9 | `RouteMode.on` 由 Dart 编译期开关传入但无运行时授权 UI | 启用流程不可审计 | `kernel_route.dart:17-20`、`KernelBridge.kt:153` |

## H. 生产接入接口设计（建议，不实现）

> 目标不是“把 on 打开”，而是建立可回滚、可逐站验证、失败必回退的生产闭环。当前阶段保持 `off/probe`。

### H1. 路由与授权协议

1. **默认关闭**：`RouteMode.off` 保持默认；`probe` 仅观测不下发业务；`on` 需要显式的本地授权会话（授权源、范围、有效期、可审计事件），未授权时 bridge 继续返回 `on_not_authorized`。
2. **授权粒度**：按“订阅配置指纹 + 站点 key + 能力集合（HOME/CATEGORY/SEARCH/DETAIL/PLAY）”授权，而不是全局布尔；配置变化/指纹漂移自动失效。
3. **白名单与证据**：只有 `KernelFacade` 已通过真机/用例验证且 API/扩展未漂移的站点才允许 `KERNEL`；此前证书/证据只用于诊断，不自动进入生产表。其余站点保持 Legacy/DIRECT/UNKNOWN。
4. **回退**：Kernel 调用失败（初始化、外部 Runtime 缺失、解析失败、数据缺失）在同一请求上下文明确记录原因，按预算回退 Legacy；禁止静默切到另一站或返回伪造空成功。

### H2. KernelBridge 生产业务契约（新增，待实现）

建议在 `com.m3catvod/kernel` 增加（全部 JSON，版本化）：
- `openSession({mode, authorization?, configFingerprint}) → {sessionEpoch, acceptedSites}`：校验授权/指纹，返回本会话可用站点；`off/probe` 返回诊断态。
- `home(key) / classes(key) / category(key, tid, page, filter, extend) / search(key, keyword, quick, page) / detail(key, vodId) / play(key, flag, episodeId, vipFlags)`：与 `KernelFacade` 五出口 + classes 对齐，返回现有 DTO JSON（`list`/`classes`/`play` 字段与 Dart 侧解析一致）。
- `cancel(requestId) / closeSession(reason)`：取消与关闭；所有结果携带 `sessionEpoch` 与 `track`，防止旧会话数据回写。
- 错误分类：`unauthorized`、`runtime_missing`、`site_not_allowed`、`site_failed`、`session_closed`、`timeout`；错误不携带响应原文/敏感 header。

### H3. 双轨装配

1. 在 `KernelBridge`（或独立的 `KernelService`）中持有单个 `DualTrackKernelFacade(kernel = FongMiKernelFacade(context), legacy = LegacyBridgeImpl(CatVodEngine.get()))`，**只在 on 授权会话**中创建/启用；`off/probe` 不持有业务实例。
2. `RouteCore.ProductionSiteRouter` 接受授权后的 `kernelVerified` 集合（带能力校验），并由 `KernelBridge` 用同一决策渲染 `routes` 与 `observe`；不另写一套路由规则。
3. Dart 侧 `CatVodRepository` 在 `RouteMode.on` 且单站 `track == KERNEL` 时才走 Kernel 业务方法；`LEGACY`/`DIRECT` 继续原路径；Kernel 调用失败按失败分类交回现有恢复/回退策略（不吞错，不越过播放器策略）。
4. `SiteLoader` 在 on 启用前预检外部 `RuntimeModule`；状态暴露 `quickJsAvailable`。缺失时 JS 站判 `runtime_missing` 并走 Legacy。

### H4. 观测与审计

- 指标：每站轨道、每能力调用次数/时延/错误类别、Kernel 回退次数、Runtime 模块状态；日志只留摘要（不写 Cookie/Token/完整播放 URL 参数/原始响应正文）。
- 可回滚：关闭开关或 `closeSession` 后所有后续请求立即回落 Legacy；会话代次递增使未完成结果失效。

## I. 验收计划（设计建议；本阶段未执行）

| 阶段 | 验收项 | 期望 |
|---|---|---|
| 接口单测（JVM/Android） | Bridge 参数校验、未授权 on 拒绝、sessionEpoch 过期丢弃、错误分类、DTO JSON 兼容 | 全 PASS |
| 路由单测 | 空 `kernelVerified` 仍全部 LEGACY/DIRECT/UNKNOWN；授权后仅命中已验证站且能力匹配 | 全 PASS；API/ext 漂移失效 |
| 集成（Lab） | 模拟 `LegacyBridge` 与 Kernel facade：Kernel 成功、Kernel 失败回退、Runtime 缺失回退、取消请求 | 回退不丢错误原因、不串会话 |
| 真机灰测 | 默认 off 与原行为一致；显式授权后逐个已验站点跑 home/details/play；录屏与诊断页可核对 | 逐步开启；无回归；可一键关闭 |
| 回归 | 现有 B1–B3 测试 + 播放器/恢复/路由测试 + release 构建 | 0 新增失败 |

## J. 未决问题与风险

- 是否允许运行时（非编译期）授权开关，以及授权凭证的存放/撤销方式，需要产品/安全负责人确认；在确认前 `on` 必须继续拒绝。
- 外部 QuickJS Runtime APK 的签名/升级/分发路径未定；没有它，Kernel JS 站无法作为生产内核运行。
- 订阅站点 type/header/Guard 私有 jar 的保留策略与 `VerifiedSites` 的维护机制需要和发布流程绑定。
- `VodApi` 日志中的原始响应片段需在接入前完成脱敏，否则生产日志会泄露播放地址/参数。
- Kernel 自检 `KernelSelfTest` 的网络依赖和样例站可用性受外部站点变化影响；不应作为生产健康码。
- 本报告基于当前 HEAD 源码与静态/调用关系审计；未执行完整生产 Kernel 启用、未在真机安装独立 QuickJS Runtime 模块，因此生产接入结果保持 **NOT TESTED**。
