# MAZHA-P14 统一交互展示层与 Lumora 迁移总报告

- 日期：2026-12-29
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- P14 开工基线：`60d9eab9fbf461a535b59b32f1a8e66cc0ac2aab`（P13-R3 完成）
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 交互层最终验收构建：P14 QA `versionCode 4565`（`--build-number 2565`，arm64-v8a release，19,745,339 字节）；普通发布构建 `versionCode 4566`（`--build-number 2566`）用于后台探针路径复核
- 交互层证据：`docs/evidence/p14/`

> 本文档随 P14-A–J 推进更新。当前已完成的阶段为 **P14-A：Guard / Spider 统一交互展示层**、**P14-B：Lumora 上游源码与许可证审计**、**P14-C：Discover 首页**、**P14-D：统一详情页**、**P14-E：搜索页**、**P14-F：元数据与发现候选**、**P14-G：Fold 内/外屏自适应**、**P14-H：MaterialGlass 播放器原型**、**P14-I：全局共享控件语义与字号统一** 与 **P14-J：最终回归与交付**（见 [`MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md`](MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md)、[`MAZHA_P14C_DISCOVER_MIGRATION.md`](MAZHA_P14C_DISCOVER_MIGRATION.md)、[`MAZHA_P14D_DETAIL_MIGRATION.md`](MAZHA_P14D_DETAIL_MIGRATION.md)、[`MAZHA_P14E_SEARCH_MIGRATION.md`](MAZHA_P14E_SEARCH_MIGRATION.md)、[`MAZHA_P14F_METADATA_MIGRATION.md`](MAZHA_P14F_METADATA_MIGRATION.md)、[`MAZHA_P14G_ADAPTIVE_MIGRATION.md`](MAZHA_P14G_ADAPTIVE_MIGRATION.md)、[`MAZHA_P14H_MATERIAL_GLASS_PROTOTYPE.md`](MAZHA_P14H_MATERIAL_GLASS_PROTOTYPE.md)、[`MAZHA_P14I_GLOBAL_UI_UNIFICATION.md`](MAZHA_P14I_GLOBAL_UI_UNIFICATION.md) 与 [`MAZHA_P14J_FINAL_REGRESSION.md`](MAZHA_P14J_FINAL_REGRESSION.md)）。

## 1. P14-A 结论

**P14-A：PASS（限定在做偶哥哥 Guard 夸克加速/登录二维码 + FongMi `host.dialog` 表单；其它 Guard Provider 解析器与真实 JS `host.dialog` 源尚属未测试/后续扩展）。**

| 验收项 | 结论 | 依据摘要 |
|---|---|---|
| 复现 Guard 原生二维码违和 | PASS | QA 触发真实 Guard `nQ()` 取码；真机截到原生 175dp 白框二维码 + 系统 Toast，随后被 `AppWindowGuard` 误判重建；见 P14-A 调查记录与 2560 日志 |
| Guard 二维码由 MAZHA 统一 Flutter 面板展示 | PASS | 2562/2565：桥解码 269 字节原始夸克二维码 → `站源验证` 卡片；无原生白框、无系统 Toast；语义区分「站源自己的验证」与 MAZHA 官方网盘账号授权 |
| 保持 Guard 原协议与生命周期 | PASS | 原生 `AlertDialog` 对象保留，仅通过 `updateViewLayout` 隐藏；关闭仍调用 Guard `J.SN.dismiss()`，扫码完成由 Guard 自己关窗并触发 `closed` |
| 加速 / 登录双模式 | PASS | 2562 修复 QA 凭据前置后真机显示「使用夸克 APP 再扫一次，为当前站源加速。」且日志 `mode=accelerate`；2560/2561 为 `mode=login` |
| 首次与重复 Guard Toast 抑制 | PASS | `GuardToastRouter` 拦截夸克二维码提示；`stopShowingToast()` 停止 7s 重发；2560/2562 设备日志均见 `P14 guard toast suppressed` / `P14 guard toast loop stopped`，最终截屏无 Toast |
| 避免 `AppWindowGuard` 重建宿主 | PASS | 接管期间 `enterOwnedWindow()`，窗口消失 `exitOwnedWindow()`；2560–2565 相关时段无 `APP WINDOW GUARD recreate` |
| FongMi `host.dialog` 迁入统一 Flutter 面板 | PASS | 真实 `SpiderHostService` 会话经 `SpiderHostUi` → `CatVodBridge` → `SpiderInteractionController` → `SpiderInteractionPanel`；2565 真机完成展示、字段输入、单选/多选、校验刷新、完成、头部关闭取消、外屏紧凑布局 |
| 后台探针不再弹出交互 | PASS（Guard 直接路径；2566 正式构建复核，详见 §6.4） | `probeSites` 跳过 `*Guard` 的 `playerContent`；正式构建 49 站深探中 46 次 Guard player 跳过、0 Guard 弹窗/0 重建。`PROBE_HEADLESS` 对话框拒绝路径本轮未被探针命中 |
| 草稿保持 | PASS | 站源二维码抢占或 `refreshed` 后保留输入；widget 测试与 2565 真机均验证 `p14tokenA` 未丢失 |
| 自适应 | PASS | Fold6 展开内屏 1856×2160（707.0×822.9dp）与设备折叠态外屏 968×2376（368.8×905.1dp，`cmd device_state state 0`，非物理合盖）均完整显示；低高度 823×400 widget 用例通过 |
| P9 保护 | PASS | 相对 P13-R3 最终快照 27/27 SHA-256 一致；未暂存/提交任何 P9 文件 |
| 自动化 | PASS | P14 定向 `flutter analyze` 无问题；全量 `flutter analyze lib --no-pub` 共 366 条既有 info/warning、0 error；P14 测试 14/14 通过 |
| 其它 Guard Provider（UC/百度等）二维码接管 | NOT TESTED | `GuardInteractionBridge` 当前仅识别 `https://b.quark.cn/apps/...&ssb=weblogin` 的夸克二维码；其它 Guard Provider 需补充 resolver 与真机样本 |
| 真实 JS 源触发 `host.dialog` | NOT TESTED（本轮） | P14-A 使用真实 `SpiderHostService.dialog` 夹具；P13-R2 曾用真实 QuickJS 单文件源验证 `/host.dialog`，但本轮 Flutter 展示路径尚未重放该源 |

