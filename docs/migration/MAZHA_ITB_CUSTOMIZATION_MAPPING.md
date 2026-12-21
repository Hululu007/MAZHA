# MAZHA ↔ ImageToolbox 自定义：迁移映射 · 统一主题架构 · 视觉整改清单

> 阶段：MAZHA-ITB-CUSTOMIZATION-MIGRATION-R1 · 文档 D / E / H（合并交付）
> 日期：2026-12-21（本地）
> 基线：`D:\Programs\DeepSeek Harness\ANDMD3\M3CatVod`，基线 commit `7dd1b4291000d2b51495a82f8ae2e3346bd5cb69`（= origin/main）
> ITB 快照：`C:\pt\itb\repo`，commit `4942d2edcaa0f101051bb98884edc09be939127e`
> 上游来源审计：`docs/migration/IMAGETOOLBOX_CUSTOMIZATION_SOURCE_AUDIT.md`（B）
> 迁移前现状审计：`docs/migration/MAZHA_THEME_SYSTEM_AUDIT.md`（C）

状态口径：`PASS`（已完成并在自动化测试/真机验证）· `PARTIAL`（已实现，有登记的限制/未做真机证据）· `NOT TESTED`（未验证）· `NOT MIGRATED`（登记为未迁，附理由）。

---

## 1. 逐项功能迁移映射表（D）

