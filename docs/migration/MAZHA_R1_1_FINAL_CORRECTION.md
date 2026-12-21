# MAZHA R1.1 最终整改记录（FINAL CORRECTION）

> 范围：Mine 页去冗余卡 + 新「订阅源概览」大状态卡（紫蓝参考图结构）、l10n/主题 Token 适配、
> 液态流动背景升级、Edge-to-Edge 与状态栏沉浸式排查与修复、Google Setup Wizard 风格两屏首次启动。
> 日期：2026-12-21 ~ 2026-12-22（真机验收跨 00:00）。设备：Samsung Galaxy Z Fold6（SM-W9025）。
> 参考图（视觉质感基准，非固定色值）：`1000140746.jpg`（sha256 `700da0e3…6ee4`，1440×1382）——
> 深底大圆角卡：顶行左标题 / 右状态、中部极大数值 + 小号独立单位、2×2 双列数据、
> 每项下细密点阵进度条 + 末端胶囊标记。

## 0. 结论总览

| 项 | 结论 | 说明 |
|---|---|---|
| Mine 删除「当前点播源」「运行概览」两张独立卡 | PASS | `_InfoCard` / `_MetricsCard` 两个类整体删除，没有改名或相似卡替代；真实数据并入大卡 |
| 新大状态卡按紫蓝参考图结构 | PASS | 标题行+真实状态；大号连通率+独立 `%`；2×2 四指标；点阵进度条；大圆角高对比 |
| 点阵进度真实数据 | PASS | 真机 50% 场景：总数 2 / 正常 1 / 异常 1 / 未检测 0，端点位置逐项对应（45） |
| 颜色只用 R1 主题 Token（非写死紫蓝） | PASS | 全部来自 `ColorScheme`；浅色取草莓粉 Emoji 主题（41）、深色取棕色主题（46）；AMOLED 纯黑（46/48/49） |
| 液态流动背景（ImageToolbox 风格） | PARTIAL | 五锚点多层径向渐变 + 斜向 sheen + 漂移/呼吸、AMOLED 纯黑跳过、reduce motion 停帧、生命周期/TickerMode 暂停、帧耗时降级；真机录屏 47（未逐帧分析） |
| 状态栏/系统栏真正沉浸（无白条/色带） | PASS | 根因=AppShell 对 Mine 页包了 `SafeArea(bottom:false)`（吃掉了 top inset）；改为 `top:false,bottom:false` 后 hero 渐变直铺状态栏；前后像素采样对比见 §4.3 |
| 全局页面系统栏检查 | PASS | Home / Discover / Search / History / StartView 逐页核对（§4.2），History 真机截图 50 |
| 首次启动 Google Setup Wizard 风格两屏 | PASS | 第 1 屏「欢迎使用 MAZHA」+「开始使用」；第 2 屏「添加订阅源」；真机 51–56 |
| 失败留页 + 重试；成功进完整应用 | PASS | 53（失败：错误文案 + 重试按钮，仍在第 2 屏）；54（改有效地址后点「重试」→ 主界面） |
| 有效订阅源门控 / 重启恢复 / 老用户升级 / 删光订阅源回首次流程 / 设置保留 | PASS | 40（老用户升级）、57（重启直接主界面）、58（改深色后重启仍深色）、59（删光订阅源→欢迎屏且保留深色） |
| 自动化测试 | PASS | 11 个相关测试文件 +98 全通过；全量 `flutter test --no-pub` → +2704 ~9 -29（29 条为既有 `quickjs_c_bridge.dll` 缺失，与本次无关） |
| 静态分析 | PASS | 12 个改动文件定向 analyze 仅 1 条 HEAD 既有 warning（`app_shell.dart:486 unused_field '_glyphs'`） |
| APK / SHA-256 / 提交 / 远端同步 | PASS | 见 §6 / §7 |

---

## 1. 实施前审计

### 1.1 Mine 页与两张冗余卡

- 文件：`lib/ui/mine/mine_view.dart`（整改前 1103 行，R1.1 最终版）。
- 结构（整改前）：`MazhaSystemOverlayRegion(surface: page)` → `Stack[Positioned.fill(LiquidBackdrop()), ListView[_MineHero, Padding(16,16,16,0, Column[
  `_InfoCard`（「当前点播源」+「运行状态」双行卡）,
  `_QuickEntries`（外观/网盘/直播）,
  `_MetricsCard`（「运行概览」：解析耗时 / 订阅地址条数 / 内核三列）,
  库（数据与同步、订阅源）,
  偏好（语言、播放设置、站源运行时诊断、影视资料来源、关于 MAZHA）]]) ]`。