## 2. 根因与设计

### 2.1 为什么原生 Guard 二维码违和

- Guard `J.OB(String)` 直接用 175dp `ImageView` 构建透明无标题 `AlertDialog`，并用 `InitOrigin.show()` 发系统 Toast；原生窗口没有标题、来源说明、品牌样式或取消动作。
- 该 Dialog 由 `InitOrigin.getActivity()` 通过 `ActivityThread` 取出真实 Activity 创建，绕过 `Runtime.setActivity(null)`；`WindowManagerGlobal.mViews` 因此出现类型 2 的额外窗口。
- 宿主 `AppWindowGuard` 在连续 3 tick 检测到额外窗口后调用 `activity.recreate()`（实测约 2.4–3.6s），二维码被误杀。
- `initOrigin.show()` 先发一次 `Toast`，再启动 7s 重发循环；`stopShowingToast()` 只能停掉循环，不能阻止首次 Toast。
- P14 排查还发现更严重的触发源：后台 `probeSites` 自动探测线程直接调用站源 `playerContent`，未注入 Guard 会话，也不会被 `Runtime.setActivity(null)` 拦截，因而后台探测会自己弹出 Guard 二维码。P14 已根除该路径。

### 2.2 架构分层

```
Guard 原生窗口                         FongMi SpiderHost 会话
WindowManagerGlobal.mViews             SpiderHostService → SpiderHostUi
        │                                         │
    GuardInteractionBridge                 CatVodBridge 事件
    (ZXing 解码 + 隐藏原窗口)               (snapshot JSON)
        │                                         │
        └──────────── CatVodBridge ───────────────┘
                        │  native→Dart MethodChannel
                CatVodApi 统一入站分发
                        │
     SiteInteractionController / SpiderInteractionController
                        │
                 SiteInteractionHost（单一 modal 路由）
                        │
        SiteInteractionPanel（Guard 二维码服务）
        SpiderInteractionPanel（host.dialog 表单）
```

- **统一展示层**只统一外观、可达性与路由；Guard 二维码和 Spider dialog 的会话状态、关闭回调、扫码轮询/超时各自由原实现负责。
- 站点二维码与 Spider dialog 同时存在时，**站源验证（Guard QR）优先**，关闭后恢复 Spider 表单并保留草稿。
- Flutter 尚未就绪或事件投递失败时，`SpiderHostUi` 保留原有原生 `AlertDialog` fallback，不丢会话。

### 2.3 Guard 接管细节

- `GuardInteractionBridge`：主线程 250ms 轮询 `WindowManagerGlobal.mViews`，仅接管 `LayoutParams.type == TYPE_APPLICATION` 且能解码出夸克 `ssb=weblogin` 二维码的窗口；ZXing `MultiFormatReader` + `HybridBinarizer` + `TRY_HARDER`。
- 接管后 `AppWindowGuard.enterOwnedWindow()`，反射 `InitOrigin.stopShowingToast()`，随后把原生窗口改为 1×1、移出屏幕、透明、不可聚焦/不可触摸并去掉 dim；**保留 Dialog 对象**，不 remove/dismiss，Guard 的 `OnDismiss` 和扫码线程继续工作。
- 事件字段：`type=shown|closed`、`id=guard-...`、`source=guard`、`provider=quark`、`siteKey`、`siteName`、`mode=accelerate|login`、`qrData`。日志只记录 `qrLen`，不打印二维码内容/Cookie。
- 取消：Flutter 调 `dismissGuardInteraction(provider)` → `CatVodEngine.dismissGuardQr` 反射 `J.SN.dismiss()`，走 Guard 原生 dismiss；扫码成功由 Guard 自己关窗，观察器发 `closed`。
- Toast：`GuardToastRouter extends Handler` 替换 `InitOrigin.SN`；只吞含「夸克」+「Doh或DNS」+（「再扫一次」或「扫码登录」）的提示，其它 Guard Toast 原样交给 `super.dispatchMessage`。

### 2.4 SpiderHost 托管细节

- `SpiderHostUi` 新增 `hosted` map（id → session）。`CatVodBridge.presentationReady=true` 时 `presentOnMain` 将 `session.snapshot()` 以 `spiderDialogEvent(action=shown)` 发到 Dart 并登记 hosted，不再创建原生 AlertDialog；未就绪/发送失败则走原原生渲染。
- `refresh` 优先发 `refreshed` 快照；`dismiss`/`release` 发 `dismissed`；120s 超时、`isFinished`、`isBusy`、非法值校验仍由 `SpiderDialogSession` 负责。
- 回传：`submitSpiderDialog(id, buttonId, values)` → `SpiderHostUi.submitFromFlutter` → `session.submit(buttonId, values)`；`dismissSpiderDialog(id)` → `session.dismissByUser()`。只允许已知字段名；未知键、缺失/非法字段的失败由 session 的 fail/refresh 契约处理。
- 所有事件在 Flutter 侧统一进入 `SpiderInteractionController`，控制器维护 active/queue、draft、busy 与错误；面板仅负责渲染与本地值，不自行终止协议。

## 3. 文件清单（P14-A）

### Android

