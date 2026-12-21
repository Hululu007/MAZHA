# MAZHA R1.1 · Mine（我的）页整体重设计

> 任务：MAZHA-R1.1-UI-REORGANIZATION-AND-HOME-REDESIGN（用户 m207277 / m207325；设计对象经 m207910 纠正为「我的 (Mine)」页，不是首页）
> 基线：`HEAD 0fb2dc0`（实现前）
> 口径：PASS / PARTIAL / BLOCKED / NOT TESTED / UI_ONLY / CORE_ONLY

## 0. 参考图

- 附件：`C:\Users\Administrator\.dsh\attachments\v1\objects\be\be067d076680bf6f9a36b234ff9ca1d2e32027695258627c10d0aaebd8d1286d`（386×829 JPG，sha256 `be067d076680bf6f9a36b234ff9ca1d2e32027695258627c10d0aaebd8d1286d`）
- 画面结构（自上而下）：
  1. 顶部黄绿→浅蓝→淡紫的柔和渐变区，覆盖状态栏、顶栏、两行标题与内嵌大卡，底部大圆角；
  2. 顶栏：左深色胶囊汉堡按钮，右圆形头像；
  3. 标题：两行——小字「Bienvenida」+ 大字粗体「Sara!」，右侧深色圆形搜索按钮；
  4. 渐变区底部内嵌深色大卡：左上小灰标签「Saldo disponible」，右下大数字 `$ 2,800.00`（圆角约 28）；
  5. 渐变区下方双行信息卡：「Ingresos recientes $3,500.00 / Gastos recientes $1,025.00」；
  6. 三张等宽小卡：右上圆形线框图标 + 左下两行文字（Agregar Gasto / Agregar Ingreso / Ver Transacción）；
  7. 底部「Informe financiero」大圆角卡：柱状图 + 百分比 + 图例；
  8. 全页背景近黑（深色主题语境）。

### 0.1 参考图 → MAZHA Mine 页映射

| 参考图区 | MAZHA 对应 | 数据（真实来源） |
|---|---|---|
| 渐变顶部区 | `_MineHero`（`ClipRRect` 底部大圆角 + 三色 `LinearGradient`） | 主题 `ColorScheme`（primary / tertiary / secondary） |
| 左上胶囊按钮 | `ExpressiveIconButton(GlyphIcon(AppGlyphs.palette))` → `ThemeCenterView` | 外观中心 |
| 右上头像 | `_BrandPill`（`MAZHA` + sparkle 图标，`ExcludeSemantics`） | 品牌文案，无数据 |
| 「Bienvenida」小字 | `mineR11.welcome`（欢迎回来） | 固定本地化文案 |
| 「Sara!」大标题 | `appearanceProvider.mainScreenTitle ?? s.id('nav.mine')` | 设置里可覆盖的主屏标题 |
| 右上搜索按钮 | `ExpressiveIconButton(GlyphIcon(AppGlyphs.search))` → `shellProvider.select(2)` | 搜索 tab |
| 深色大卡 | `_HeroStatusCard`（Material + InkWell，`fontSize: 64` 大数字 = 订阅源个数 + 右侧「连通率」真实探测值） | `subscriptionListProvider.urls` + `mineConnectivityProvider` |
| 双行信息卡 | `_InfoCard`（行1 当前点播源；行2 运行状态 + 绿点） | `subscriptionProvider` / `selectedSiteProvider` / `lastParseProvider` |
| 三张小卡 | `_QuickEntries`（外观 / 网盘 / 直播，`MotionPressable` + `secondaryContainer`，等宽等高） | 既有入口 |
| 底部大圆角卡 | `_MetricsCard`（运行概览：解析耗时 / 订阅地址 / 内核） | `lastParseProvider`、`urlCount`、`activeSourceProvider` |
| 近黑背景 | `LiquidBackdrop`（全页液态流动背景）+ `SurfaceLevel.page` | 主题 scheme |

## 1. 现状审计（R1.1 前，HEAD 0fb2dc0）

### 1.1 `lib/ui/mine/mine_view.dart`（891 行）