| # | ImageToolbox 功能（源码） | ITB 默认 / 可选 | MAZHA 落点（模型 / 字段） | MAZHA 入口与生效范围 | 状态 |
|---|---|---|---|---|---|
| 1 | `PaletteStyle` 9 种风格（`lib/dynamic-theme/.../PaletteStyle.kt:20`） | 默认 TonalSpot；Neutral / TonalSpot / Vibrant / Expressive / Rainbow / FruitSalad / Monochrome / Fidelity / Content | `enum ColorStyle` 9 值（`lib/theme/theme_style.dart`），`variant` 对应 `DynamicSchemeVariant`；旧名 `fromLegacyName` 迁移（vivid/tinted→content、soft→tonalSpot） | 外观中心「主题色」+ 自定义外观「配色方案」9 chips；`resolveColorScheme` 按 variant 生成 | PASS（R1 测试 + 真机截图 05） |
| 2 | 16 默认 ColorTuple（`ColorTupleDefaults.kt:29`）+ 自定义六槽 tuple（`ColorTuplePicker.kt:71`） | 16 主色，六槽 primary/secondary/tertiary/surface/neutralVariant/error；可增删改 | `ColorTuple`（`lib/theme/color_tuple.dart`：`fromPrimary` 按 ITB 公式派生六槽、`copyWith`、`toJson/fromJson`）；`kDefaultColorTuples` 16 项；`colorTuple` 当前 + `colorTuples` 自定义列表 | 自定义外观「配色元组」：16 默认 `_TupleSwatch` + 自定义＋彩色编辑器；长按删除自定义；「清除元组」 | PASS（R1 测试；截图 04/05） |
| 3 | Emoji 主色（`EmojiSettingItem.kt`；`AvailableColorTuplesSheet` 开关） | `useEmojiAsPrimaryColor` + emoji 索引 | `useEmojiAsPrimaryColor`、`selectedEmojiIndex`；`kEmojiPrimaries` 16 项（emoji + 主色 ARGB，`color_tuple.dart`） | 自定义外观「Emoji 主色」开关 + 16 chips | PASS（截图 08） |
| 4 | 对比度（`EnhancedSliderItem`，−1..1） | 0；滑条 steps 198 | `contrastLevel`（clamp −1..1），传入 `ColorScheme.fromSeed(contrastLevel:)` / 后处理 | 自定义外观「对比度」滑条（20 档） | PASS（截图 38 = 0.60） |
| 5 | 反色主题（`onToggleInvertColors`；`invertColors()`） | 关闭；与动态色互斥 | `invertColors`；`invertSchemeColors()` 对全部槽位 `xor 0x00FFFFFF`，`dynamicBase != null` 时不生效（`allowInvert`） | 自定义外观「可访问性 → 反色主题」 | PASS（截图 07） |
| 6 | 色盲模拟 8 型（`ColorBlindUtils.kt:108/119`） | 无；8 档可选 | `ColorBlindType` 8 值 + `kColorBlindMatrices` 8×9 矩阵 + `toColorBlindScheme` | 自定义外观「色盲模拟」8 chips（点选再点取消） | PASS（截图 06；矩阵单测） |
| 7 | 系统动态取色（`DynamicColorsSettingItem.kt:34`；SDK≥31 dynamic scheme） | 开（ITB 默认 true） | `dynamicColors`（MAZHA 默认 false，避免旧行为突变）；`DynamicColorBuilder`（`dynamic_color` 包）的 light/dark 动态 scheme 传入 `resolveColorScheme(dynamicBase:)`；旧系统回退 `systemAccentProvider` | 自定义外观「动态取色 → 系统动态取色（Material You）」；app.dart 与 theme_preview 共用 | PASS（截图 30；R1 优先级测试） |
| 8 | AllowImageMonet（`AllowImageMonetSettingItem.kt:36`；AutoContentBasedColors） | 开；动态色/背景取色占用时禁用 | `allowImageMonet`；`PosterPalette.monetSeed`（`lib/common/poster_palette.dart`，海报主色提取成功时更新）→ `resolveAppearanceColoring(imageSeed:)` 种子优先级 | 自定义外观「图片取色（Image Monet）」（海报主色） | PARTIAL：代码接线 + 单测 PASS；后续修订（缓存命中同样发布 monetSeed）。真机开启并加载海报后未观察到主色变化（截图 61→62→65）→ 真机效果未确认（NOT TESTED） |
| 9 | AMOLED 标准 + 扩展（`AmoledModeSettingItem.kt:40`；`toAmoled()` `DynamicTheme.kt:900`；扩展 `Color.kt:61` `isSurfaceColor`） | 关；标准/扩展 | `pureBlack` + `amoledExtended`（`amoledLevel` 0/1/2）；`toAmoledScheme()`（ITB 归零/降亮策略）+ `_extendAmoled()`（surface/surfaceDim/surfaceBright/surfaceContainerLowest..Highest 全 #000） | 外观中心「纯黑模式」三档 `CapsuleSegmented<int>`（关闭/标准/扩展） | PASS（截图 18/19/39；R1 测试） |
| 10 | 应用背景（`AppBackground.kt:22`；`AppBackgroundSettingItem.kt:112`；绘制 `core/ui/.../theme/AppBackground.kt:114`） | 关；Gradient/Photo；透明度 0.6；模糊 0；useBackgroundColors 关；Blur 0..32；10 张内置照片 + 自定义照片 | `AppBackgroundSettings`（`lib/theme/app_background.dart`：enabled / mode / gradient / angle / scene / transparency / blurRadius / useBackgroundColors）；76 渐变预设（`app_background_palettes.dart`，来自 ITB GradientPalette.kt）；10 内置场景（`AppBackgroundScene` 用渐变色标代替照片）；`AppBackgroundLayer` 在 `app_frame.dart` 全局铺底；`_fadeSurfaceFamily` 按 ITB withAppBackground 口径设置表面 alpha（`1 - easeOutQuad(t) * (dark ? 0.30 : 0.38)`） | 自定义外观「应用背景」：开关 / 渐变·场景分段 / 渐变下拉（76 项）/ 角度 / 场景 chips / 透明度 / 模糊 / 用背景取色作为主题主色 | PARTIAL：渐变/角度/透明度/模糊/背景取色/场景替代已实现并真机验证（截图 31–33/29）；照片模式以 10 个内置渐变场景替代，无相册选择器（未接 image_picker） |
| 11 | 边框厚度（`BorderThicknessSettingItem.kt:41`，0–1.5 dp） | 未设（-1f） | `borderWidth`（clamp 0..1.5）+ `MazhaCustomizationTokens.borderWidth`；`withAppCustomization` 给 card/dialog/bottomSheet/popupMenu 的 shape 加 `BorderSide(outlineVariant, width)` | 自定义外观「边框与阴影 → 边框厚度」 | PASS（单测断言 ThemeData；真机滑条存在；见限制） |
| 12 | 6 组阴影开关（`Shadows` 组；`DRAW_*_SHADOWS`） | 6 项 | `shadowContainer / shadowAppBar / shadowButton / shadowFab / shadowSwitch / shadowSlider` → `MazhaCustomizationTokens` | 自定义外观「边框与阴影」6 个开关 | PARTIAL：容器(elevation 2)、应用栏(scrolledUnderElevation 3)、按钮(2)、FAB(6) 接入 ThemeData；Switch/Slider 仅存 Token（M3 无 elevation 参数），页内已注明 |
| 13 | 主屏标题（`MainScreenTitleSettingItem.kt:52`） | 空（默认） | `mainScreenTitle`（trim；空→null） | 自定义外观「主屏标题」输入框；覆盖「我的」页标题（`lib/ui/mine/mine_view.dart`） | PASS（截图 23） |
| 14 | 图标形状（`IconShapeSettingItem.kt:67`；26 项 MaterialShapes） | Random | `AppIconShape` 5 值（超椭圆/圆角/切角/圆形/胶囊）；`iconContainerShapeOf(context, radius)`（`lib/theme/customization_tokens.dart`） | 自定义外观「图标形状」5 chips；消费点：Mine 快捷卡图标容器 | PARTIAL：5 种语义形状替代 ITB 26 个形状；单消费点（其它图标容器可按 Token 复用） |
| 15 | 主题库 / SavedThemes（`AppThemesSettingItem.kt:61`；`AppThemeRepositoryImpl.kt:62` 导入导出 .theme） | 可保存/应用/重命名/删除/导入导出 | `SavedAppTheme {id, name, settings}` 列表 `savedThemes`，保存在 `appearance_settings` JSON 内；`saveAppTheme / applyAppTheme / deleteAppTheme` | 自定义外观「主题库」：命名保存、chip 点选应用、移除（`onRemove`） | PARTIAL：保存/应用/删除已实现并真机验证（截图 24/25/26/27/39）；重命名与 `.theme` 文件导入导出未迁移 |
| 16 | NightMode / Font / FontScale | Light/Dark/System；字体、字号 | 既有 `themeMode / fontFamily / textScale`（外观中心控制） | 外观中心 | PASS（复用既有；截图 17） |
| 17 | 颜色切换动画（`animateAllColors(tween(300))`，`DynamicTheme.kt:414`） | 300ms 全色板补间 | 复用 `ThemeCrossFade`（旧帧淡出）+ `themeAnimationStyle: AnimationStyle.noAnimation` | 全局 | PARTIAL：保留 MAZHA 既有过渡实现（旧帧交叉淡出），未引入 300ms 逐槽位补间（与既有视觉规范动效时长一致优先） |
| 18 | 持久化（DataStore `AppearanceKeys`） | 各键独立 | `AppearanceSettings.toJson/fromJson` 单键 `appearance_settings`（SharedPreferences），R1 新字段全部入 JSON；`ColorStyle.fromLegacyName` 兼容旧存档 | 全局 | PASS（R1 测试 + 冷启动截图 29） |
| 19 | 布局组（`Layout` 组：SwitchType / SliderType / ShapeType / CornersSize / …） | — | — | — | NOT MIGRATED：属于控件形态/布局系统，非「自定义视觉」；MAZHA 有自己的形状与组件基础件规范 |
| 20 | Emoji 动态/随机/数量（`UseAnimatedEmojis / UseRandomEmojis / EmojisCount`） | — | — | — | NOT MIGRATED：静态 16 emoji 色彩近似；无动画 emoji 资源 |
| 21 | 照片背景 / 自定义照片（`Photo` 枚举 + `customPhoto`） | Coast 等 10 张 + 自定义 | 10 个内置渐变场景替代（`AppBackgroundScene`） | 同 #10 | NOT MIGRATED（替代实现见 #10） |