- `M3CatVod/android/app/src/main/kotlin/com/m3catvod/GuardInteractionBridge.kt`（新增）
- `M3CatVod/android/app/src/main/kotlin/com/m3catvod/AppWindowGuard.kt`（`ownedWindowCount()`）
- `M3CatVod/android/app/src/main/kotlin/com/m3catvod/CatVodBridge.kt`（Guard 事件、Spider 事件/提交/取消、`presentationReady`、QA 方法）
- `M3CatVod/android/app/src/main/kotlin/com/m3catvod/SpiderHostUi.kt`（hosted Flutter 路径 + 原生 fallback）
- `M3CatVod/android/catvod/src/main/java/com/m3catvod/catvod/GuardToastRouter.java`（新增）
- `M3CatVod/android/catvod/src/main/java/com/m3catvod/catvod/CatVodEngine.java`（Guard 交互信息/关闭/Toast 停止、QA 夹具、后台探针 headless 与 Guard 跳过）

### Flutter

- `M3CatVod/lib/ui/interaction/site_interaction_controller.dart`（新增）
- `M3CatVod/lib/ui/interaction/site_interaction_host.dart`（新增，Guard QR 面板 + 路由宿主）
- `M3CatVod/lib/ui/interaction/spider_interaction_controller.dart`（新增，Spider dialog 模型/队列/草稿/提交）
- `M3CatVod/lib/ui/interaction/spider_interaction_panel.dart`（新增，表单/二维码/图片/输入控件/操作栏）
- `M3CatVod/lib/catvod/catvod_api.dart`（统一原生→Dart 分发与 submit/dismiss/QA 方法）
- `M3CatVod/lib/app.dart`（全局宿主接线）
- `M3CatVod/lib/main.dart`（控制器注册、`setPresentationReady`、QA 钩子、QA 关闭 autoProbe）
- `M3CatVod/lib/ui/input.dart`（`SecretTextFormField` 支持 `enabled`）

### 测试与证据

- `M3CatVod/test/p14_site_interaction_test.dart`（6 项）
- `M3CatVod/test/p14_spider_interaction_test.dart`（8 项）
- `M3CatVod/docs/evidence/p14/`（真机截图、UI XML、日志、构建/分析日志）

### 未触碰的 P9 文件

P9 27 个保护文件相对 P13-R3 最终快照全部一致（校验记录见 `docs/evidence/p14/p9_protected_sha256_check.txt`）。工作区中 P9 WIP（`MainActivity.kt`、`build.gradle.kts`、`lib/ui/player/**` 等）保持原样，未进入本阶段提交。

## 4. QA 夹具（仅验收构建）

`M3_P14_QA=true`、`M3_P14_QA_SCENARIO=spider|guard`、`M3_P14_QA_MODE=login|accelerate` 为编译期 `dart-define`；正式发布构建不含这些 define，不会触发 40s 自动方案。

- Guard 夹具：`CatVodEngine.qaTriggerGuardQr(site, mode)` 反射真实 Guard `J`；`login` 清空内存 `W/ee`，`accelerate` 写入 `panCookies["quark"]`；只清 Guard 内存会话，不改 `PanAccountStore`/持久化凭据。
- Spider 夹具：`CatVodEngine.qaTriggerSpiderDialog()` 通过真实 `SpiderHostService.dialog` 打开含二维码、文本、必填框、单选、多选、备注、复制/校验/完成的表单。
  - 校验按钮回调返回 JSON 补丁：更新消息并把 `校验` 保持可见；完成按钮回调返回 `{}` 并关闭（因此 `done ok=true`）。
  - 首轮 2564 曾因夹具返回 `""` 导致 `SpiderHostException`（`CALLBACK_INVALID`）；2565 改为 `"{}"` 后通过。此问题仅存在于夹具，不属于 Flutter/会话桥。
- QA 构建同时关闭 `setAutoProbeEnabled(false)`，避免自动探针与测试窗口抢焦点。正式构建保留自动探针，用于验证 §6.4 的 headless 修复。

## 5. 自动化验证

| 项目 | 命令 | 结果 |
|---|---|---|
| P14 定向静态分析 | `flutter analyze lib\ui\interaction lib\main.dart lib\catvod\catvod_api.dart lib\ui\input.dart --no-pub` | PASS，`No issues found!` |
| P14 测试 | `flutter test test\p14_site_interaction_test.dart test\p14_spider_interaction_test.dart --no-pub` | PASS，14/14（Guard 6 + Spider 8） |
| 全量静态分析 | `flutter analyze lib --no-pub` | PASS（0 error）；366 条 info/warning 为既有代码存量，日志见 `docs/evidence/p14/p14_analyze_full.log` |
| Release 编译 | `flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2565 --dart-define=M3_P14_QA=true --dart-define=M3_P14_QA_SCENARIO=spider --no-pub` | PASS，Gradle 228.1s，arm64-v8a 19,745,339B，versionCode 4565 |

- P14 测试覆盖：控制器 shown/closed/刷新与 busy 生命周期、错误保留、草稿跨 QR 抢占、单/多选与文本回传、Toast/DoH 文案、站源与官方授权区分、读屏不泄露二维码 token、低高度无溢出、窄屏与路由恢复。
- 静态分析：`grep -i '\berror\b' p14_analyze_full.log` 无命中。

## 6. 真机验收

### 6.1 环境

- Samsung Galaxy Z Fold6（`SM-W9025`），Android 15；USB 序列号 `RFCX61NMQQM`。
- 内屏 1856×2160 px，420dpi，707.0×822.9dp，展开态；折叠态外屏 968×2376 px，368.8×905.1dp（通过 `cmd device_state state 0` 切换，非物理合盖）。
- 采集时间：2026-12-28 18:45–19:16（设备本地时间）；采样时未读取刷新率，报告不声称刷新率实测。
- 截图由设备端 `screencap -p -d <display-handle>` 生成：内屏 `4630946165277524611`，外屏 `4630947194243491972`。`adb exec-out screencap` 的多显示器警告会污染 PNG，未用于证据。