`MineView extends ConsumerWidget`，`MazhaSystemOverlayRegion(surface: SurfaceLevel.page.colorOf(cs))` → `ListView(padding: fromLTRB(20,12,20,shellTailGap(context)))`，自上而下：

| # | 区块 | 实现 | 数据源 | 交互 | 导航 |
|---|---|---|---|---|---|
| A | 标题 | `Text(customTitle ?? s.id('nav.mine'), pageTitle emphasized)` | `appearanceProvider.mainScreenTitle` | 无 | — |
| B | 订阅大面板 `_SubscriptionPanel` | `primaryContainer` 大卡；`count` 号 `fontSize 64 / w800`；状态点（`0xFF4ADE80`）；「当前点播源」+ `rawSiteName`；88×88 `_LoopPlayPainter`（6s 循环，reduceMotion/TickerMode/生命周期暂停）；底部三指标：解析耗时 / 订阅地址 / 内核 | `parsedConfigProvider`、`lastParseProvider`、`subscriptionListProvider.urls`、`subscriptionProvider`+`selectedSiteProvider` | 无（不可点） | — |
| C | 快捷三卡 `_QuickEntries` | `_QuickCard`：`MotionPressable(color: cs.secondaryContainer, restRadius: cornerXl, semanticLabel: label)`，`ConstrainedBox(minHeight: 100)`，40×40 图标容器（`onSecondaryContainer@0.14` + `iconContainerShapeOf(context, radius: 14)`）+ `FittedBox(Text label)` | 无 | 点按 | 外观→`ThemeCenterView`；网盘→`PanAccountsView`（并 `quarkTvStatusProvider.notifier.reload`）；直播→`LiveView` |
| D | 「库」分组 `_SectionLabel(s.id('mine.library'))` | 标签 + `DataHubEntry` + `_Row(link, mineR43String('mine.subscriptions'), trailing '$urls')` | `subscriptionListProvider.urls.length` | 点按 | `DataHubEntry`→`DataHubView`；订阅源行→`openSubscriptionPage` |
| E | 「偏好」分组 `_SectionLabel(s.id('mine.preferences'))` | `_Row`（`MineRow`）逐行：语言 / 播放设置 / 站源运行时诊断 / 影视资料来源 / `TMDB_PROBE_UI` 两条诊断（条件）/ 关于 MAZHA（trailing `mine.parseCost`） | `appearanceProvider.localeCode`；`lastParseProvider` | 点按 | 语言→`showExpressiveSheet`（旧）→`setLocaleCode`；播放设置→`PlayerSettingsRoute`；站源运行时诊断→`SiteRuntimeView`；影视资料来源→`TmdbSourceView`；关于→`openAboutSheet` |
| F | 尾部留白 | — | — | — | `shellTailGap(context)` 防 dock 遮挡 |

### 1.2 关联组件

- `lib/ui/mine/mine_row.dart` — `MineRow({glyph, label, trailing, onTap, actionLabel, onAction})`：整行 `MotionPressable(restRadius cornerLg)` + `SurfaceLevel.card` + `AppRadius.lg`；最小高 58；trailing 最多占 55% 宽；字阶 ≥1.6 时内部堆叠。
- `lib/ui/data/data_hub_entry.dart` — `DataHubEntry`：`Material(surfaceContainerHighest, AppCorner.lg)` + `InkWell` → `DataHubView`；标题「数据与同步」、副题「整包备份 · 来源迁移 · WebDAV」。
- `lib/ui/expressive/expressive_motion.dart` — `MotionPressable`（带 `color` 时会产出 `BoxDecoration(color)`，全页 `secondaryContainer` 计数由此而来）。
- `lib/ui/expressive/expressive_icon_button.dart` — `ExpressiveIconButton`（44 视觉 / 48 命中）。
- `lib/ui/shell/shell_inset.dart` — `shellBottomInset(context)`、`shellTailGap(context)`。
- `lib/ui/surface.dart` — `SurfaceLevel.page / card / block / inset` 及 `colorOf(cs)`。
- `lib/ui/widgets/flowing_background.dart` — 既有 `FlowingBackground`（18s + `Timer.periodic(16ms)` 常驻阻尼，**不满足测试与 reduce-motion 要求**，R1.1 未复用，另建 `LiquidBackdrop`）。