- `_InfoCard`（L706–777）：`SurfaceLevel.card` 底 + `Divider` + 两行 `_InfoRow`；含绿色状态点 `0xFF4ADE80`。
- `_MetricsCard`（L933–1022）+ `_Metric`（L1024–1059）：三列（`textScale≥1.6` 时 2+1 两行）。
- `_HeroStatusCard`（L614–703）：原大卡显示「订阅源 / 数量（64 号数字）/ 连通率 / 连通率文本」，由 `InkWell` 打开订阅页。
- 真实数据来源：`parsedConfigProvider`（`siteCount`/`elapsedMs`）、`lastParseProvider`（`millis`/`siteCount`）、
  `subscriptionListProvider.urls`、`subscriptionProvider` + `selectedSiteProvider`（当前站源）、
  `appearanceProvider.mainScreenTitle`、`mineConnectivityProvider`。
- 另发现：`MineView.searchTabIndex` 原为 `2`，按 `app_shell.dart` 的
  `_pages = [HomeView, DiscoverView, HistoryView, SearchView, MineView]` 下标 2 实际是 HistoryView；
  已改为 `3`（SearchView 下标）。

### 1.2 连通率 / 统计口径（`lib/providers/mine_connectivity_providers.dart`，266 行）

- `ConnectivitySummary{ total, ok, failed, pending }`：`tested = ok + failed`，`complete = total > 0 && pending == 0`，
  `percent = complete ? ((ok * 100) / total).round() : null`。
- `summarizeConnectivity(urls, state)`：只统计可探测地址（`isProbeableSubscriptionUrl` → http/https 且 host 非空）、去重；
  无结果计 `pending`。
- `MineConnectivityNotifier.probe(urls, force)`：10 分钟新鲜度（`kConnectivityFreshMinutes = 10`）、在途跳过、
  `Future.wait` 并行、异常记为 `ok:false`、probe 返回 `null` 时不写结果（保持未检测）。
- 真机默认 probe（`defaultConnectivityProbe`）：Dio GET，6s 超时、`maxRedirects 4`、2xx–3xx 为 ok。

### 1.3 系统栏 / Edge-to-Edge 现状

- Dart：
  - `lib/main.dart:46-47`：`SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)` +
    `setSystemUIOverlayStyle(statusBarColor 0x00000000, systemNavigationBarColor 0x00000000, systemNavigationBarDividerColor 0x00000000, systemNavigationBarContrastEnforced:false)`。
  - `lib/ui/system_overlay.dart`（94 行）：`MazhaSystemOverlay.darkSurfaceThreshold = 0.42`；
    `forSurface(surface)` 按亮度选深/浅图标；`darkSurface`/`lightSurface` 均 状态栏/导航栏透明、divider 透明、
    `systemNavigationBarContrastEnforced:false`；`MazhaSystemOverlayRegion` = `AnnotatedRegion<SystemUiOverlayStyle>`。
  - `lib/app_frame.dart`：`MazhaSystemOverlayRegion(style: forBrightness(brightness))` 包裹
    MeasureScope/ViewScope/LiquidGlassScope/LiquidGlassHost/`AppBackgroundLayer`；`padding.top > height*0.3` 时钳为 20。
- Android：
  - `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt:113-115`（HEAD 已提交；当前工作区仅有 P9 的 +2 行 ScrubPlayerBridge）：
    `WindowCompat.setDecorFitsSystemWindows(window, false)`、`window.statusBarColor = Color.TRANSPARENT`、`window.navigationBarColor = Color.TRANSPARENT`。
  - `values/styles.xml`：`LaunchTheme` parent `Theme.Light.NoTitleBar`、`windowBackground=@android:color/white`；
    `NormalTheme` windowBackground=`?android:colorBackground`。
    `values-night/styles.xml`：`LaunchTheme` parent `Theme.Black.NoTitleBar`、`windowBackground=@drawable/launch_background`。
  - `AndroidManifest.xml`：activity theme=`@style/LaunchTheme`，meta-data `NormalTheme`→`@style/NormalTheme`，
    `windowSoftInputMode="adjustResize"`。