### 6.2 Guard 加速二维码（build 2562）

- 设备日志（`p14_guard_2562_excerpt.log`）：
  - `18:45:26.740 I/flutter: P14 QA quark credential ready=true`
  - `18:45:26.742 I/M3CatVod: P14 guard toast router installed`
  - `18:45:27.040: P14 guard toast suppressed`
  - `18:45:27.138: P14 guard toast loop stopped`
  - `18:45:27.138: P14 guard interaction shown id=guard-103495656 provider=quark mode=accelerate siteKey=玩偶 qrLen=269`
  - 点击关闭后 `18:46:02.727 P14 guard QR dismissed provider=quark`；`18:46:02.965 P14 guard interaction closed id=guard-103495656`
- 截图 `p14_2562_accel.png`：内屏 1856×2160，暗化首页上显示「站源验证」/「玩偶哥哥 | 4K弹幕 · 夸克网盘」/二维码/「使用夸克 APP 再扫一次，为当前站源加速。」/「这是站源自己的验证，不是 MAZHA 的网盘账号授权。」/「扫码无反应时，可在设置里检查 DoH 或 DNS。」/关闭按钮；无原生白框和 Toast。
- 点击关闭后 `p14_2562_closed.png` 回到首页；该时段无 `APP WINDOW GUARD recreate`。
- 二维码载荷长度 269（日志 `qrLen=269`，与 2559 原生阶段独立 ZXing 解码结果一致）；原生阶段解码确认开头为 `https://b.quark.cn/apps/DuJrlezmS/routes/EATJRLSvv?...` 且含 `ssb=weblogin`。Flutter 面板由桥解出的原始 `qrData` 经 `QrCodeView` 重绘，未替换载荷。

### 6.3 Spider dialog（build 2564 首验、2565 终验）

- 2565 运行参数：`M3_P14_QA=true`、`M3_P14_QA_SCENARIO=spider`；pid 31029。
- 日志（`p14_2565.log`）：
  - `19:13:51.237 P14 QA spider dialog requested`
  - `19:13:51.239 P14 spider dialog event action=shown id=5bea344f8f27-510549b`
  - `19:13:51.240 I/flutter: P14 QA spider dialog trigger ok=true`
  - 输入 Token=`p14tokenA`、清晰度=标清、标签=A/B/C；点击校验后 `19:14:04.629/630 action=refreshed id=5bea344f8f27-510549b`
  - 点击完成后 `19:14:13.211 P14 QA spider dialog done ok=true`；`19:14:13.213 action=dismissed id=5bea344f8f27-510549b`
- 截图序列：`p14_2565_panel.png`（初始表单 + QR）→ `p14_2565_filled.png`（填写后，底部复制/校验/完成可见）→ `p14_2565_verified.png`（刷新后的成功消息，草稿保留）→ `p14_2565_done.png`（回首页）。对应 UI XML `p14_2564_ui*.xml` 证明标签、输入与按钮语义。
- 取消：头部 X 关闭触发 `19:15:12.525 done ok=true` + `19:15:12.545 dismissed`（`p14_2565_cancel.png`、`p14_2565_cancel.log`）。
- 首轮 2564 已复现字段输入、单选/多选、刷新和 2 次 `refreshed`，但完成后 `done ok=false error=SpiderHostException`，原因是 QA 夹具回调返回空串；2565 修正为 `"{}"` 后 `done ok=true`（详见 §4）。
- 过程中未出现 Guard 抢占或 `APP WINDOW GUARD recreate`；输入、校验结果与原生 session 生命周期一致。

### 6.4 后台探针不再弹窗（正式构建 build 2566）

- 普通发布构建（无任何 `M3_P14_QA` define），`versionCode 4566`，`BUILD_EXIT=0`，Gradle 234.9s；安装到 Fold6 展开态并冷启动。
- 自动探针完整跑完：`PROBE_SUMMARY tested=49 pass=31 partial=9 blocked=1 fail=8 ... records=343 expected=343 elapsed_ms=138568`，`PROBE_CONSISTENCY records=343 expected=343 ok=true`，`probe done, tested=49`（`p14_2566_probe_excerpt.log`）。
- 46 个 Guard 站源的 player 阶段日志均为 `status:"NOT_TESTED"` + `note:"Guard 站源播放会触发扫码/加速，后台自检跳过 playerContent"`；整个探针窗口内 `P14 guard interaction shown` 计数 0、`APP WINDOW GUARD recreate` 计数 0、`PROBE dialog suppressed` 计数 0（本轮 49 个探针站点没有触发非 Guard 的宿主 dialog，因此 `PROBE_HEADLESS` 防护未被实际走中；已验证的是 Guard 跳过的直接根因修复）。
- `p14_2566_after.png`（内屏 1856×2160，19:25）显示 MAZHA 首页无任何二维码/对话框/Toast 残留；没有发生宿主重建。
- 残留：其它普通站源后台 `host.dialog` 的 `PROBE_HEADLESS` 拒绝路径尚无设备日志命中，建议后续构造真实探针 dialog 样本补测。

### 6.5 外屏 / 折叠态（build 2565）

- `cmd device_state state 0` 后 `wm size` 为 968×2376（≈368.8×905.1dp，420dpi）；`screencap -p -d 4630947194243491972` 得 `p14_2565_outer.png`（968×2376）。
- 面板自动变为紧凑底部面板：标题、说明、二维码、字段、备注、复制/校验/完成全部可见且无溢出；截图见 `p14_2565_outer.png` 与 `p14_2565_outer.xml`。
- 日志 pid 1417：`19:15:25.708 P14 spider presentation ready=true`；`19:16:05.701 P14 QA spider dialog requested`；`19:16:05.704 shown id=5c098307b711-2dd1d20`；点击关闭 `19:16:25.724 done ok=true`、`19:16:25.728 dismissed`。随后 `cmd device_state state 3` 恢复展开态。
- 限制：这是系统折叠状态切换驱动的真实外屏面板，不是人工物理合盖；未测外屏软键盘输入与 200% 字号。

