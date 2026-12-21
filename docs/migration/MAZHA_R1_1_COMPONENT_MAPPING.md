# MAZHA R1.1 · 组件映射（ImageToolbox / FlClash → MAZHA）

> 任务：MAZHA-R1.1-UI-REORGANIZATION-AND-HOME-REDESIGN（m207277 / m207325 / m207910）
> 用途：记录 R1.1 新增/改写的通用组件与参考来源的逐项对应关系，以及接入点与守卫测试。
> 口径：PASS / PARTIAL / NOT TESTED

## 1. 总表

| # | 能力 | 参考来源 | MAZHA 组件 / API | 文件 | 接入点 | 测试 | 结论 |
|---|---|---|---|---|---|---|---|
| 1 | 弹出单选菜单（锚点弹出、选中即关） | FlClash 设置项下拉选择 | `showChoiceMenu<T>({context, anchorContext, options, selected, title})` + `ChoiceMenuOption<T>` + `ChoiceMenuTile<T>` | `lib/ui/widgets/choice_menu.dart` | 字体、配色方案、背景预设、Emoji 入口、图片取色来源（主题中心）；语言（Mine） | `itb_customization_r1_test`、`r1_1_mine_redesign_test`、`itb_customization_r1` 接线守卫 | PASS |
| 2 | 颜色选择行（简单变体色板） | ImageToolbox `SimpleVariants` 色板 | `AppColorSelectionRow` + `const List<int> kSimpleVariantColorList`（54 色） | `lib/ui/widgets/color_selection_row.dart` | `ThemePaletteSection` 配色元组行 | `itb_customization_r1_test`（配色元组/外观中心） | PASS |
| 3 | Emoji 主色完整选择 | ImageToolbox Emoji 主色 | `kEmojiPrimaryOptions`（约 69 项）+ `showEmojiPrimaryPicker` + `EmojiPrimaryOption` / `EmojiPrimaryCategory` | `lib/ui/widgets/emoji_catalog.dart` | `ThemeColorSourcesSection`「使用 Emoji 作为主色」 | `itb_customization_r1_test`（种子优先级）、真机截图 | PASS |
| 4 | 分段胶囊（统一形态，可横向滚动） | M3 / ImageToolbox 分段控件 | `CapsuleSegmented<T>({..., scrollable = false})` | `lib/ui/widgets/segmented_capsule.dart` | AMOLED 三档、Tab 动画、导航栏样式、横/竖导航、外观模式等 | `itb_customization_r1_test`、`p9_page_migration_test` | PASS |
| 5 | 全局统一滑条 | ImageToolbox 滑条样式 | `AppSlider` + `AppSliderTrackShape` + `appSliderTheme(ColorScheme)` | `lib/ui/widgets/app_slider.dart`；`lib/theme/app_theme.dart`（`sliderTheme:`） | 对比度、文字大小、背景透明度/模糊/角度、边框与阴影相关滑条、各设置页 | `itb_customization_r1_test`、`p3_5_guard_self_test` | PASS |
| 6 | 单页外观设置（取消二级页） | —（MAZHA 既有结构重整） | `ThemeCenterView` + `ThemeSectionCard` / `ThemePaletteSection` / `ThemeColorSourcesSection` / `ThemeAccessibilitySection` / `ThemeBackgroundSection` / `ThemeDetailsSection` | `lib/ui/theme/theme_center_view.dart`（414 行）、`lib/ui/theme/theme_center_sections.dart`（782 行） | Mine 的「外观」快捷卡与 pallet 按钮 | `itb_customization_r1_test`（单页承载）、`p9_page_migration_test` | PASS |
| 7 | 图标形状选项 | ImageToolbox 图标形状 | `AppIconShape.values`（5 种）+ `ExpressiveChip`（key `itb-icon-shape-<name>`）；`iconContainerShapeOf(context, radius: 14)` | `theme_center_view.dart`、`lib/ui/expressive/expressive_feedback.dart` / 形状辅助 | 主题中心图标形状；Mine 快捷卡图标容器 | `itb_customization_r1_test`（图标容器形状映射）、真机截图 | PASS |
| 8 | 外观相关文案 7 语 | — | `appearance_r1_strings.dart`（新增 `itb.iconShape` / `itb.iconShapeSubtitle`）、`mine_r11_strings.dart`、`start_r11_strings.dart` | `lib/l10n/` | 主题中心、Mine、开始使用 | `l10n_coverage_test` | PASS |
| 9 | Mine 页顶部液态渐变 hero | 用户参考图（MEDIA REF） | `_MineHero` + `_BrandPill` + `_HeroStatusCard`（Material+InkWell） | `lib/ui/mine/mine_view.dart` | Mine 页 | `p5_vod_explore_r4_3_test`、`p5_vod_explore_r4_2_test`、`r1_1_mine_redesign_test` | PASS |
| 10 | 整页液态流动背景 | ImageToolbox 液态/动态背景 | `LiquidBackdrop`（26s `AnimationController`；无 Timer；reduceMotion / TickerMode / 生命周期暂停） | `lib/ui/widgets/liquid_backdrop.dart` | Mine 页、开始使用页 | `r1_1_mine_redesign_test`（存在 + 主题渲染）、真机截图 | PASS |
| 11 | 连通率真实检测 | —（MAZHA 新增数据能力） | `ConnectivityProbeResult` / `ConnectivityProbe` / `ConnectivityState` / `ConnectivitySummary` / `summarizeConnectivity` / `MineConnectivityNotifier` | `lib/providers/mine_connectivity_providers.dart` | Mine 大卡右侧 | `r1_1_mine_redesign_test`（50% / 未检测 / 0% / 仅全部有结果才出百分比） | PASS |
| 12 | 首次启动「开始使用」 | —（用户要求） | `StartView` + `StartFlowState/Notifier` + `AppShell` 门控 | `lib/ui/onboarding/start_view.dart`、`lib/providers/start_flow_providers.dart`、`lib/ui/shell/app_shell.dart` | AppShell 首屏 | `r1_1_start_flow_test`（5 例）、`app_smoke_test`、`p3_shell_keepalive_test` | PASS |
| 13 | 浮动竖 dock 尾部避让（真机自查修复） | —（折叠屏内屏浮动 dock 遮挡） | `DockTrailingInset`（读 `DockGutterScope`，gutter<=0 原样返回） | `lib/ui/widgets/dock_trailing_inset.dart` | Mine 页 `_InfoCard` / `_QuickEntries` / `_MetricsCard` 三处贴右内容 | 既有 Mine 测试 + 真机对照（02/03 → 05/06） | PASS |