- **根因定位（`lib/ui/shell/app_shell.dart` build）**：
  ```dart
  child: i == 0
      ? _pages[i]
      : i == 1
      ? MediaQuery.removePadding(removeTop: true, child: _pages[i])
      : i == 3
      ? SafeArea(top: false, bottom: false, child: _pages[i])
      : SafeArea(bottom: false, child: _pages[i]),
  ```
  `_pages` 顺序 `[HomeView, DiscoverView, HistoryView, SearchView, MineView]`。Mine（i=4）落入最后一个分支：
  `SafeArea(bottom:false)` 的 `top` 默认 true → 页面内容从状态栏下方开始，状态栏区域露出 AppShell 的页面底色
  （`Material(color: SurfaceLevel.page.colorOf(cs))` + 外层 `ColoredBox`）。Home（i=0）无包装，hero 直接铺到屏幕顶端；
  Search（i=3）已 `top:false`。Mine 的 `_MineHero` 本就按 `MediaQuery.paddingOf(context).top` 让位标题内容 —— 被 SafeArea
  抢走了 inset 才会出现色带。
- 像素采样（`docs/evidence/r1_1/05_mine_light_after_fix.png`，整改前，1856×2160，x=600）：
  y=0 `200/192/179`、y=40 `198/189/176`、y=120 `246/231/207` → 顶部 0–84px 为页面底色，85px 起才是 hero 渐变（断层）。
- 对照：`01_launch.png`（Home）mint 渐变一铺到顶，无断层。

### 1.4 首次启动路由与订阅添加流程（整改前）

- 门控（`app_shell.dart`）：`startBusy → StartView`；`!hasSubscriptionUrls && !hasConfigSites && !hasLocalSites` 时
  `subscriptionAsync.isLoading ? SizedBox.shrink() : StartView`；否则主界面。
  `hasSubscriptionUrls = urls.isNotEmpty`、`hasConfigSites = subscriptionProvider.value?.sites.isNotEmpty`、
  `hasLocalSites = singleFileSitesProvider 非空` —— 基于「有效订阅源/站源」，不是「是否打开过」。
- `StartView`（`lib/ui/onboarding/start_view.dart`，旧 331 行单屏）：顶部 hero 渐变卡（MAZHA 标识 + 标题 + 副标题）+
  表单卡（订阅地址输入框 + 粘贴 + 「添加并开始」+ 错误文案 + 隐私说明）。没有欢迎屏/步骤。
- `_submit()`：`add(input)` → `activeSourceProvider.notifier.switchTo(input)` → `await ref.read(parsedConfigProvider.future)`；
  `parsed == null || parsed.siteCount <= 0` → 失败 `startR11.invalid`；catch → `startR11.failed`；失败 `forgetSource(input)`
  回滚已加入的地址；成功 `shellProvider.notifier.select(0)`。
- `start_flow_providers.dart`（33 行）：`StartFlowState{busy}`、`StartFlowNotifier.markBusy(bool)`、`startFlowProvider`。

### 1.5 液态背景（整改前）

`lib/ui/widgets/liquid_backdrop.dart`（175 行）：`AnimationController` 26s 循环 + 3 团 `RadialGradient` 圆；
浅色基色用 `SurfaceLevel.page`（`surfaceContainer`）。无 AMOLED 跳过、无帧耗时降级。

---

## 2. 整改实现

### 2.1 Mine 页：删两卡 + 新「订阅源概览」大状态卡

`lib/ui/mine/mine_view.dart`（整改后 1137 行）：

- 删除：`_InfoCard`、`_InfoRow`、`_MetricsCard`、`_Metric`（整类删除，未改名、未保留相似卡）。
- `build()` 组装 `_OverviewData`：
  - 状态（右上）：`summary.complete` 时 `percent>=90` 优秀 / `>=70` 良好 / `>=50` 一般 / `>0` 较差 / `=0` 不可用；
    未完成且 `summary.total>0 && connectivity.probing.isNotEmpty` → 检测中；否则 未检测。
  - `percentText = summary.percent == null ? '—' : '${summary.percent}'`，`%` 单独渲染。
  - 2×2：`订阅源总数`（fraction = total>0 ? 1 : 0）、`正常连通`（ok/total）、`异常不可用`（failed/total）、
    `尚未检测`（pending/total）。全部来自 `summarizeConnectivity`，不虚构。
  - 并入原两卡的真实数据：`当前点播源`（站源名 / `未选择站源`）、`解析耗时`（`cost`）、`内核`（`已就绪`/`未加载`）。