## 7. 八维 UI 评分（P14-A）

依据 `MAZHA_UI_REVIEW_CHECKLIST.md`：

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 单一「站源验证/站源请求」任务，主说明与关闭动作明确 |
| 信息层级 | 2/2 | 标题/来源 → 二维码或说明 → 字段/状态 → 操作栏顺序固定 |
| 组件语义 | 2/2 | QR 用语义图片容器；选择项用 Choice/Filter chip；提交用 ExpressiveButton；关闭为统一 IconButton；非破坏性动作无额外确认 |
| Token 纪律 | 2/2 | 新文件无字面色、无裸 `Duration`/`BorderRadius`/`fontSize`；使用 `ColorScheme`、`ExpressiveTokens`、`AppShape`、`AppTextStyle` |
| 自适应 | 2/2 | 内屏 707dp、外屏 368dp 真机与 823×400 低高度 widget 用例；`LayoutBuilder` 依据可用尺寸，不使用 displayId/机型 |
| 状态与反馈 | 2/2 | shown/refreshed/dismissed、提交 busy、关闭 busy、错误就近显示、复制反馈、草稿保持、禁用按钮 |
| 无障碍 | 1/2 | 控件 ≥48dp、QR/关闭/按钮语义存在、token 不进入读屏；但 200% 字号、明暗对比度、焦点顺序未实测，共享 `ExpressiveButton` 语义存在标签重复（如「校验\n校验」） |
| Expressive 克制 | 2/2 | 低饱和表面 + 单一主按钮 + 轻量 Fade 转场；无不必要动效或装饰性循环 |
| **合计** | **15/16** | 无 0 分项 |

## 8. 已知问题与未测项（P14-A 范围内）

1. **其它 Guard Provider**：只解析夸克二维码（`https://b.quark.cn/apps/...&ssb=weblogin`）；UC/百度等 Guard 原生二维码不会自动被当前桥接管，会继续走各自原生 UI，需后续 resolver 和样本。
2. **真实 JS `host.dialog` 源**：P14-A 用真实 `SpiderHostService.dialog` 夹具验证全链路；P13-R2 的真实 QuickJS 源本轮未重放，列入回归待办。
3. **Spider 输入类型**：真机验证了 text、select、multiselect、textarea；phone/number/password、图片 data URI 与 `copyable` 仅由 widget 测试或静态实现覆盖，无真机证据。
4. **系统返回键与手势返回**：`PopScope(canPop:false)` 已实现并会调用控制器关闭；本轮仅用头部 X/完成按钮触发，未单独做系统返回键真机验证。
5. **无障碍**：200% 字号、对比度实测、读屏完整朗读流程未覆盖；共享 `ExpressiveButton` 重复朗读标签的问题已由 P14-I 在组件层统一修复，但真机 TalkBack 全流程尚未验收。
6. **真机刷新率/帧率**：未采集，所有结论不声称动效刷新率实测。
7. **QA 钩子**：仅编译期 define 生效，但相关 Java/Kotlin/Dart 方法仍编入普通 release APK；后续可在发布收敛时移除或保持为测试接口，不应被运行时远程触发。

## 9. 后续阶段路线（P14-B–J）