---

## 2. 统一主题架构（E）

### 2.1 数据流（单一状态源）

```
              ┌──────────────────────── 输入（非状态源）────────────────────────┐
              │ systemAccentProvider（旧系统壁纸强调色）                         │
              │ DynamicColorBuilder → lightDynamic / darkDynamic（Android 12+） │
              │ PosterPalette.monetSeed（ValueNotifier<Color?>，海报主色提取）   │
              └──────────────────────────────────────────────────────────────────┘
                                         │
AppearanceSettings（appearanceProvider · 唯一外观状态源 · SharedPreferences appearance_settings）
  themeMode / primaryColor(s) / colorStyle(9) / colorTuple(s) / contrastLevel /
  invertColors / colorBlindType / dynamicColors / allowImageMonet /
  useEmojiAsPrimaryColor / selectedEmojiIndex / pureBlack / amoledExtended /
  iconShape / mainScreenTitle / borderWidth / shadow*6 / appBackground /
  savedThemes / fontFamily / textScale / liquidGlassMode / …
                                         │
        lib/theme/appearance_scheme.dart：
        resolveAppearanceColoring(settings, accent, imageSeed)
          优先级：emoji 主色 → 背景取色(启用且 !dynamicColors) → 图片取色(!dynamicColors 且 imageSeed≠null)
                  → colorTuple → primaryColor → systemAccent → kDefaultPrimaryColor
        resolveAppearanceScheme(settings, brightness, accent, imageSeed, dynamicBase)
          → resolveColorScheme(..., tuple, contrastLevel, invertColors, colorBlindType,
                               pureBlack, amoledExtended, dynamicBase)
          → appBackground.enabled 时 _fadeSurfaceFamily(scheme, transparency)
        customizationTokensOf(settings) → MazhaCustomizationTokens
                                         │
        lib/theme/color_scheme.dart：resolveColorScheme → postProcessColorScheme
          dynamicBase / tuple 调色板（TonalSpot 用 DynamicScheme；其余 8 种 mcu SchemeXxx）
          / fromSeed(style.variant, contrastLevel)
            → withDynamicErrorColors → withExpressiveOnColors → withContrastingSurfaces(only light)
            → toAmoledScheme (+ _extendAmoled) → toColorBlindScheme → invertSchemeColors
            → outlineVariant = onSecondaryContainer@0.2 alphaBlend surface
                                         │
        lib/theme/app_theme.dart：buildAppTheme(colorScheme, brightness, fontFamily,
             customization: customizationTokensOf(settings), appBackgroundEnabled: …)
          ThemeData.withAppShapes → withAppSurfaces → withAppTypography → withAppCustomization
          （appBackgroundEnabled 时 scaffoldBackgroundColor = transparent）
                                         │
lib/app.dart：MaterialApp(theme, darkTheme, themeMode, themeAnimationStyle: noAnimation,
  builder: ThemeCrossFade → AppFrame(AppBackgroundLayer(settings, child)) → Stack[child, QuarkWebHost])
lib/app_frame.dart：…… → LiquidGlassHost(child: AppBackgroundLayer(settings: appearance.appBackground, child: child))
```