- 新组件 `_SourceOverviewCard`：
  - `Material(color: dark ? surfaceContainerHigh : inverseSurface, radius cornerXxl, clip antiAlias)`
    → `Ink(渐变: [lerp(bg, primary, dark?0.18:0.10), bg, lerp(bg, tertiary, dark?0.12:0.08)])` → `InkWell(onTap: 订阅管理)`。
  - 前景：`dark ? onSurface : onInverseSurface`；`quiet = fg@0.64`、`hairline = fg@0.14`；
    点阵 `active = fg@0.92`、`inactive = fg@0.20`、`marker = fg@0.96`。
  - 标题行：`Expanded(标题 headline fg@0.92)` + `12` + `状态 headline emphasized fg`。
  - 核心数字：`FittedBox(scaleDown, centerLeft) Row(baseline)[Text(percentText, display em + fontSize 88, height 1.0, w800, letterSpacing -3, fg), 4, Text('%', title2 fg@0.86)]`；
    下方 `连通率` footnote quiet。
  - 2×2：两行 `Row[Expanded(cell0), 20, Expanded(cell1)]`、`14`、`Row[Expanded(cell2), 20, Expanded(cell3)]`；
    `_OverviewMetric`：label footnote fg@0.72 → `4` → `FittedBox(Row(baseline)[value title2 em fg, 4, unit footnote fg@0.55])`
    → `10` → `DotMatrixProgress(fraction, activeColor, inactiveColor, markerColor)`。
  - 分隔线 `Divider(hairline)` 后：当前点播源行（caption2 quiet 标签 + Expanded 右对齐站源名 footnote em fg@0.95）；
    `Wrap(spacing 16, runSpacing 4)` 内「解析耗时 值」「内核 值」两组（caption2）。
  - 卡片外层 `Padding(22,20,22,18)` + `DockTrailingInset`（浮动竖 dock 让位）；不带任何图标按钮。
- 其它 Mine 入口不变：快捷三卡（外观/网盘/直播）、库（数据与同步、订阅源）、偏好（语言、播放设置、站源运行时诊断、影视资料来源、关于 MAZHA）。
- `MineView.searchTabIndex` 2 → 3。

### 2.2 点阵进度 `lib/ui/widgets/dot_matrix_progress.dart`（新文件，127 行）

- `DotMatrixProgress({fraction, activeColor, inactiveColor, markerColor, height = 10, semanticLabel})`；
  `semanticLabel` 为空时 `ExcludeSemantics`；`CustomPaint` + `DotMatrixPainter`。
- 常量：`pitch = 6.0`、`dotRadius = 1.4`、`markerWidth = 4.0`；
  `countFor(width) = (width / pitch).floor().clamp(0, 200)`；
  `markerIndexFor(count, fraction) = count <= 1 ? 0 : (fraction.clamp(0,1) * (count - 1)).round()`。
- 绘制：`i < markerIndex` 用 activeColor，其余 inactiveColor；末端在 marker 位置画
  `RRect(width: 4, height: size.height)` 胶囊（`Radius.circular(markerWidth / 2)`），颜色 markerColor。
- 统一尺寸/点距/亮度，端点标记明确；不是旧「细条档位条」。

### 2.3 液态流动背景 `lib/ui/widgets/liquid_backdrop.dart`（262 行）

- 保留：`AnimationController`（30s）、`ExpressiveSpringProfile.reduceMotionOf`、`TickerMode.valuesOf(context).enabled`、
  `WidgetsBindingObserver`（`didChangeAppLifecycleState` 暂停）、`RepaintBoundary` + `IgnorePointer` + `ExcludeSemantics`；无 Timer。