## 2. 逐项说明

### 2.1 ChoiceMenu（FlClash 式弹出菜单）

- 形态：设置行（`ChoiceMenuTile`）点击后，在行下方/上方贴锚点弹出菜单；菜单项 48dp 高，选中项加粗 + check；点击外部/选中自动关闭；选项过多时（由 `showMenu` 自身约束）可滚动。
- 关键参数：`AppRadius.all(16)` 圆角、`SurfaceLevel.card` 表面色、`elevation: 4`、`BoxConstraints(minWidth: 220, maxWidth: 320)`。
- 可测试性：`ChoiceMenuTile` 暴露 `ValueKey`（如 `itb-font-tile`），方便 widget 测试定位；菜单项用文字匹配。
- 迁移注意：旧的语言选择（`showExpressiveSheet` + `ListTile`）已替换为弹出菜单，语言键 `mine.language` 保持不变。

### 2.2 AppColorSelectionRow（ImageToolbox Simple Variants）

- 54 色来自 `kSimpleVariantColorList`（ARGB int 列表）。
- 参数：`colors`、`selected`（ARGB）、`onSelected(int)`、可选 `onAdd`、`addLabel`、`semanticColorPrefix`。
- 每颗色点 44–48dp 命中区；选中态：外环（primary）+ 内部 check（onPrimary）；语义标签 `颜色 #RRGGBB`。
- 与配色元组（`ColorTuple`）的接线：选中 → 写入 `setColorTuple`；「恢复默认」按钮清空 tuple。

### 2.3 Emoji 主色

- `kEmojiPrimaryOptions` 中每项 `EmojiPrimaryOption(emoji, argb, category)`；`EmojiPrimaryCategory` 分组（fruit / food / nature / animal / symbol）。
- `showEmojiPrimaryPicker(BuildContext context, {required int selectedIndex})` 返回 `Future<int?>`：选中项在 `kEmojiPrimaryOptions` 里的下标，null = 取消；选中后：
  - 主题中心「使用 Emoji 作为主色」行显示当前 Emoji；
  - `resolveAppearanceScheme` 种子优先级：emoji > 背景取色 > 图片取色 > tuple > primaryColor > 强调色 > 默认；
  - 关闭 Emoji 开关回退到配色方案（`itb_customization_r1_test` 断言）。
- 2026-12-21 修复：`lib/theme/appearance_scheme.dart` 的 `resolveAppearanceColoring` 原按 `kEmojiPrimaries`（16 项）查下标，导致选择第 17 项之后（如 🍓）静默不生效；现改按 `kEmojiPrimaryOptions`（71 项）下标取 `argb`，`itb_customization_r1_test` 补 🍓 用例。

### 2.4 CapsuleSegmented（胶囊统一）

- 统一 AMOLED 三档、配色风格、外观模式、导航栏样式、导航方向、切换动画等分段控件。
- 新增 `scrollable: bool`：水平滚动，段宽自适应不截断（长语言文案/长标签场景）。
- 与色盲/AMOLED 的联动：AMOLED 三档（关/标准/扩展）由 `appearanceR1String(s,'amoled.*')` 提供 7 语文案；色盲模拟选择同样走胶囊/菜单；`toAmoledScheme` / `toColorBlindScheme` 由既有的 `resolveAppearanceScheme` 及主题装配消费。