要点：

- **唯一状态源**：`appearanceProvider`（`AppearanceSettings`）。`systemAccentProvider`、`DynamicColorBuilder`、`PosterPalette.monetSeed` 是系统/内容输入，不存主题状态；不新增任何并行颜色状态。
- **两处消费同一解析**：`lib/app.dart` 与 `lib/ui/theme/theme_preview.dart` 都调用 `resolveAppearanceScheme`（预览用同一函数，避免“预览 ≠ 实际”）。
- **动态色优先**：`dynamicColors == true` 且系统给出 `dynamicBase` 时，tuple 不参与（`tuple: useDynamic ? null : coloring.tuple`），反色后处理也跳过（`allowInvert = dynamicBase == null`）。
- **背景与表面的关系**：`AppBackgroundLayer` 满不透明绘制渐变/场景；表面族透明化由 `_fadeSurfaceFamily` 按 ITB `withAppBackground` 口径计算（`1 - easeOutQuad(transparency) * (dark ? 0.30 : 0.38)`；`transparency` 0 → 表面全不透明，背景完全不可见；1 → 背景最多透出 30%/38%），与 ITB 一致，保证文字可读性。
- **组件消费链**：既有页面/组件通过 `Theme.of(context).colorScheme`、`SurfaceLevel.*.colorOf(cs)`、`ExpressiveColors.*(cs)`、`AppTextStyle`、`AppShape` 取值；`withAppCustomization` 把这些 Token 落到 `ThemeData`（Card/Dialog/BottomSheet/PopupMenu 描边、Card/Dialog/BottomSheet/PopupMenu/AppBar/Button/FAB elevation、AppBar scrolledUnder）。`iconContainerShapeOf(context)` 供图标容器使用。