### 1.3 数据源

| 源 | 位置 | 用途 |
|---|---|---|
| `parsedConfigProvider` | `lib/providers/catvod_providers.dart` | 当前解析配置（siteCount / elapsedMs） |
| `lastParseProvider` | 同上 | 最近解析耗时 / 站数 / 错误 |
| `subscriptionListProvider` | `lib/providers/subscription_providers.dart` | 订阅地址列表、健康度 `health` |
| `subscriptionProvider` | `lib/providers/catvod_providers.dart` | 过滤禁用站后的 `TvBoxConfig` |
| `selectedSiteProvider` | `lib/ui/home/home_view.dart`（导出） | 当前点播源 key |
| `appearanceProvider` | `lib/providers/app_providers.dart` | 语言、主屏标题、图标形状、背景 |
| `quarkTvStatusProvider` | quark TV 模块 | 网盘页刷新 |
| `singleFileSitesProvider` | `lib/providers/single_file_sources.dart` | 本地单文件站源（AppShell 引导门控用） |
| `mineConnectivityProvider`（新） | `lib/providers/mine_connectivity_providers.dart` | 订阅连通率 |

### 1.4 点击行为与导航（现状）

| 入口 | 动作 | 目标 |
|---|---|---|
| 3 张快捷卡 | `Navigator.push(MaterialPageRoute)` | `ThemeCenterView` / `PanAccountsView` / `LiveView` |
| `DataHubEntry` | `Navigator.push` | `DataHubView` |
| 订阅源行 | `openSubscriptionPage(context)` | `SubscriptionView` |
| 语言行 | `showExpressiveSheet` 列出 `AppLanguage.values` | `appearanceProvider.setLocaleCode(code)` |
| 播放设置行 | push | `PlayerSettingsRoute` |
| 站源运行时诊断行 | push | `SiteRuntimeView` |
| 影视资料来源行 | push | `TmdbSourceView` |
| 关于 MAZHA 行 | `openAboutSheet(context)` | 关于弹层 |
| TMDB_PROBE_UI 两行（debug 条件） | 既有诊断 | 既有行为保留 |

### 1.5 既有测试/守卫契约（必须保持）

- `test/p5_vod_explore_r4_3_test.dart:545-672`：`Text data=='5' && fontSize==64` 唯一且无 `MotionPressable` 祖先；`DecoratedBox` 且 `decoration.color == secondaryContainer` 恰 3 个（宽>90 高≥100）；三张卡由 `MotionPressable` 包裹且等宽等高同 top；「直播」点击进入 `LiveView`；「当前点播源 / 示例源 / 运行中」存在；「切换站源」不出现。
- `test/p5_vod_explore_r4_2_test.dart:265-347`：`rawName` 原样显示、`textContaining('128')`、外观/网盘/直播三卡各有 `MotionPressable` 祖先；播放设置/语言/站源运行时诊断/影视资料来源/关于 MAZHA 各 1；「影视资源来源」不出现。
- `test/p11_mine_hero_metrics_test.dart`：`369×1400 @scale2.0` → 「订阅地址」与「内核」两行垂直间距 >20；`393×1400 @scale1.0` → 间距 <12（由 `_MetricsCard` 的 stacked 阈值 `textScaler.scale(1) >= 1.6` 保证）。
- `test/l10n_coverage_test.dart`：`mine_view.dart` 单引号内含 CJK 即失败；`id('key')` 必须在六表七语存在。
- `test/p9_page_migration_test.dart`：`mine_view.dart` 需含 `MotionPressable(`、`AppTextStyle.caption2`、`ExpressiveTokens.cornerXl`；禁 `GestureDetector(`、`TextButton(`、`fontSize: 12.5`。
- `test/itb_customization_r1_test.dart`：`mine_view.dart` 含 `mainScreenTitle`；`test/p9_1_tail_and_overlay_test.dart`：含 `shellTailGap(` 且不含 `+ context.bottomInset`。
- 设计守卫 `test/support/design_guard.dart` 20 条规则全仓干净（新代码禁 `showSnackBar(`、裸 `RefreshIndicator(`、`CircularProgressIndicator(`、裸 Material 按钮、`MaterialSpringMotion.`、`HapticFeedback.`、`BorderRadius.circular(36)` 等）。