- **P14-B**：完成。Lumora 上游源码与许可证审计、采用边界与依赖清单见 [`MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md`](MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md)；审计证据在 `docs/evidence/p14/p14b_upstream_audit.txt`。
- **P14-C**：完成。Discover 范围筛选、就地 TMDB 搜索、候选网格与状态反馈见 [`MAZHA_P14C_DISCOVER_MIGRATION.md`](MAZHA_P14C_DISCOVER_MIGRATION.md)；源码提交 `9eeb25203c156d305a8a876d4662d21f47af4ebd`，证据索引见 `docs/evidence/p14/README.md`。
- **P14-D**：完成。统一详情页的片源/线路独立切换区、首屏动作层级、单源/多源与线路状态、内外屏验收见 [`MAZHA_P14D_DETAIL_MIGRATION.md`](MAZHA_P14D_DETAIL_MIGRATION.md)；源码提交 `5e782ec7ae969c52ec3571045df3af165cd3a5c6`，证据索引见 `docs/evidence/p14/README.md`。
- **P14-E**：完成。搜索页的 400ms 防抖与取消、历史持久化、范围/来源筛选恢复、加载/空/错状态与窄/宽窗口验收见 [`MAZHA_P14E_SEARCH_MIGRATION.md`](MAZHA_P14E_SEARCH_MIGRATION.md)；源码提交 `20f0cc316b2b83727867c198fc12d1d72a812cb6`，证据索引见 `docs/evidence/p14/README.md`。
- **P14-F**：完成。语言/地区感知的 TMDB 检索与缓存、候选贝叶斯/新近度/热度稳定排序与去重、稳定加载更多与失败重试、我的页地区设置见 [`MAZHA_P14F_METADATA_MIGRATION.md`](MAZHA_P14F_METADATA_MIGRATION.md)；源码提交 `f54f697a507056753e13aee6a435dc586ef90f46`，证据索引见 `docs/evidence/p14/README.md`。
- **P14-G**：完成。搜索页紧凑窗口与 IME 抬升、ImmersiveHero 短高度收缩、ChoiceMenu 旋转锚点跟随，以及 Fold6 内/外屏横竖与键盘态验收见 [`MAZHA_P14G_ADAPTIVE_MIGRATION.md`](MAZHA_P14G_ADAPTIVE_MIGRATION.md)；源码提交 `61352539509e660d486c53e8329844c0c492552c`，证据索引见 `docs/evidence/p14/README.md`。
- **P14-H**：完成。独立、可回退的 MaterialGlass 播放器原型（仅顶/底两块玻璃、tinted 可读表面、实色回退、减少动效与合成场景 120Hz 采样）及采用边界见 [`MAZHA_P14H_MATERIAL_GLASS_PROTOTYPE.md`](MAZHA_P14H_MATERIAL_GLASS_PROTOTYPE.md)；源码提交 `bd7aa266cc71c0ea62c0a50f8bba21b22d7cd75d`，证据索引见 `docs/evidence/p14/README.md`。
- **P14-I**：完成。共享 `ExpressiveButton`、旧 `ExpressiveIconButton`、`ExpressiveChip`、`ExpressiveStatusPill` 与 `ExpressiveConnectedGroup` 统一为单一语义节点，支持大字号 2 行/最小高度与键盘焦点环；P14-H 原型与站点交互宿主改走 `showExpressiveSheet`/`ExpressiveSpringProfile.reduceMotionOf`。新增测试 11/11、聚焦回归 298/298、build 2576（versionCode 4576）、Fold6 100%/200% 字号验证，全量测试 34 个 JS 运行时失败（Windows 缺 `quickjs_c_bridge.dll`）已如实记录；详见 [`MAZHA_P14I_GLOBAL_UI_UNIFICATION.md`](MAZHA_P14I_GLOBAL_UI_UNIFICATION.md)，源码提交 `a9cdc28e7806c764162ec2123cd68b1b4c87b5f8`，证据索引见 `docs/evidence/p14/README.md`。
- **P14-J**：完成。最终聚焦回归 58 文件 636/636（P14 11 + P13 8 + P9 18 + 普通源/聚合 15 + 守卫/Expressive 6），全量测试 `+3140 ~9 -34`（34 个失败全部为 Windows 缺 `quickjs_c_bridge.dll` 的 5 个 JS 运行时测试文件），全量 `flutter analyze lib --no-pub` 367 条存量 warning/info、0 error；build 2577（versionCode 4577，19,786,427 bytes，SHA-256 `3530f304…74f329c`），Fold6 内屏 1856×2160/420dpi 与折叠态外屏 968×2376 smoke（首页/搜索/详情/直链源播放 00:20→00:39/发现/我的），logcat 65,204 行 0 error/0 FATAL/0 overflow；无源码改动，P9 27 文件 27/0；详见 [`MAZHA_P14J_FINAL_REGRESSION.md`](MAZHA_P14J_FINAL_REGRESSION.md)，证据索引见 `docs/evidence/p14/README.md`。

每个阶段完成时按项目要求执行自动化、静态分析、真机验收、报告、显式文件提交、推送与三方核对。

## 10. 提交与同步记录