### 2.2 新增 / 修改文件职责

| 文件 | 职责 |
|---|---|
| `lib/theme/color_tuple.dart`（新，465 行） | ColorTuple 六槽模型、ITB 派生公式（secondary/tertiary/surface/neutralVariant/error）、16 默认元组、`ColorBlindType` 8 型与矩阵、`toColorBlindScheme / invertSchemeColors / toAmoledScheme / blendWithBlack`、16 Emoji 主色 |
| `lib/theme/color_scheme.dart`（重写，388 行） | `resolveColorScheme` + `postProcessColorScheme`：tuple/动态/fromSeed 生成 → 动态 error → expressive on → 对比表面 → AMOLED（标准/扩展）→ 色盲 → 反色 → outlineVariant |
| `lib/theme/theme_style.dart`（改，125 行） | ColorStyle 9 值 + variant + 旧名迁移 + 静态兼容别名（vivid/tinted/soft）；AppIconShape 5 值 |
| `lib/theme/appearance_scheme.dart`（新，116 行） | 种子/配色解析入口（`resolveAppearanceColoring / resolveAppearanceScheme`）、表面族 alpha 透出（`_fadeSurfaceFamily`）、`customizationTokensOf` |
| `lib/theme/customization_tokens.dart`（新，160 行） | `MazhaCustomizationTokens`（borderWidth / iconShape / shadow×6）+ `withAppCustomization`（描边 + elevation 落 ThemeData）+ `iconContainerShapeOf/iconContainerShape` |
| `lib/theme/app_background.dart`（新，201 行） | `AppBackgroundSettings`（JSON/默认/copyWith clamp）、`AppBackgroundMode`、`AppBackgroundScene` 10 项、`AppBackgroundLayer` + `_BackgroundPaint`（渐变角度、透明度、模糊） |
| `lib/theme/app_background_palettes.dart`（新） | 76 组 ITB 渐变预设色标（Apache-2.0 来源声明见文件头） |
| `lib/theme/app_theme.dart`（改，81 行） | `buildAppTheme(..., customization:, appBackgroundEnabled:)` → `.withAppCustomization(...)`；背景启用时 scaffold 透明 |
| `lib/providers/app_providers.dart`（改） | 新字段 + JSON 读写 + 全部 setter + `SavedAppTheme` + `saveAppTheme/applyAppTheme/deleteAppTheme` + `amoledLevel` + `ColorStyle.fromLegacyName` |
| `lib/app.dart`（改，104 行） | `DynamicColorBuilder` + `ValueListenableBuilder<Color?>(PosterPalette.monetSeed)` + `resolveAppearanceScheme` + `customizationTokensOf` + `appBackgroundEnabled` |
| `lib/app_frame.dart`（改） | `LiquidGlassHost` 内层包 `AppBackgroundLayer(settings: appearance.appBackground, child: child)` |
| `lib/common/poster_palette.dart`（改） | 新增 `static final ValueNotifier<Color?> monetSeed`；`_publishMonet(color)` 在 `of()` 提取成功与 `cached()`/`of()` 命中缓存时都发布（microtask 延后，避开 build/layout 期间同步通知） |
| `lib/ui/theme/theme_center_view.dart`（改，660 行） | 新增「自定义外观」入口（打开 `ThemeCustomizationView`）；纯黑模式二段 → 三段（`CapsuleSegmented<int>`，key `amoled-level-segmented`，`setAmoledLevel`）；新增 7 个 R1 文案键走 `appearance_r1_strings.dart` |
| `lib/ui/theme/theme_customization_view.dart`（新，874 行） | 自定义外观页：实时预览 + 配色方案/配色元组/对比度/可访问性/Emoji 主色/动态取色/应用背景/图标形状/边框与阴影/主屏标题/主题库 |
| `lib/ui/theme/theme_preview.dart`（改，352 行） | 与 app.dart 同解析（`resolveAppearanceColoring` + `resolveColorScheme` + `DynamicColorBuilder`），预览高度 196→208（修复分屏 6px 溢出） |
| `lib/ui/mine/mine_view.dart`（改） | 标题 `mainScreenTitle ?? s.id('nav.mine')`；快捷卡图标容器形状 `iconContainerShapeOf(context, radius: 14)` |
| `lib/l10n/appearance_r1_strings.dart`（新） | 外观中心新增 7 个文案键 × 7 语言（zh/en/es/fr/ja/ko/ru）；不改 P9 WIP 的 `surface_strings.dart` |
| `test/itb_customization_r1_test.dart`（新） | R1 自动化测试 24 条（详见 §4） |