### 2.5 AppSlider（全局统一滑条）

- `AppSlider` 封装 `Slider`：传入 `valueLabel` 时显示数值标签；支持 `minAllowed/maxAllowed` 边界限制；`semanticLabel` 合并给读屏。
- `AppSliderTrackShape`：全圆角轨道 + 分段 tick + 圆角拇指（`BaseSliderTrackShape`），随主题 scheme 着色。
- `appTheme.dart` 通过 `sliderTheme: appSliderTheme(colorScheme)` 让所有未显式包装的原生 `Slider` 也获得同样轨道形状与配色。
- 测试：`itb_customization_r1_test` 覆盖对比度 0.60 与设置项持久化。

### 2.6 ThemeCenter 单页（结构映射）

| 旧位置 | 新位置 |
|---|---|
| `theme_center_view.dart` 入口 → push `ThemeCustomizationView` | 直接内嵌为 `ThemePaletteSection` / `ThemeColorSourcesSection` / `ThemeAccessibilitySection` / `ThemeBackgroundSection` / `ThemeDetailsSection` |
| AMOLED 三档（旧 chips） | `CapsuleSegmented<String>`（`amoled.off/standard/extended`） |
| 字体选择（旧弹层） | `ChoiceMenuTile` + `showChoiceMenu<String>` |
| 语言/配色等旧弹层 | `showChoiceMenu` |
| 边框/阴影/主屏标题/主题库 | `ThemeDetailsSection` |
| 图标形状 | `ThemeSectionCard` + `ExpressiveChip` |
| 导航栏样式 / 动画 / 玻璃 / 导航自定义 / 文字大小 / Diag | 原样保留在单页末尾（顺序：图标形状→详情→导航栏样式→切换动画→液态玻璃→导航栏自定义→字体→文字大小→诊断→页脚） |

### 2.7 Mine 页（参考图映射）

见 `docs/migration/MAZHA_MINE_PAGE_REDESIGN_R1_1.md` 第 0.1 节与第 2 节。要点：

| 参考区 | MAZHA 组件 |
|---|---|
| 顶部渐变 + 按钮 + 两行标题 + 搜索 | `_MineHero`、`ExpressiveIconButton`、`_BrandPill` |
| 内嵌深色大卡 | `_HeroStatusCard`（`Material` + `InkWell`，`fontSize: 64` 计数 + `mineR11.connectivity` 值） |
| 双行信息卡 | `_InfoCard` / `_InfoRow` |
| 三张小卡 | `_QuickEntries` / `_QuickCard`（`MotionPressable` + `secondaryContainer`） |
| 底部大圆角卡 | `_MetricsCard` / `_Metric` |
| 背景 | `LiquidBackdrop` |

### 2.8 首次启动流程

见 `docs/migration/MAZHA_FIRST_LAUNCH_FLOW.md`。组件映射：`StartView`（`LiquidBackdrop` + 渐变 hero 卡 + 输入卡片 + `ExpressiveButton` + 错误提示 + 隐私说明）；门控在 `AppShell.build` 最前。

## 3. 通用约定与守卫

- 新代码遵守 `test/support/design_guard.dart` 20 条规则：不在页面文件使用裸 `GestureDetector(`（菜单内部封装在 `choice_menu.dart`）、`TextButton(`、`showSnackBar(`、`RefreshIndicator(`、`CircularProgressIndicator(`、裸 Material 按钮、`MaterialSpringMotion.`、`HapticFeedback.`、`BorderRadius.circular(36)`、`Timer` 常驻风险等。
- 交互命中区 ≥48×48dp（IconButton 外层 `ConstrainedBox`）；图标按钮带 `Semantics` label 与 tooltip。
- 文本缩放 ≥1.6 时 Mine 指标卡 2+1 堆叠；关键文本 `maxLines: 1` + ellipsis；大数字 `FittedBox(scaleDown)`。
- reduce motion：`LiquidBackdrop` 使用 `ExpressiveSpringProfile.reduceMotionOf(context)` 停止动画并保留静态渐变；`TickerMode` 与 `AppLifecycleState` 暂停。
- l10n：Mine 页 / 主题中心 / 关于页源码内单引号 CJK 字面量由 `l10n_coverage_test.dart` 拦截；新增中文走独立 7 语表 helper（`mineR11String` / `startR11String` / `appearanceR1String`）。

## 4. 结论

- 13 项组件/能力全部落地并被测试覆盖：**PASS**
- 参考图逐像素对比：**NOT TESTED**（结构与色阶以组件测试 + 真机截图核对）