## 2. 新设计（R1.1）

### 2.1 信息架构（自上而下）

1. **顶部液态渐变区** `_MineHero`：全宽、`ClipRRect` 底部 `ExpressiveTokens.cornerXxl` 圆角、`LinearGradient` 三色渐变（暗色：`surfaceContainerHigh→primary` 40%、`→tertiary` 26%、`→secondary` 20%；亮色：`primaryContainer→tertiaryContainer` 45%、`primaryContainer→surfaceContainerLowest` 55%、`tertiaryContainer→surfaceContainerLowest` 55%），顶部内容按 `MediaQuery.paddingOf.top + 12` 避让状态栏：
   - 行 1：`ExpressiveIconButton(palette, label=s.id('mine.appearance'), onPressed→ThemeCenterView)` + `Spacer` + `_BrandPill('MAZHA')`
   - 行 2：左列 `mineR11.welcome`（title3, fg 72%）+ `title`（`customTitle ?? s.id('nav.mine')`, largeTitle emphasized, 单行省略）；右侧 `ExpressiveIconButton(search, label=s.id('nav.search'), onPressed→shellProvider.select(2))`
   - 行 3：**`_HeroStatusCard`**：`Material(color)`（暗=`surfaceContainerHigh`/`onSurface`；亮=`inverseSurface`/`onInverseSurface`）+ `InkWell(onTap: openSubscriptionPage(context))`；左 `mineR43String('mine.subscriptions')` 标签 + `Text('$subscriptionCount', fontSize: 64, height: 1.0, w800, letterSpacing: -2.4)`（`FittedBox(scaleDown)` 防溢出）；右 `mineR11.connectivity` 标签 + 连通率值（`title2 emphasized`）。**整卡可点进订阅管理**，无 `MotionPressable` 包裹（兼容既有测试「大数字无 MotionPressable 祖先」）。
2. **双行信息卡** `_InfoCard`：`SurfaceLevel.card` + `cornerXl`，两行 `_InfoRow`（`footnote` 标签 + 右对齐 `footnote emphasized` 值）：
   - 行 1：`mine.currentSource` → 当前站源名（`rawSiteName` 原样，单行省略）
   - 行 2：`mineR11.status` → 8×8 绿点/描边点 + `statusLabel`（`运行中`/`待就绪`）
   - 中间 `Divider(height: 1, thickness: 1, outlineVariant@0.45)`。
3. **三张快捷卡** `_QuickEntries`：`IntrinsicHeight(Row(stretch))` + `Expanded` ×3（间距 12），`_QuickCard`：`MotionPressable(restRadius: ExpressiveTokens.cornerXl, pressedRadius: cornerMd, color: cs.secondaryContainer, semanticLabel: label)` → `ConstrainedBox(minHeight: 104)` → 右上 40×40 图标容器（`onSecondaryContainer@0.14` + `iconContainerShapeOf(context, radius: 14)`）、下方 `callout emphasized` 标签：
   - 外观 → `ThemeCenterView`
   - 网盘 → `PanAccountsView`（并 `quarkTvStatusProvider.notifier.reload`）
   - 直播 → `LiveView`
4. **底部大圆角指标卡** `_MetricsCard`（标题 `mineR11.overview`「运行概览」）：`SurfaceLevel.card` + `cornerXxl`；三项 `_Metric`（值 `subheadline emphasized` + 标签 `caption2 emphasized@70%`）：解析耗时（`mine.parseTime`）、`mine.itemsCount {count}` + `mine.subscriptionUrl`、内核状态（`mine.statusReady` / `mine.statusNotLoaded`）+ `mine.kernel`。`textScaler.scale(1) >= 1.6` 时按 2+1 堆叠（`Row(Expanded, Expanded)` + 第二行 `Row(Expanded, Expanded(SizedBox.shrink))`），否则一行 3 列。
5. **「库」分组**：`_SectionLabel(mine.library)` + `DataHubEntry` + `_Row(links → mineR43 mine.subscriptions, trailing '$urlCount' → openSubscriptionPage)`。
6. **「偏好」分组**：`_SectionLabel(mine.preferences)` + 语言（`Builder` + `_Row(onTap: _pickLanguage(context, anchorContext))` → `showChoiceMenu<String>`，选中后 `setLocaleCode`）、播放设置、站源运行时诊断、影视资料来源、`TMDB_PROBE_UI` 诊断行（条件）、关于 MAZHA（trailing 解析耗时 → `openAboutSheet`）。
7. **尾部留白**：`SizedBox(height: shellTailGap(context))`。