### 2.3 设计取舍（架构层）

- **ColorStyle 改名不改 ASCII**：枚举名 `ColorStyle` 保留，值集合从 4 → 9；历史名 `vivid/tinted → content`、`soft → tonalSpot`（默认 `content`，保留旧观感）。
- **DynamicScheme 口径**：`material_color_utilities` 的 `SchemeXxx` 不接受自定义调色板，因此仅 `TonalSpot` 使用 `DynamicScheme(variant: mcu.Variant.tonalSpot, primaryPalette: …, …)`；其余 8 种走 `SchemeNeutral/Vibrant/Expressive/Rainbow/FruitSalad/Monochrome/Fidelity/Content`（与 ITB 一致）。
- **AMOLED 扩展档**：`toAmoledScheme()` 落实 ITB 标准档（全槽位归零/降亮、surface=background=#000）；`_extendAmoled()` 把 8 个 surface 家族槽位压成 #000（对应 ITB `Color.toAmoled()` 渲染期扩展）。
- **主题切换过渡**：沿用 `ThemeCrossFade`（旧帧快照淡出）+ `AnimationStyle.noAnimation`，不新增第二套动画状态；R1 新色板变化会自动经过同一过渡。
- **预览一致性**：`ThemeLivePreview` 复用 `resolveAppearanceColoring` + `resolveColorScheme`，与 `app.dart` 同一函数、同一优先级。

---

## 3. 全局视觉整改清单（H）

### 3.1 实际改动（R1）

| 范围 | 改动 | 证据 |
|---|---|---|
| 全局壳层 | `app.dart` 接入 `DynamicColorBuilder` / `monetSeed` / `resolveAppearanceScheme` / `customizationTokensOf` / `appBackgroundEnabled`；`app_frame.dart` 接入 `AppBackgroundLayer` | `lib/app.dart`、`lib/app_frame.dart`、R1 守卫测试 |
| 外观中心 | 新增自定义外观入口 + 三档 AMOLED 分段；文案走 `appearance_r1_strings.dart` | `lib/ui/theme/theme_center_view.dart`、截图 03/39 |
| 自定义外观页 | 新增页（874 行），11 个分区、使用既有基础件（`ExpressiveButton / ExpressiveChip / CapsuleSegmented / GlassIconButton / GlyphIcon / AppShape / AppRadius`） | 截图 04/21/31/37 |
| 主屏 | `mine_view.dart` 标题覆盖 + 快捷卡图标容器形状；主屏标题与图标形状在「我的」生效 | 截图 15/23/28 |
| 预览 | `theme_preview.dart` 同解析；高度 196→208 修溢出 | 截图 03 |
| 持久化 | `app_providers.dart`：新字段 JSON、旧名迁移、主题库 | R1 测试、截图 29/39 |