- 新增：
  - `static const double degradeThresholdMs = 20;`
  - `SchedulerBinding.instance.addTimingsCallback(_onFrameTimings)`：动画在跑且 mounted 时累计，
    每 60 帧求 `average.rasterDuration.inMilliseconds`，`> 20` → `_degraded = true`（只降一次）。
  - `_LiquidBackdropPainter` 重写：底 `drawRect(base)`；**AMOLED 判定**：`dark && base.toARGB32() == 0xFF000000` 时直接返回（不叠任何色斑）；
    基色 `SurfaceLevel.page.colorOf(scheme)`；默认颜色 `[primary, tertiary, secondary]`；`baseAlpha = (dark?0.32:0.24) * intensity`。
    - `!degraded` 时先画 topLeft→bottomRight 斜向 sheen：`[base, lerp(base, c0, dark?0.06:0.05), lerp(base, c1, dark?0.05:0.04)]`；
    - 5 个锚点 `[(0.12,0.08),(0.88,0.16),(0.50,0.46),(0.08,0.86),(0.92,0.78)]`，`degraded` 取前 3；
    - `maxRadius = max(min(w,h)*0.72, 240)`；`phase = t*2π + (i+1)*(2π/(count+1))`；
      `driftX = 0.14*cos(phase*0.9 + i*0.9) + 0.05*sin(phase*0.4)`；
      `driftY = 0.12*sin(phase*0.8 + i*1.4) + 0.04*cos(phase*0.5)`；
      `pulse = 0.88 + 0.12*sin(phase*1.2 + i*0.7)`；`r = maxRadius * pulse`；
      `alpha = baseAlpha * (0.86 + 0.14*cos(phase*0.6 + i))`；
      `RadialGradient(stops [0, 0.42, 0.72, 1], alpha × [1, .62, .24, 0])` —— 多色、柔和边界、层次流动。
    - `shouldRepaint` 比较 `t / base / dark / amoled / degraded / intensity / colors`。

### 2.4 系统栏沉浸式修复（`lib/ui/shell/app_shell.dart`）

- 页面包装改为：
  ```dart
  : i == 3 || i == 4
  ? SafeArea(top: false, bottom: false, child: _pages[i])
  : SafeArea(bottom: false, child: _pages[i]),
  ```
  Mine 页与 Search 页一样由页面自身用 `MediaQuery.paddingOf(context).top` 让位标题内容；
  `_MineHero` 渐变卡从屏幕最顶端（状态栏后方）开始绘制，页面 `LiquidBackdrop` 同样全屏。
- 图标明暗：Mine 仍用 `MazhaSystemOverlayRegion(surface: SurfaceLevel.page.colorOf(cs))`（浅色→深图标 / 深色→浅图标），
  AppFrame 外层按 `Theme.of(context).brightness` 兜底；真机浅色（41）状态栏为深色图标、深色（46）为浅色图标。
- 未改动 `MainActivity.kt`（P9 WIP 保护区），未新增任何占位容器/色条。

### 2.5 首次启动：Google Setup Wizard 风格两屏（`lib/ui/onboarding/start_view.dart`，484 行）

- 两屏状态：`_step` 0=欢迎 / 1=添加订阅源；`AnimatedSwitcher`（`FadeTransition` + `SlideTransition(Offset(0.04,0)→zero)`）
  在两个 `KeyedSubtree`（`ValueKey('start-welcome')` / `ValueKey('start-add-source')`）间切换。
- 第 1 屏（欢迎）：96×96 `primaryContainer` 圆角块 + sparkle 图标 → 大标题 `startR11.welcomeTitle`「欢迎使用 MAZHA」
  → 说明 `startR11.welcomeSubtitle`「添加订阅源，开始你的观影之旅」→ 步骤点 `_StepDots(0)` → 圆润主按钮
  `ExpressiveButton(startR11.startAction='开始使用', filled, large, 展开, trailingIcon chevronForward)`。
  无导航栏、无 Mine、无影视内容。
- 第 2 屏（添加订阅源）：顶栏 `ExpressiveIconButton(arrowBack, label startR11.back)` + `_StepDots(1)`；
  大标题 `startR11.addTitle`「添加订阅源」+ 说明 `startR11.addSubtitle`「粘贴或输入订阅地址，MAZHA 会校验后自动保存」；
  `订阅地址` 标签；卡片（`SurfaceLevel.card`，圆角 cornerXxl）内 `TextField`（minLines 2, maxLines 4，hint）+
  「粘贴」按钮 + 错误文案 + 「重试」按钮（仅错误时出现）；
  底部统一操作区：`ExpressiveButton(_busy ? startR11.parsing : startR11.add, filled, large, expand, loading: _busy, icon check)`
  + 隐私行 `订阅地址只保存在本机`。
- `_submit()` 与旧逻辑一致（见 §1.4）：失败 `forgetSource(input)` 回滚、留在第 2 屏显示错误与「重试」；
  成功后 `shellProvider.notifier.select(0)`（主界面首页）。
- 新增 l10n 键（`lib/l10n/start_r11_strings.dart`，7 语）：`welcomeTitle`、`welcomeSubtitle`、`startAction`、
  `addTitle`、`addSubtitle`、`back`、`retry`。`lib/l10n/mine_r11_strings.dart` 新增：`sourcesOverview`、`gradeExcellent`、
  `gradeGood`、`gradeFair`、`gradePoor`、`gradeUnavailable`、`totalSources`、`okSources`、`failedSources`、
  `untestedSources`、`sourceUnit`（7 语齐全）。