整页：`MazhaSystemOverlayRegion(surface: SurfaceLevel.page.colorOf(cs))` → `Stack[Positioned.fill(LiquidBackdrop()), ListView(padding: EdgeInsets.zero, children: [...])]`。

### 2.2 液态流动背景 `LiquidBackdrop`

`lib/ui/widgets/liquid_backdrop.dart`（新）：

- `LiquidBackdrop({super.key, List<Color>? colors, double intensity = 1.0})`，默认 colors = `[primary, tertiary, secondary]`。
- `AnimationController(vsync: this, duration: 26s)`，`repeat()`；**不使用 Timer**（避免 `flutter_test` pending timer 失败与常驻唤醒）。
- 暂停条件（`_sync`）：`ExpressiveSpringProfile.reduceMotionOf(context)`、`TickerMode.valuesOf(context).enabled`、`AppLifecycleState`（非 resumed 停）。`didChangeDependencies` / `didChangeAppLifecycleState` 重新评估；`dispose` 释放控制器。
- `RepaintBoundary → IgnorePointer → ExcludeSemantics → AnimatedBuilder → CustomPaint(_LiquidBackdropPainter)`；painter：先画 `SurfaceLevel.page.colorOf(scheme)` 底色，再画 3 团 `RadialGradient` 漂移斑块（主色/第三色/次色），半径 `max(min(w,h)*0.86, 280)`，透明度 `(dark ? 0.30 : 0.22) * intensity`，色彩随主题（浅/深/AMOLED/动态色/Emoji 主色）自动变化。
- 无动画状态下仍会绘制一张静态渐变（测试与低功耗可接受）。

### 2.3 真实连通率检测

`lib/providers/mine_connectivity_providers.dart`（新）：

- `ConnectivityProbeResult { bool ok; DateTime at; int? statusCode; String? error; }`
- `typedef ConnectivityProbe = Future<ConnectivityProbeResult?> Function(String url)`；返回 **null = 本次不检测 → 保持「未检测」**（绝不默认 100%）。
- `defaultConnectivityProbe(url)`：`Platform.environment.containsKey('FLUTTER_TEST')` 时直接返回 null；否则 `Dio` GET（connect/send/receive 6s、`followRedirects: true`、`maxRedirects: 4`、`validateStatus: (_) => true`、`responseType: plain`、UA `MAZHA/1.0`）；`200–399` → ok=true，其余 `ok=false, error='HTTP <code>'`；异常 → `ok=false, error=...`；`finally dio.close(force: true)`。
- `connectivityProbeProvider = Provider<ConnectivityProbe>`（测试可 override）。
- `ConnectivityState { Map<String, ConnectivityProbeResult> results; Set<String> probing; resultOf(url); isProbing(url); }`
- `ConnectivitySummary { total, ok, failed, pending, tested, complete, percent }`：`tested = ok + failed`；`complete = total > 0 && pending == 0`；`percent = complete ? (ok * 100 / total).round() : null`。
- `summarizeConnectivity(urls, state)`：按 `normalizeSubscriptionUrl` 归一化去重、跳过非 http/https、无结果计 `pending`。
- `MineConnectivityNotifier.probe(urls, {force = false})`：归一化去重 → 修剪不在目标集合内的缓存与在途 → 到期集合 = 未在途 且 (force || 缓存缺失 || 超过 `kConnectivityFreshMinutes = 10` 分钟) → 写 `probing` → `Future.wait` 并发探测每个地址 → `ref.mounted` 检查 → 回写结果并从 `probing` 移除（null 结果只移除在途、不写结果）。
- Mine 页用法：`initState` 的 post-frame 调 `probe(urls)`；`ref.listen(subscriptionListProvider.select((s) => s.urls))` 变化时再次 `probe`；`connectivityText`：`total == 0` → `—`；`complete` → `'${percent}%'`；`probing.isNotEmpty` → `mineR11.checking`（检测中）；否则 `mineR11.untested`（未检测）。

