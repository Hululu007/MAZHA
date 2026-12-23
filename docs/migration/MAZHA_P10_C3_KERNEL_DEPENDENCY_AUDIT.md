# MAZHA P10-C3 — FongMi Kernel 依赖、授权与三方案审计

> 性质：只读审计与方案结论，本阶段不启用 Kernel 生产轨道，不改 `on_not_authorized` / `kernelVerified`，不引入 MPV。
> 基线：P10-B 交付 `a456810f865ca33240b4b7b4fcfa7049dcd530dd`；C1 提交 `d2d824e`（本轮 C3 提交之前）。
> 设备：Samsung Galaxy Z Fold6（SM-W9025），Android 15，arm64-v8a。

## 1. 结论摘要

**推荐：继续以 Media3 作为唯一生产播放引擎（方案 A）；Media3 + Kernel 双轨（方案 B）只保留为“签名一致的独立 runtime + 明确授权 + 逐站实测白名单”全部满足后的候选；全量替换为 Kernel（方案 C）在当前条件下 BLOCKED。**

当前阻断不是“代码没写”，而是三道硬条件同时存在：

1. **运行时是外置 APK，必须与宿主签名一致**：`RuntimeModule.verifyPackage` 在包名、版本、元数据之后比较宿主与 runtime APK 的签名；任意一项不符直接 `Invalid runtime signer`。MAZHA 当前 Release 使用 `debug` signingConfig，官方 catalog 的 runtime 包签名属于 FongMi；本轮未取得官方 116 包做签名核对，因此不能把官方包视为可直接配对。
2. **模块元数据与载荷有精确校验**：`runtime.json` 的 `module/packageName/versionCode/versionName/compatibilityId/abi/library/entryClass/javaApi` 必须逐项匹配，并检查 `assets/js/lib/net.js`、`assets/js/lib/spider.js` 与 native 库（STORED）。
3. **授权闸门未接入**：`KernelBridge.kt:153` 对 `mode=on` 直接返回 `on_not_authorized`；`RouteCore.kt:156` 的 `kernelVerified` 为空集合（S5 记录内核轨道 0/48）。这属于产品授权与实测覆盖，不允许用改代码方式绕过。

## 2. 组件与来源清点

| 组件 | 本地位置/版本 | 上游与提交 | 许可证（已核实） |
|---|---|---|---|
| MAZHA 内核源码模块 | `android/kernel`、`android/kernel-quickjs`、`android/kernel-vod`、`android/adapter`；已由 `android/settings.gradle.kts:38-41` include | FongMi/TV `57c74c1a87445b382e1bb388510ca4a72fd64cc4` | **GPL-3.0**（仓库 `LICENSE.md`） |
| QuickJS wrapper（Java/Kotlin） | `android/kernel-quickjs/libs/wrapper-java.jar`（768,688 B） | HarlonWang/quickjs-wrapper `c5f5027aafe754108fcb4af12e183a7633c39e85` | **Apache-2.0**（仓库 `LICENSE`）；jar 内还带 `META-INF/licenses/` 第三方声明 |
| QuickJS C 运行时 | `runtime-release.aar`（1,261,894 B，含 `libquickjs-wrapper.so`） | HarlonWang/quickjs-native `f209a8556bc6e4e87cd0fb8c0932b47c5f3eeae5` | **MIT** |
| 外置 runtime 工程（本地试验） | `ANDMD3/quickjs_runtime_host`（git HEAD 8817622，无 remote）；debug APK 3,618,820 B，versionCode 112 / 1.1.2，arm64-v8a | 基于 FongMi runtime 模块结构 | 随宿主/上游许可证；当前为本地 debug 包，不作为可分发产物 |
| 官方 runtime catalog | `FongMi/Release`（module 分支）HEAD `ca6641c0f9bb61a001f6c11c78debbd94e6403a9`；schema 1 | quickjs **1.1.6 / versionCode 116**，`compatId=fongmi-quickjs-ng-0.17-v13` | 上游发行物；签名方为 FongMi（需实包核对） |

### 2.1 官方 catalog 条目（只读摘录）