- 门控未变（`app_shell.dart`）：按有效订阅源/站源状态判定；`startBusy` 期间不提前放行。

---

## 3. 自动化测试

| 文件 | 变化 | 结果 |
|---|---|---|
| `test/r1_1_mine_redesign_test.dart` | 改：大数字改为 88 号连通率；新增「探测中/未检测」、点阵进度（`countFor`/`markerIndexFor`）、50%/0% 场景、gutter 用例 | 11 例全通过 |
| `test/r1_1_start_flow_test.dart` | 改：两屏流程（欢迎→添加）；新增「失败后改有效地址点重试成功」 | 6 例全通过 |
| `test/p11_mine_hero_metrics_test.dart` | 改：验证 2×2 标签（订阅源总数/正常连通/异常不可用/尚未检测/解析耗时/内核）在 369×1400×2.0 与 393×1400×1.0 下的排布 | 2 例通过 |
| `test/p5_vod_explore_r4_3_test.dart` | 改：Mine 断言新卡（`—` 88 号、订阅源概览、未检测、四指标标签） | 通过 |
| `test/l10n_coverage_test.dart` | 改：接入 `kMineR11Strings`/`kStartR11Strings`/`kMineR42Strings`/`kMineR43Strings` 全部键校验 | 通过 |
| 其余 6 个相关文件 | 未改 | 通过 |

- 回归命令与结果：
  `flutter test --no-pub test/r1_1_mine_redesign_test.dart test/r1_1_start_flow_test.dart test/itb_customization_r1_test.dart test/p5_vod_explore_r4_2_test.dart test/p5_vod_explore_r4_3_test.dart test/p11_mine_hero_metrics_test.dart test/l10n_coverage_test.dart test/p9_page_migration_test.dart test/p3_5_guard_self_test.dart test/p3_shell_keepalive_test.dart test/app_smoke_test.dart`
  → **+98: All tests passed!**
- 全量：`flutter test --no-pub` → **+2704 ~9 -29**；29 条失败全部为既有环境问题
  `Failed to load dynamic library 'quickjs_c_bridge.dll'`（p4_host_dsl / p4_js_category_filters / p4_js_http_replay / p4_js_site_client）。
- 静态分析：`flutter analyze --no-pub <12 个改动文件>` → 仅 1 条既有 warning：
  `warning - The value of the field '_glyphs' isn't used ... lib/ui/shell/app_shell.dart:486:28 - unused_field`。
- 设计守卫（`test/support/design_guard.dart` 20 条）随 `p3_5_guard_self_test` 通过。

---

## 4. 真机验收（`docs/evidence/r1_1/40–59`）

设备 SM-W9025（Galaxy Z Fold6），Android 15（API 35），420dpi；
内屏 1856×2160 px（707.0×822.9 dp，udcCutout top=82px≈31.2dp）；外屏 968×2376 px（368.8×905.1 dp，cutout 88px）；
内屏横屏 2160×1856 px；外屏切换用 `cmd device_state state 0/3`（DeviceStateManager，非物理合盖）。

### 4.1 证据表