### 3.2 逐页检查结论（Token 消费面）

- **自动随主题更新（读取 `colorScheme` / `SurfaceLevel` / `ExpressiveColors` / `AppTextStyle` / `AppShape` 的组件）**：首页（`lib/ui/home/home_view.dart`）、点播/发现（`lib/ui/explore/*`、`lib/ui/discover/*`）、搜索（`lib/ui/search_field.dart`）、详情（`lib/ui/detail/*`，含 `DetailAccent` 嵌套色）、我的（`lib/ui/mine/mine_view.dart`）、设置（`lib/ui/settings/*`）、导航 dock/侧栏（`lib/ui/navigation_dock.dart`、`lib/ui/sidebar.dart`）、基础件（`lib/ui/expressive/*`、`lib/ui/button.dart`、`lib/ui/switch.dart`、`lib/ui/input.dart`）、弹窗与底部层（`lib/ui/dialog.dart`、`lib/ui/paged_sheet.dart`、`lib/ui/side_sheet.dart`、`lib/ui/popup.dart`）、聚焦环（`lib/ui/surface.dart` 的 `FocusRing`）。真机截图 01/02/17/20/29/33/34 见主题切换对主页/我的/外观页的联动。
- **未纳入 R1 整改的硬编码颜色（审计记录，保留原因分类）**：

| 类别 | 位置 | 颜色示例 | 处理决定 |
|---|---|---|---|
| 播放器面板/主题（固定深色设计） | `lib/ui/player/panels/player_panel.dart:30-57,111`；`lib/ui/player/player_theme.dart:123-153` | `0xF2101012`、`0xFFBFC9FF`、`0xCC000000` 等 | 播放器为独立固定深色舞台（与 P9 WIP 相邻）；R1 未改，登记后续（避免与 P9 改动交叉） |
| 媒体叠层 scrim（必须固定黑/白） | `lib/ui/discover/immersive_hero.dart:262-264,344,360,442,478,499-552`；`lib/ui/player/widgets/subtitle_overlay.dart:55,73,79`；`lib/ui/player/widgets/player_stage.dart:894` | 黑白叠加 | 属图像/视频上的可读性叠层，不随主题（保留） |
| 品牌徽章（评分源品牌色） | `lib/ui/widgets/rating_badges.dart:55-62` | TMDB `0xFF01B4E4`、IMDb `0xFFF5C518` 等 | 品牌识别色（保留） |
| 主题内白色 check（彩底之上） | `lib/ui/theme/theme_center_view.dart:445,447`；`lib/ui/theme/theme_customization_view.dart:703` | `Colors.white/black` | 经 `estimateBrightnessForColor` 选择前景（保留） |
| 反馈状态胶囊固定深色底 | `lib/ui/feedback/message_capsule.dart:254-277,431,450,462` | 状态色板 | R1 未改，登记后续 |
| 状态点/语义绿 | `lib/ui/mine/mine_view.dart:423`（`0xFF4ADE80`）、`lib/ui/settings/site_runtime_view.dart:624`（`0xFF2E7D32`）、`lib/ui/widgets/status_block.dart:189`（`0xFF31E07B`） | 绿色状态色 | 语义状态色（保留；后续可收进 Token） |
| 其它既有硬编码 | `lib/ui/widgets/connected_button_group.dart:150-151`、`lib/ui/widgets/flowing_background.dart:177`、`lib/ui/theme/color_editor_dialog.dart:188,204`、`lib/ui/about/about_view.dart:90` 等 | 黑/白/遮罩 | 属黑白/透明/遮罩类，中性；不随主题（保留） |

- **结论**：R1 通过统一 `ColorScheme` + `MazhaCustomizationTokens` 让**使用主题 Token 的全部页面与组件**（含按钮、相连按钮组、弹窗、底部弹层、卡片、胶囊、标签、图标、描边、分隔线、进度条、开关、选择器）随主题切换联动；播放器固定色板与反馈胶囊等仍为硬编码，未在本轮替换（登记为后续整改项）。H 项状态：**PARTIAL**。

---