- P14-A 代码提交：`39f1b4e036bc3dd62932a57a1d7eda25ad33becc` — `feat(p14-a): unify Guard QR and Spider dialog presentation`，显式暂存 16 个源/测试文件（含新 `GuardInteractionBridge.kt`、`GuardToastRouter.java` 与 `lib/ui/interaction/*`），未包含任何 P9 文件。
- 推送：源码提交已推送；随后文档/证据提交 `1e23c5dc18bf69583324dd4cb427c00892db3e4d` — `docs(p14-a): add interaction migration report and device evidence`，显式暂存本报告、`docs/evidence/p14/` 下的 31 个文档/证据文件（日志以 `git add -f` 加入），并推送 `origin/main`。
- 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `1e23c5dc18bf69583324dd4cb427c00892db3e4d`（仓库 `https://github.com/zuopie2024/MAZHA.git`，分支 `main`）。
- 自动化：P14 两组测试 14/14 通过（`p14_tests_final.log`）；Dart 格式 10 文件 0 改动；全量 analyze 0 error（366 条存量 info/warning）。真机证据与构建日志见 `docs/evidence/p14/`；证据索引 `docs/evidence/p14/README.md`。
- 文档/证据同步：P9 27 文件在提交前后及推送后保持 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check.txt`）。
- P14-C 源码提交：`9eeb25203c156d305a8a876d4662d21f47af4ebd` — `feat(p14-c): migrate Discover filtering, inline search and candidates`，显式暂存 6 个源/测试文件（`tmdb_client.dart`、`tmdb_providers.dart`、`discover_explorer.dart`、`discover_view.dart`、`discover_strings.dart`、`p14_discover_test.dart`），未包含任何 P9 文件。
- P14-C 文档/证据提交 `847a95c4359801df3afdb9bdccc3da4a3f584222` — `docs(p14-c): add Discover migration report and device evidence`，显式暂存 25 个文档/证据文件（25 files，日志用 `git add -f`），随后推送 `origin/main`（`4855666..847a95c`）。
- P14-C 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `847a95c4359801df3afdb9bdccc3da4a3f584222`（仓库 `https://github.com/zuopie2024/MAZHA.git`，分支 `main`）；P9 27 文件 `27 MATCH / 0 DIFF`。记录见 `docs/evidence/p14/p14c_sync.txt`。
- P14-C 自动化与真机：发现页测试 16/16、相关回归 43/43；全量 analyze 366 条存量 warning/info、0 error；build 2569 arm64 release 19,761,911 bytes；Fold6 内屏 707.0×822.9dp / 外屏 368.8×905.1dp 验收；证据见 `docs/evidence/p14/README.md`。
- P14-D 源码提交：`5e782ec7ae969c52ec3571045df3af165cd3a5c6` — `feat(p14-d): separate detail source and line switching from primary actions`，显式暂存 4 个源/测试文件（新增 `detail_version_bar.dart`、`p14_detail_test.dart`，修改 `unified_detail_view.dart`、`detail_strings.dart`），未包含任何 P9 文件。
- P14-D 自动化与真机：详情测试 7/7、详情相关回归 57/57、相邻测试 21/21；定向 analyze 24 条存量 issue、全量 366 条存量 info/warning、均为 0 error；build 2570 arm64 release 19,764,207 bytes（versionCode 4570）；Fold6 内屏 707.0×822.9dp / 外屏 368.8×905.1dp 完成片源/线路与查看集数真机验收；P9 27 文件 `27 MATCH / 0 DIFF`。详见 `MAZHA_P14D_DETAIL_MIGRATION.md` 与 `docs/evidence/p14/`。
- P14-D 文档/证据提交：`974c6ab5a057b5aa4cd0800f560c3b67ecd41c8c` — `docs(p14-d): add detail migration report and device evidence`，显式暂存 27 个文档/证据文件（日志用 `git add -f`），推送 `origin/main`（`9c06f4c..974c6ab`）。
- P14-D 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `974c6ab5a057b5aa4cd0800f560c3b67ecd41c8c`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14d_after_push.txt`）；记录见 `docs/evidence/p14/p14d_sync.txt`。
- P14-E 源码提交：`20f0cc316b2b83727867c198fc12d1d72a812cb6` — `feat(p14-e): add search filters, state restore and accessible results`，显式暂存 4 个源/测试文件（新增 `search_filters.dart`、`p14_search_test.dart`，修改 `search_view.dart`、`search_strings.dart`），未包含任何 P9 文件。
- P14-E 自动化与真机：搜索测试 7/7、相关回归 81/81；定向 analyze 1 条既有 info、全量 366 条存量 info/warning、均为 0 error；build 2571 arm64 release 19,772,599 bytes（versionCode 4571）；Fold6 内屏 707.0×822.9dp / 外屏 368.8×905.1dp 完成防抖、历史、筛选、空态与详情返回验证；P9 27 文件 `27 MATCH / 0 DIFF`。详见 `MAZHA_P14E_SEARCH_MIGRATION.md` 与 `docs/evidence/p14/`。
- P14-E 文档/证据提交：`a4747d69d41e547df3a0f48499a1b37b220cbf5f` — `docs(p14-e): add search migration report and device evidence`，显式暂存 44 个文档/证据文件（日志用 `git add -f`），推送 `origin/main`（`855e6ee..a4747d6`）。
- P14-E 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `a4747d69d41e547df3a0f48499a1b37b220cbf5f`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14e_after_push.txt`）；记录见 `docs/evidence/p14/p14e_sync.txt`。
- P14-F 源码提交：`f54f697a507056753e13aee6a435dc586ef90f46` — `feat(p14-f): add region-aware metadata ranking and candidate pagination`，显式暂存 13 个源/测试文件（新增 `tmdb_ranking.dart`、`discover_candidates.dart`、`p14_metadata_test.dart`、`p14_discover_candidates_test.dart`、`p14_region_setting_test.dart`，修改 l10n、TMDB 数据/客户端/provider、Discover/Mine 与既有发现页测试），未包含任何 P9/P10 文件。
- P14-F 自动化与真机：新增测试 19 条；P14-F + 本地化 + 发现页组合 62/62、相关回归 157 通过/5 跳过；定向 analyze 23 条既有 issue、全量 366 条存量 info/warning、均 0 error；build 2572 arm64 release 19,782,611 bytes（versionCode 4572）；Fold6 内屏 707.0×822.9dp / 外屏 368.8×905.1dp 验证发现候选加载更多、语言/地区切换与我的页地区设置；P9 27 文件 `27 MATCH / 0 DIFF`。详见 `MAZHA_P14F_METADATA_MIGRATION.md` 与 `docs/evidence/p14/`。
- P14-F 文档/证据提交：`e1be3c4836570d09bae2e3cd4d8cb8097bb0f57b` — `docs(p14-f): add metadata migration report and device evidence`，显式暂存 45 个文档/证据文件（日志用 `git add -f`），推送 `origin/main`（`d94cbb5..e1be3c4`）。
- P14-F 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `e1be3c4836570d09bae2e3cd4d8cb8097bb0f57b`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14f_after_push.txt`）；记录见 `docs/evidence/p14/p14f_sync.txt`。
- P14-G 源码提交：`61352539509e660d486c53e8329844c0c492552c` — `feat(p14-g): adapt search hero and menus to compact windows`，显式暂存 4 个源/测试文件（修改 `search_view.dart`、`immersive_hero.dart`、`choice_menu.dart`，新增 `p14_g_adaptive_test.dart`），未包含任何 P9/P10 文件。
- P14-G 自动化与真机：新增测试 12/12，相关回归 194/194；定向 2 条既有 info、全量 367 条存量 info/warning、均 0 error；build 2574 arm64 release 19,784,079 bytes（versionCode 4574）；Fold6 内/外屏横竖与键盘态完成紧凑 Search、Hero 与 ChoiceMenu 验证；P9 27 文件 `27 MATCH / 0 DIFF`。详见 `MAZHA_P14G_ADAPTIVE_MIGRATION.md` 与 `docs/evidence/p14/`。
- P14-G 文档/证据提交：`ce2b9c7f19d8e97be79a65753bcae3510b1e737c` — `docs(p14-g): add adaptive migration report and device evidence`，显式暂存 37 个文档/证据文件（日志以 `git add -f` 加入），推送 `origin/main`（`6135253..ce2b9c7`）。
- P14-G 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `ce2b9c7f19d8e97be79a65753bcae3510b1e737c`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14g_after_push.txt`）；记录见 `docs/evidence/p14/p14g_sync.txt`。
- P14-H 源码提交：`bd7aa266cc71c0ea62c0a50f8bba21b22d7cd75d` — `feat(p14-h): add opt-in MaterialGlass player prototype`，显式暂存 5 个源/测试文件（新增 `lib/dev/material_glass/material_glass.dart`、`material_glass_page.dart`、`material_glass_main.dart`、`test/p14_h_material_glass_test.dart`，修改 `test/p5_vod_explore_r4_3_test.dart` 以匹配 HEAD 已有的来源角标实际命中数）；未包含 P9/P10 文件，未改 `lib/main.dart` 或 `lib/ui/player/**`。
- P14-H 自动化与真机：新增原型测试 10/10、相关回归 61/61；定向 analyze No issues、全量 367 条存量 info/warning、0 error；原型构建 2575 arm64 release 16,234,819 bytes（独立入口，versionCode 4575）；Fold6 内/外屏横竖、亮/暗/高饱和、列表、档位与实色回退验证；120Hz 合成场景 3 档采样约 120.02fps、无 >16.7ms 间隔（仅原型场景）；P9 27 文件 `27 MATCH / 0 DIFF`。详见 `MAZHA_P14H_MATERIAL_GLASS_PROTOTYPE.md` 与 `docs/evidence/p14/`。
- P14-H 文档/证据提交：`940fd01b6b280f65278d16036cb92b71b52c88fd` — `docs(p14-h): add MaterialGlass prototype report and evidence`，显式暂存 45 个文件（5 个文档 + 40 个证据，日志用 `git add -f`），推送 `origin/main`（`bd7aa26..940fd01`）。
- P14-H 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `940fd01b6b280f65278d16036cb92b71b52c88fd`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14h_after_push.txt`）；记录见 `docs/evidence/p14/p14h_sync.txt`。
- P14-I 源码提交：`a9cdc28e7806c764162ec2123cd68b1b4c87b5f8` — `feat(p14-i): unify shared expressive semantics and text scaling`，显式暂存 6 个源/测试文件（修改 `expressive_buttons.dart`、`expressive_chips.dart`、`expressive_motion.dart`、`material_glass_page.dart`、`site_interaction_host.dart`，新增 `p14_i_global_ui_test.dart`），未包含文档、证据或任何 P9/P10 文件。
- P14-I 自动化与真机：新增测试 11/11、守卫修复 6 文件 72/72、聚焦回归 22 文件 298/298；定向 analyze 6 项 No issues、全量 367 条存量 warning/info、0 error；全量测试 `+3140 ~9 -34`，34 个失败全部为 Windows 缺 `quickjs_c_bridge.dll` 的 5 个 JS 运行时测试文件；build 2576 arm64 release 19,786,427 bytes（versionCode 4576，SHA-256 `71fd6a7f…0f1e75`）；Fold6 内屏 100% 与系统 `font_scale=2.0` 首页/搜索/结果/详情验证，logcat 70,012 行 0 error/0 overflow/0 FATAL；P9 27 文件 `27 MATCH / 0 DIFF`。详见 `MAZHA_P14I_GLOBAL_UI_UNIFICATION.md` 与 `docs/evidence/p14/`。
- P14-I 文档/证据提交：`6a185cdf6511417e71e3a0ff242f0f0dab66185c` — `docs(p14-i): add global UI unification report and evidence`，显式暂存 40 个文件（4 个文档 + 36 个证据，PNG/XML 与日志以 `git add -f` 加入），推送 `origin/main`（`a9cdc28..6a185cd`）。
- P14-I 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `6a185cdf6511417e71e3a0ff242f0f0dab66185c`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14i_after_push.txt`）；记录见 `docs/evidence/p14/p14i_sync.txt`。
- P14-J 交付：基线 `110b37b0f3f0de2be5bafcc227208c828ceaef23`；P14-J 无源码/测试改动，无源码提交；文档/证据提交 `3a212772db96f8fb66ea700d9dbf93311556687e` — `docs(p14-j): add final regression report and evidence`，显式暂存 46 个文件（3 个文档 + 43 个证据，日志/截图以 `git add -f` 加入），推送 `origin/main`（`110b37b..3a21277`）。
- P14-J 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `3a212772db96f8fb66ea700d9dbf93311556687e`；P9 27 文件提交前与推送后均 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14j_precommit.txt`、`p9_protected_sha256_check_p14j_after_push.txt`）；记录见 `docs/evidence/p14/p14j_sync.txt`。
- P14-J 自动化与真机：聚焦回归 58 文件 636/636（P14 11 + P13 8 + P9 18 + 普通源/聚合 15 + 守卫/Expressive 6，`p14j_regression_core_final.log`）；全量测试 `+3140 ~9 -34`，34 个失败全部为 Windows 缺 `quickjs_c_bridge.dll` 的 5 个 JS 运行时测试文件（`p14j_fulltest.log`、`p14j_fulltest_summary.txt`）；全量 analyze lib 367 条存量 warning/info、0 error；build 2577 arm64 release 19,786,427 bytes（versionCode 4577，SHA-256 `3530f304e2b564756ce3f2711f8ecff6df69083399de3b733ea91b7f774f329c`）；Fold6 内屏 OPENED 1856×2160/420dpi（707.0×822.9dp）与外屏 CLOSED 968×2376/420dpi（368.8×905.1dp）smoke：搜索/来源单节点选中/详情/玩偶哥哥直链源播放 00:20→00:39/发现/我的 100%/恢复首页，B站条目 invalid url 错误页如实记录；logcat 65,204 行、E/flutter 0、FATAL 0、overflow 0；P9 27 文件未暂存/未提交。详见 `MAZHA_P14J_FINAL_REGRESSION.md` 与 `docs/evidence/p14/`。