### 2.4 主题适配

- 颜色全部取自 `ColorScheme` / `SurfaceLevel`，无硬编码背景（唯一固定色是「就绪」绿点 `0xFF4ADE80`，既有设计）。
- 浅色主题下顶部渐变由 `primaryContainer` / `tertiaryContainer` 与 `surfaceContainerLowest` 混合；大卡在浅色时用 `inverseSurface`/`onInverseSurface` 保证对比度。
- 深色/AMOLED（纯黑）下渐变使用 `surfaceContainerHigh` 与 `primary/tertiary/secondary` 的低比例混合，底色由 `SurfaceLevel.page` 提供（AMOLED 纯黑）。
- 「Emoji 主色」「动态取色」「色盲/反色」通过既有 `ColorScheme` 注入自动生效（`LiquidBackdrop`、渐变 hero、卡片均读 `ColorScheme`）。

### 2.5 无障碍与大字

- 标题、站源名、标签均 `maxLines: 1, overflow: TextOverflow.ellipsis`，大数字 `FittedBox(scaleDown)`。
- 文本缩放 ≥1.6 时指标卡 2+1 堆叠；`MineRow` 内部沿用其堆叠阈值。
- 顶部按钮均为 `ExpressiveIconButton`（≥48×48 命中区、Tooltip + Semantics label）。

### 2.6 真机自查修复：浮动 dock 遮挡（DockTrailingInset）

- 真机首轮自查（`02_mine_light.png` / `03_mine_after_wait.png`，修复前）发现折叠屏内屏的右侧浮动竖 dock 压住了 Mine 页三处贴右内容：信息卡的值（「当前点播源」右端）、第三张快捷卡（直播）的右缘、运行概览最右列。
- 修复：新增 `lib/ui/widgets/dock_trailing_inset.dart`（`DockTrailingInset`，读取 `DockGutterScope.of(context)`，gutter<=0 时原样返回 `child`，否则 `Padding(right: gutter)`），只在 `mine_view.dart` 的三处右侧贴边内容外包一层（`_InfoCard` 内层第 733 行、`_QuickEntries` 第 828 行、`_MetricsCard` 第 978 行），不给整页加右留白（避免宽窗口空带与页面守卫）。
- 复测：`05_mine_light_after_fix.png` / `06_mine_light_done.png`、`10_mine_dark_amoled.png`、`13_mine_landscape.png`、`14/15_mine_outer*.png` 均无遮挡。

## 3. 新增/修改文件

新增：
- `lib/l10n/mine_r11_strings.dart`（7 语表 + `mineR11String`；键：welcome / connectivity / untested / checking / status / overview / manageSubscriptions）
- `lib/providers/mine_connectivity_providers.dart`
- `lib/ui/widgets/liquid_backdrop.dart`
- `lib/ui/widgets/dock_trailing_inset.dart`（真机自查修复）

重写：
- `lib/ui/mine/mine_view.dart`（1071 行）

未触碰：
- `mine_row.dart`、`data_hub_entry.dart`、既有设计守卫/测试（除 `itb_customization_r1_test.dart` 因主题中心单页化同步调整，见 R1.1 总报告）。

## 4. 验证