## 4. 自动化测试与验证摘要（对应 J、K）

- `test/itb_customization_r1_test.dart`（24 条，全过）：9 种风格 variant 与旧名迁移；ColorTuple 16 默认/派生确定性/JSON 往返；色盲矩阵 8 组（Achromatopsia 红→`0xFF4C4C4C`）与 alpha 保留；反色全槽位；AMOLED 标准/扩展（#000）；对比度 4.5 表达性 on 色；AppearanceSettings 默认/JSON/SharedPreferences 持久化/主题库增删应用；`resolveAppearanceScheme` 优先级（emoji/背景/图片/tuple/primary/accent）与动态色；`MazhaCustomizationTokens` 阴影/描边与 `ThemeData` 落点；`AppBackgroundSettings` 往返/clamp/`AppBackgroundLayer` widget；`ThemeCustomizationView` 全流程 widget 测试（9 风格、tuple、色盲、emoji、动态色、背景、图标形状、边框/阴影、主屏标题输入、主题库保存）；`ThemeCenterView` 三档 AMOLED 与入口；接线守卫（app.dart / app_frame / mine_view / theme_center_view / customization view / theme_preview）。
- 相关回归：`app_smoke`、`l10n_coverage`、`p3_shell_keepalive`、`p5_vod_explore_r4_3`、`p9_page_migration`、`theme_preview` 共 92 条通过；守卫 `p3_5_guard_self_test` + `p9_legacy_scan_test` 37 条通过。
- 全量 `flutter test --no-pub`：`+2687 ~9 -29`，29 条失败均为既有 `quickjs_c_bridge.dll` 缺失（p4_host_dsl / p4_js_category_filters / p4_js_http_replay / p4_js_site_client），无新增失败。
- `flutter analyze --no-pub lib test/itb_customization_r1_test.dart`：392 issues / 0 error（96 warning / 296 info，全部既有；触碰文件无新增）。
- 真机：Samsung Galaxy Z Fold6（SM-W9025，Android 15，420 dpi），Release APK versionCode 2490，最终 SHA-256 `DBCC9AD034D34F8DC3DF4EA5BD482C5F1CEEA3509C6C2C60F65F69E123DD5737`（41,036,240 B，13:06:59，含 poster_palette 修订）；截图 39 张 + 录屏 1 段 + 记录见 `docs/evidence/itb_customization_r1/`（`device_acceptance.txt`）。

## 5. 未迁 / 偏离登记（与最终报告一致）

1. 照片背景 / 自定义照片 → 10 个内置渐变场景替代（无相册选择器）。
2. Switch / Slider 阴影仅 Token 记录（M3 `Switch`/`Slider` 无 elevation 参数）。
3. 主题库不支持重命名与 `.theme` 文件导入导出。
4. 图标形状 5 种（ITB 26 种），仅 Mine 快捷卡图标容器消费。
5. 布局组（SwitchType/SliderType/ShapeType/…）不迁。
6. Emoji 动画/随机/数量不迁。
7. 颜色切换沿用 `ThemeCrossFade`，不引入 ITB 的 300ms 逐槽位补间。
8. 图片取色（PosterPalette.monetSeed → 全局种子）：已修「缓存命中不发布种子」；真机开启并加载海报后主色无可见变化（截图 61→62→65），真机效果未确认（NOT TESTED）；单测覆盖优先级。
9. 播放器固定色板与反馈胶囊硬编码颜色未在 R1 替换（见 §3.2）。
10. 应用背景 + 纯黑扩展档同时启用时，表面族 alpha 会透出背景（语义叠加），如需纯黑请关闭背景或降低透明度。

## 6. 许可

- ImageToolbox 以 Apache License 2.0 发布；许可证全文：`docs/migration/third_party/ImageToolbox-LICENSE.txt`。
- 本仓库迁移的是**算法与数据**（配色管线、16 默认 tuple、色盲矩阵、9 风格、渐变预设色标、10 场景语义），以 MAZHA Dart 代码重写；`lib/theme/app_background_palettes.dart` 文件头保留来源与许可声明。