| # | 文件 | 内容 |
|---|---|---|
| 40 | `40_final_upgrade_launch.png` | 老用户升级：安装新 APK（2490）后冷启直接主界面，无首次启动页；原 Emoji 主题与订阅保留 |
| 41 | `41_final_mine_light.png` | 新大卡（浅色·Emoji 主题）：订阅源概览 / 优秀 / **100** % / 连通率；2×2 总数 1、正常 1、异常 0、未检测 0；点阵四行 + 端点标记；当前点播源、解析耗时、内核 |
| 42 | `42_final_mine_light_scrolled.png` | Mine 下滚：三快捷卡（外观/网盘/直播）、库、偏好入口保留 |
| 43 | `43_final_subscriptions_before_invalid.png` | 订阅页（改前 1 个有效源） |
| 44 | `44_final_subscription_invalid_result.png` | 订阅页添加无效地址 → 「没有解析到内容」，已保存源变 2（用于构造 50% 真数据） |
| 45 | `45_final_mine_50pct.png` | **点阵进度真实数据验证**：状态「一般」、50 %；总 2 / 正常 1（半程端点）/ 异常 1（半程端点）/ 未检测 0（0 位端点）；当前点播源「未选择站源」、解析耗时 82 ms、内核「未加载」 |
| 46 | `46_final_mine_dark_amoled.png` | 深色 + AMOLED 标准：大卡深底高对比、主题色（棕）tinted；页面底色纯黑 |
| 47 | `47_final_mine_liquid_amoled.mp4` | 6s 录屏（AMOLED 纯黑策略下页面静止帧） |
| 48 | `48_final_mine_landscape_amoled.png` | 内屏横屏（2160×1856）深色 AMOLED |
| 49 | `49_final_mine_outer_amoled.png` | 外屏（968×2376，`device_state 0`）深色 AMOLED，大卡自适应两列 |
| 50 | `50_final_history_amoled.png` | 全局页面系统栏抽查：记录页纯黑背景铺到状态栏，无条带 |
| 51 | `51_final_onboarding_welcome.png` | `pm clear` 后首启：欢迎屏「欢迎使用 MAZHA」+「开始使用」，无 dock/Mine/影视 |
| 52 | `52_final_onboarding_add.png` | 点「开始使用」→ 第 2 屏「添加订阅源」（返回按钮、步骤点、输入卡、粘贴、底部「添加并开始」+ 隐私行） |
| 53 | `53_final_onboarding_invalid.png` | 输入 `https://invalid.invalid/none.json` → 留在第 2 屏，错误「没有解析到可用内容，请检查订阅地址」+「重试」 |
| 54 | `54_final_onboarding_success.png` | 改为有效地址（jsDelivr m.json）点「重试」→ 进入主界面「豆瓣｜热播」 |
| 55 | `55_final_onboarding_flow.mp4` | 首次启动流程录屏（欢迎 → 添加订阅源，25s，12.5 MB） |
| 56 | `56_final_onboard_retry_success.mp4` | 重试成功流程录屏（错误态 → 改地址 → 重试 → 主界面，16s，8.0 MB） |
| 57 | `57_final_restart_direct_main.png` | `am force-stop` 后冷启 → 直接主界面（不回到欢迎屏） |
| 58 | `58_final_restart_theme_preserved.png` | 主题中心切「深色」后 force-stop 重开 → 仍深色（设置保留） |
| 59 | `59_final_delete_all_return_welcome.png` | 订阅页删除唯一订阅 → 返回后回到欢迎屏（「开始使用」），且深色主题保留 |

### 4.2 全局页面系统栏核对

| 页面 | 包装（app_shell） | 顶部行为 | 结论 |
|---|---|---|---|
| Home（i=0） | 无 SafeArea | hero 渐变自绘到屏顶（使用 MediaQuery.padding） | 无条带（40/57/58） |
| Discover（i=1） | `MediaQuery.removePadding(removeTop:true)` | hero 自绘到屏顶 | 逻辑上全屏（本轮未另截） |
| History（i=2） | `SafeArea(bottom:false)` | 页面背景=SurfaceLevel.page 统一铺底 | 纯黑全屏无条带（50） |
| Search（i=3） | `SafeArea(top:false,bottom:false)` | 自用 `MediaQuery.paddingOf(context).top` | 无条带（50 前一张 Search 截图临时查看，未单独存证） |
| Mine（i=4） | **改为** `SafeArea(top:false,bottom:false)` | `_MineHero` 渐变自绘到屏顶 | 无条带（41/46） |
| StartView | 自身全屏 + SafeArea | LiquidBackdrop 铺满 + 内容 SafeArea | 无条带（51） |

### 4.3 系统栏像素采样（前后对比，x=600 列）

| 截图 | y=0 | y=40 | y=120 | 结论 |
|---|---|---|---|---|
| 整改前 `05_mine_light_after_fix.png` | 200/192/179 | 198/189/176 | 246/231/207 | 0–84px 页面底色 ↔ 85px 起 hero，断层 |
| 整改后 `41_final_mine_light.png` | 222/78/93 | 222/80/95 | 223/85/101 | 渐变连续，无断层 |
| `46_final_mine_dark_amoled.png` | 80/55/56 | 79/54/55 | 78/54/54 | 连续 |
| `51_final_onboarding_welcome.png` | 210/197/187 | 207/193/185 | 204/189/179 | 连续 |
| 底部采样（整改后 41） | y=2100/2159 = 255/119/148（快捷卡卡片内容延伸到手势导航区） | | | 无独立底条 |

---

## 5. 变更文件清单（本阶段提交范围，不含 P9 WIP）