- 包名：`com.fongmi.runtime.quickjs`
- compatibilityId：`fongmi-quickjs-ng-0.17-v13`
- versionCode / versionName：**116 / 1.1.6**
- arm64-v8a：size 2,429,061，sha256 `1e53cf0b48870ff6537b1ab20a3701e7bc3fc8ac50ae5a6f45139f3586050c78`
- armeabi-v7a：size 1,949,413，sha256 `9cfd0d511b103dee552a10c578e8095c6bc271551abe380287407ee462ae9d9f`
- 本次只核对了 catalog 元数据，未下载/安装官方 116 包；签名一致性、实机装载结果均未验证。

### 2.2 本机已装 runtime（审计时状态）

- 设备 `dumpsys package com.fongmi.runtime.quickjs`：versionCode 112 / versionName 1.1.2，`DEBUGGABLE`，签名证书摘要前 8 位 `f075bf18`，与当时 MAZHA（debug signing）一致。
- 该状态只说明“签名/元数据链路可在本地 debug 包上配对”，**不**说明授权已通过：`mode=on` 仍被 `KernelBridge` 拒绝，且 `kernelVerified` 为空。
- 本地 `quickjs_runtime_host/runtime/src/main/assets/runtime.json` 的关键字段：versionCode 112、versionName 1.1.2、abi arm64-v8a、library `lib/arm64-v8a/libquickjs-wrapper.so`、sha256 `fee1e7552051135137c0b75539f3dba1074d574987fc6db2ff312413550b7509`、size 1,550,656、entryClass `com.fongmi.quickjs.RuntimeEntry`、javaApi 1、12 个 files（含 net.js/spider.js）。

## 3. MAZHA 侧运行时校验与闸门（代码事实）

- `RuntimeModule.java:40`：`QUICKJS("quickjs", "QuickJS", "libquickjs-wrapper.so")`
- `RuntimeModule.java:79`：compatId = `fongmi-quickjs-ng-0.17-v13`
- `RuntimeModule.java:147`：entryClass = `com.fongmi.quickjs.RuntimeEntry`
- `RuntimeModule.java:186-189`：DexClassLoader 加载 runtime，且要求实现类的 classLoader 必须等于 `PluginLoader`，否则 `Runtime implementation is bundled in the host`
- `RuntimeModule.java:441-448`：metadata 与 Java runtime 字段精确匹配
- `RuntimeModule.java:451-457`：包名/版本/签名校验（宿主与 runtime 签名必须一致）
- `RuntimeModule.java:538-541`：QuickJS 必须存在 `assets/js/lib/net.js`、`assets/js/lib/spider.js`
- `android/app/src/main/kotlin/com/m3catvod/kernel/KernelBridge.kt:138-153`：`setMode` 只接受 off/probe；`on` 返回 `on_not_authorized`（"S8 阶段未授权 on 模式（只允许 off/probe）"）
- `android/adapter/src/main/kotlin/com/m3catvod/adapter/RouteCore.kt:152-156`：`kernelVerified = emptySet()`，注释记录当前 S5 内核轨道 0/48

补充：`android/settings.gradle.kts` 已 include `:kernel`、`:kernel-quickjs`、`:kernel-vod`、`:adapter`（L38-41），说明相关源码在仓库内，但**生产启用受上述 runtime/授权/白名单闸门限制**；本阶段没有扩大其启用面。

## 4. 三方案比较

### 方案 A — 保持 Media3（当前生产默认，推荐）

**做法**：生产播放继续走 Media3 1.9.2（`android/app/build.gradle.kts:89-92`：exoplayer / exoplayer-hls / datasource / common），保留 P10-B 的 B1–B4 纠偏与 P10-C 的 C1 Release 诊断、C2 刷新/严格匹配/预算与 R8 DASH 修复；Kernel 继续停留在 probe/off 与只读审计。

**优点**
- 已验证链路完整：HLS 本地夹具（含 header/cookie）、DASH（内屏/外屏）、刷新 403→200、缺集拒绝换线、预算停止均有真机证据。
- 不依赖外置 runtime APK 的签名/authorization，不扩大 GPL-3.0 分发面与更新面。
- C1 Release 原生诊断（真实 HTTP status + Exo errorCode）已闭环，不会退化为 Source error。