| 测试 | 结果 |
|---|---|
| `test/r1_1_mine_redesign_test.dart`（新建，8 用例：连通率口径 4 + MineView 布局 4） | PASS |
| `test/r1_1_start_flow_test.dart`（新建，5 用例） | PASS |
| `test/p5_vod_explore_r4_2_test.dart`（Mine 用例含 rawName、128ms、三快捷卡、各设置行） | PASS |
| `test/p5_vod_explore_r4_3_test.dart`（Mine 用例：计数 64、60+、secondaryContainer×3、等宽等高、直播→LiveView、无 MotionPressable 祖先） | PASS |
| `test/p11_mine_hero_metrics_test.dart`（369×1400@2.0 与 393×1400@1.0） | PASS |
| `test/l10n_coverage_test.dart` | PASS（三页 key 总数满足） |
| `test/p9_page_migration_test.dart` | PASS |
| `test/p9_1_tail_and_overlay_test.dart` | PASS |
| `test/p3_5_guard_self_test.dart` | PASS |
| `test/itb_customization_r1_test.dart` | 24 PASS |
| `test/p3_shell_keepalive_test.dart` / `test/app_smoke_test.dart` | PASS |

`flutter analyze --no-pub`（本次修改/新增文件）：无新增问题（`app_shell.dart:483` 的 `_glyphs unused_field` 为 HEAD 既有）。

汇总：12 个相关测试文件 `flutter test --no-pub` → **+164: All tests passed!**（含 R1.1 新 13 例与既有回归）。

真机证据：`docs/evidence/r1_1/`（Fold6 内屏/外屏/横屏、浅色/深色/AMOLED 截图与录屏；清单与验收项见 `docs/evidence/r1_1/device_acceptance.txt`）。真机验收结果：Mine 浅色/深色 AMOLED/横屏/外屏、主题中心单页与配色弹出菜单、首启引导三态均 PASS。

## 5. 结论

- 参考图所示结构在 MAZHA Mine 页落地（顶部液态渐变区、内嵌大状态卡、双行信息卡、三张等宽快捷卡、底部大圆角指标卡、近黑/主题化背景）：**PASS**
- 大状态卡 = 订阅源数量 + 真实连通率（未检测/检测中/百分比；失败计入分母；不默认 100%）：**PASS**（联网探测在真机走真实 HTTP；`FLUTTER_TEST` 下默认不联网，由测试 override 注入）
- 大卡整卡点击 → 订阅管理 `SubscriptionView`：**PASS**（`r1_1_mine_redesign_test` 断言 `find.byType(SubscriptionView)` + 真机 `12_subscription_view.png`）
- 原有功能入口全部保留并保持既有导航（外观/网盘/直播/数据与同步/订阅源/语言/播放设置/站源运行时诊断/影视资料来源/关于 MAZHA/TMDB 诊断行）：**PASS**
- 液态流动背景融入整页、遵循 reduce motion / TickerMode / 生命周期：**PASS**
- 浅色/深色/AMOLED/动态色/Emoji 主色适配：**PASS**（组件测试 + 真机截图；Emoji 种子按下标读取 `kEmojiPrimaryOptions` 的修复见 `MAZHA_R1_1_UI_REORGANIZATION.md`「交付补录 2」，真机 `25`–`27` 显示草莓粉主色生效）
- 真机自查修复浮动 dock 遮挡（`DockTrailingInset`）：**PASS**（修复前后截图对照）
- 参考图逐像素对比：**NOT TESTED**（原图像素级 diff 未做；结构、比例与色阶以组件测试与真机截图核对）

## 6. 补充证据（2026-12-21 晚）

- `docs/evidence/r1_1/20_returning_user_relaunch.png`：老用户冷重启直接进主界面（无首启引导）。
- `21_theme_dynamic_color.png`：主题中心「系统动态取色」开启状态（Fold6 强调色与 Material You 同源，开关前后色调相近属预期）。
- `22_emoji_picker.png`：Emoji 主色选择器（搜索 / 分类 / 网格）。
- `23_theme_emoji_primary.png`、`24_theme_emoji_applied.png`：修复前选 🍓 后主色未变（下标 bug 现场，保留作对照）。
- `25_emoji_after_fix_home.png`、`26_emoji_after_fix_home2.png`、`27_mine_emoji_theme.png`：修复重装后首页与 Mine 页主色变为草莓粉。
- `28_empty_sources_back_to_start.png`：删除全部订阅后返回触发 StartView。
- `29_readd_after_empty_start.png`：空源引导重新添加有效订阅后进入主界面。
- `30_font_menu.png`、`31_text_size_slider.png`：字体弹出菜单与文字大小 AppSlider（100%→125%）。