M（11）：
- `lib/l10n/mine_r11_strings.dart`（新增 11 个 7 语键）
- `lib/l10n/start_r11_strings.dart`（新增 7 个 7 语键）
- `lib/ui/mine/mine_view.dart`（删两卡、新大卡、统计口径、搜索下标修正）
- `lib/ui/onboarding/start_view.dart`（两屏 Setup Wizard 风格）
- `lib/ui/shell/app_shell.dart`（Mine 页去 top SafeArea）
- `lib/ui/widgets/liquid_backdrop.dart`（流体背景重写 + AMOLED/降级/生命周期）
- `test/l10n_coverage_test.dart`
- `test/p11_mine_hero_metrics_test.dart`
- `test/p5_vod_explore_r4_3_test.dart`
- `test/r1_1_mine_redesign_test.dart`
- `test/r1_1_start_flow_test.dart`

新增：
- `lib/ui/widgets/dot_matrix_progress.dart`
- `docs/migration/MAZHA_R1_1_FINAL_CORRECTION.md`（本文件）
- `docs/evidence/r1_1/40…59`（20 个证据文件）
- `docs/evidence/r1_1/device_acceptance.txt` 追加 FINAL-CORRECTION 段落

P9 工作区 23 行保持原样（10 M + 13 ??），未暂存、未提交。

---

## 6. APK 与构建

- 命令：`flutter build apk --release --build-number 2490 --dart-define=MAZHA_HLS_PROBE=true --no-pub`
  （Gradle `assembleRelease` 309.1s；exit code 0；stderr 仅 Kotlin Gradle Plugin 未来版本警告）
- 产物：`build/app/outputs/flutter-apk/app-release.apk`
  - 41,146,004 B（39.2 MB）
  - 构建时间 2026-12-21 23:57:23
  - **SHA-256 `8C363EA5FC1533FE83E9C5D18FC0AF73B3369EB523B2F7D1F55C6EFB8EAA2DCC`**
  - versionCode 2490 / versionName 0.1.0（沿用 R1.1 配置）
- 安装：`adb install -r` → Success（设备 RFCX61NMQQM）。

---

## 7. 提交与远端同步

- 实现 + 证据提交：`baed132af9e2daf383ec65ec62cafc8ec878886c`
  - 标题：`fix(ui): R1.1 最终整改——Mine 大状态卡、液态背景、沉浸式系统栏与两屏首次启动`
  - 34 个文件（12 改 + 新 `lib/ui/widgets/dot_matrix_progress.dart` + 本记录 + 20 个证据文件 + `device_acceptance.txt` 追加）
  - 仓库：https://github.com/zuopie2024/MAZHA.git，分支 `main`
  - `git push origin main` → `f536ada..baed132  main -> main`
  - 三方 SHA 一致（`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main`）=
    `baed132af9e2daf383ec65ec62cafc8ec878886c`
- P9 保护核对（`C:\pt\p4_3\verify_p9.ps1`）：
  - `files=27 same=24 diff=3`（DIFF：`MainActivity.kt` / `ref_player_stage.dart` / `player_stage.dart`，均为 P9 WIP 原有改动）
  - `worktreeStatusLines=23`（只余 P9 的 10 M + 13 ??，未暂存未提交）
  - `aheadBehind=0 0`
- 补录提交：回填本节 SHA 后追加提交 `docs(r1.1): 回填 FINAL-CORRECTION 提交与验收 SHA`（见最终回复）。

---

## 8. 已知边界 / 未覆盖项

1. 冷启动窗口（Android `LaunchTheme` 的 `windowBackground`）仍是浅色白 / 深色黑，属于系统启动窗口，不是页面状态栏条带；
   本轮未改动 `values/styles.xml` / `values-night/styles.xml`。
2. 首次启动录屏（55/56）未做逐帧分析；场景已由 51–54 截图逐状态确认。
3. 外屏切换为 DeviceStateManager 折叠态切换，非人工物理合盖（沿用既有验收口径）。
4. 50% 与 100% 场景为真机实测；「检测中 / 未检测」两态由 widget 测试覆盖（真机探测过快，未单独截图）。
5. `dot_matrix_progress.dart` 的 `countFor`/`markerIndexFor` 由单测验证；真机点阵由 41/45/46 截图人工目检。
6. 动态取色 / Image Monet 在 F1 大卡上的专项截图未单独采集（大卡颜色全部由 `ColorScheme` 派生，与主题系统共用一条管线；浅色/深色/AMOLED 三套主题已有 41/46 与 widget 测试）。