**限制/风险**
- DASH 本地代理仍按 B3 策略降级直链（`dash-proxy-unsupported`），DASH 当前只能验证直连（本地夹具带 header 时直连 Media3 也能带 headers）。
- Kernel/QuickJS 生产能力保持 BLOCKED，站点若只能由 Kernel/JS 能力解析则不在本阶段生产范围。
- 上游 Media3 版本升级需回归 R8/DASH 规则（本轮已补 `org.xmlpull.**` 与 `org.kxml2.**` 保留规则）。

**验收条件**：当前 `flutter test` 全量（2840 passed）与 Release 真机矩阵保持通过；后续任何 Media3 升级重复 C2 回归。

### 方案 B — Media3 主轨 + Kernel 双轨（只在全部前置条件满足后评估）

**做法**：Media3 继续作为默认与兜底；仅在用户明确授权、runtime 签名与元数据匹配、`kernelVerified` 对具体站点 key 有真机证据后，按站点白名单走 Kernel 轨道；失败自动回落 Media3。

**必须满足的前置条件**
1. 提供可安装、非 debug 的 `com.fongmi.runtime.quickjs` 包，其签名与 MAZHA 发布签名一致，且 metadata（versionCode/versionName/compatId/abi/library/entryClass/javaApi）与 catalog/本地代码一致。官方 116 / 1.1.6 包需先取得并核对签名；若签名不同，只能走“MAZHA 自签构建 runtime”的正式供应链方案，不能跳过校验。
2. 将 runtime 的 ABI 覆盖与宿主 APK splits 对齐（Fold6 需要 arm64-v8a；官方 catalog 另有 armeabi-v7a）。
3. 产品授权落地后由负责该闸门的所有者显式放开 `on`（不是修改测试或绕过返回码），并把经真机验证的站点写入 `kernelVerified`；当前为 0/48，不能宣称已可用。
4. 每个白名单站点提供 A/B 真机证据（Media3 vs Kernel）与回退开关；内核轨道不能在未知站点默认启用。
5. 法务/合规确认 GPL-3.0（FongMi/TV）与 Apache-2.0/MIT（wrapper/QuickJS）的分发与源码提供义务；`wrapper-java.jar` 内第三方许可证清单（`META-INF/licenses/`）纳入 SBOM。

**结论**：可作为后续阶段（例如 P10-D 或独立 runtime 供应链任务）的候选，但**不作为 P10-C 的交付承诺**；本轮不启用。

### 方案 C — 未来以 Kernel 全量替换 Media3

**结论**：**BLOCKED**。除方案 B 的签名/授权/白名单/许可证条件外，还需：完整站点兼容性数据库（当前 kernelVerified 0/48）、QuickJS/Spider 全链路生产回归、runtime 分发与升级渠道（catalog、ABI 选择、降级策略）、异常隔离与安全边界、Media3 移除后的回滚方案。当前证据不支持此步；引入 MPV 也不在任务范围内。

## 5. 本次检查未做/未验证事项

- 未下载/安装官方 `runtime-quickjs-1.1.6-arm64-v8a.apk`，未核对官方签名；未把官方包与 MAZHA 配对。
- 未修改 `RuntimeModule.java`、`KernelBridge.kt`、`RouteCore.kt`、`KernelAdapter` 或任何授权/白名单；未开启 `mode=on`。
- 未引入 MPV、未修改播放器主引擎或生产路由默认值。
- 未对 Kernel 轨道做新的真机播放验证；C3 仅为只读审计与三方案结论。

## 6. 证据引用

- 上游源码克隆：本地 `_p10c_upstream/TV`（FongMi/TV）、`_p10c_upstream/quickjs-wrapper`、`_p10c_upstream/quickjs-native`、`_p10c_upstream/catalog.json`（均不入库）。
- 本地 runtime 工程：`ANDMD3/quickjs_runtime_host`（无 remote，不进仓库）。
- 设备信息与包签名：审计期间 `adb shell dumpsys package com.m3catvod` / `com.fongmi.runtime.quickjs`（未把含设备序列号/签名原文的原始输出入库）。
