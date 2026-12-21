# ImageToolbox 自定义（Customization）源码审计

> 阶段：MAZHA-ITB-CUSTOMIZATION-MIGRATION-R1 · 文档 B
> 审计日期：2026-12-21（本地）
> 上游：https://github.com/T8RIN/ImageToolbox
> 审阅快照：本地浅克隆 `C:\pt\itb\repo`，`git rev-parse HEAD` = `4942d2edcaa0f101051bb98884edc09be939127e`（2026-12-21 提交）
> 许可证：Apache License 2.0（全文见 `docs/migration/third_party/ImageToolbox-LICENSE.txt`）
> 审计方式：只读查看 Kotlin 源码（不改上游）；所有行号来自本快照。

审计结论先行：ImageToolbox 的「自定义」不是单个设置页，而是由 `SettingsGroup` 描述的一组设置分组（主自定义 + 次自定义 + 布局 + 夜间 + 阴影 + 字体），由 `SettingItem` 分派到各 `XxxSettingItem` composable；其视觉核心是 `lib/dynamic-theme` 模块的一条确定性 `ColorScheme` 管线（系统动态色 → ColorTuple 调色板 → 动态 error → 表达性 on 色 → 对比表面 → AMOLED → 色盲 → 反色），加上持久化的 `AppAppearance` 快照（SavedThemes 主题库）。

---

## 1. 设置分组结构

文件：`core/settings/src/main/java/com/t8rin/imagetoolbox/core/settings/presentation/model/SettingsGroup.kt`

| 分组 | 行 | 包含设置项 |
|---|---|---|
| `PrimaryCustomization`（标题 `customization`，`initialState = true`） | L76-88 | `ColorScheme`、`DynamicColors`、`AmoledMode`、`IconShape`、`AppThemes` |
| `SecondaryCustomization` | L90-102 | `ColorBlindScheme`、`AllowImageMonet`、`BorderThickness`、`MainScreenTitle`、`AppBackground` |
| `Layout` | L104-125 | `SwitchType`、`SliderType`、`ShapeType`、`CornersSize`、`ShapeByInteractionThrottle`、`FlingType`、`OverscrollType`、`MotionDurationScale`、`OpaqueImageViewerBackground`、`UseCompactSelectors`、`DragHandleWidth`、`DialogPosition`、`CenterAlignDialogButtons`、`FabAlignment` |
| `NightMode` | L127-135 | `NightMode`（Light / Dark / System） |
| `Shadows` | L137-150 | `ContainerShadows`、`AppBarShadows`、`ButtonShadows`、`FABShadows`、`SwitchShadows`、`SliderShadows` |
| `Font` | L152-162 | `ChangeLanguage`、`ChangeFont`、`FontScale` |
| 其它（非本任务范围） | — | `ToolsArrangement`、`Presets`、`DefaultValues` 等 |

分派入口：`feature/settings/src/main/java/com/t8rin/imagetoolbox/feature/settings/presentation/components/SettingItem.kt`（`when (setting)` → 各 `XxxSettingItem(...)`，回调与下述对应）。
另有 `SettingsContent.kt` 负责把 `SettingsGroup` 组装进设置屏。

---

## 2. 逐功能源码审计

### 2.1 ColorScheme（配色方案 / 主题配色 tuple）

- 组件：`feature/settings/.../presentation/components/ColorSchemeSettingItem.kt`（`fun ColorSchemeSettingItem` L63；共 186 行）
  - `PreferenceRow(title=R.string.color_scheme, subtitle=R.string.pick_accent_color, startIcon=Icons.Outlined.PaletteBox)`；
  - `enabled = !settingsState.usesAutomaticColors`（动态色或「背景取色」开启时禁用）；
  - 点击打开 `AvailableColorTuplesSheet(...)`；`endContent` 用 72dp `MaterialStarShape` 容器展示当前 `ColorTupleItem`（`rememberAppColorTuple()`），并带小编辑图标；
  - 当 `themeStyle != PaletteStyle.TonalSpot` 时展示用 `appColorTuple.copy(secondary = primary, tertiary = primary)`（说明：非 TonalSpot 风格的次/三色不来自 tuple 的 secondary/tertiary 槽位）。
- 底部层：`core/ui/src/main/kotlin/com/t8rin/imagetoolbox/core/ui/widget/color_picker/AvailableColorTuplesSheet.kt`（`fun AvailableColorTuplesSheet` L101）
  - `EnhancedModalBottomSheet`：标题行 + 编辑（打开 `ColorTuplePicker`）+ 删除（`showConfirmDeleteDialog`）；
  - `PaletteStyleSelection`（9 种 `PaletteStyle`，回调 `onThemeStyleSelected(it.ordinal)`）；
  - `PreferenceRowSwitch` 反色（`onToggleInvertColors`）；
  - `PreferenceRowSwitch` Emoji 主色（`onToggleUseEmojiAsPrimaryColor`）；
  - 对比度滑条 `EnhancedSliderItem`：`value = themeContrastLevel`，范围 `-1f..1f`，`steps = 198`，松手时 `onUpdateThemeContrast(...)`；
  - `ColorTupleDefaults.defaultColorTuples` 横排（L211 调用点）：16 个默认色；
  - `settingsState.colorTupleList`（自定义 tuple）网格 + 添加按钮；
  - `isPickersEnabled = !useEmojiAsPrimaryColor`；若打开瞬间 `usesAutomaticColors` 变为 true 则自动收起。
- 默认值：`core/ui/.../widget/color_picker/ColorTupleDefaults.kt`（`ColorTupleDefaults` L29）
  - 16 个主色（`ColorTuple(primary = it, secondary = calculateSecondaryColor(), tertiary = calculateTertiaryColor(), surface = calculateSurfaceColor(), neutralVariant = calculateNeutralVariantColor(), error = calculateErrorColor())`）：
    `#f8130d`、`#7a000b`、`#8a3a00`、`#ff7900`、`#fcf721`、`#88dd20`、`#16B16E`、`#01a0a3`、`#005FFF`、`#fa64e1`、`#d7036a`、`#db94fe`、`#7b2bec`、`#022b6d`、`#FFFFFF`、`#000000`。
- 取色器：`core/ui/src/main/kotlin/com/t8rin/imagetoolbox/core/ui/widget/color_picker/ColorTuplePicker.kt:71`。

### 2.2 PaletteStyle（9 种配色风格）

文件：`lib/dynamic-theme/src/main/java/com/t8rin/dynamic/theme/PaletteStyle.kt:20`

```kotlin
enum class PaletteStyle { TonalSpot, Neutral, Vibrant, Expressive, Rainbow, FruitSalad, Monochrome, Fidelity, Content }
```

与 Flutter `material_color_utilities` 的 `DynamicSchemeVariant` 一一对应（Material 3 官方 9 种 dynamic scheme variant）。

### 2.3 DynamicColors（系统动态取色）

- 组件：`DynamicColorsSettingItem.kt:34` —— `PreferenceRowSwitch(startIcon = Icons.Rounded.FormatColorFill, title = dynamic_colors, subtitle = dynamic_colors_sub, checked = settingsState.isDynamicColors, onClick = toggleDynamicColors)`。
- 引擎：`DynamicTheme.kt` 的 `Context.getColorScheme(...)`（见 §3）：`dynamicColor && SDK >= 31` 时使用系统 `dynamicDarkColorScheme/dynamicLightColorScheme`（`rememberAppColorTuple` 也从系统 scheme 提取 tuple：`core/settings/.../presentation/provider/LocalSettingsState.kt:24,39`）；旧系统回退 wallpaper 颜色。

### 2.4 AllowImageMonet（图片取色 / AutoContentBasedColors）

- 组件：`AllowImageMonetSettingItem.kt:36` —— `PreferenceRowSwitch(Icons.Outlined.WaterDrop, allow_image_monet, allow_image_monet_sub, enabled = !settingsState.usesAutomaticColors, checked = settingsState.allowChangeColorByImage)`；禁用时 toast 解释原因（动态色/背景取色占用）。
- 模型：`SettingsState.allowChangeColorByImage` 默认 `true`；`UiSettingsState.kt:266` 定义 `usesAutomaticColors get() = isDynamicColors || appBackground.hasBackgroundColors`；L410-411 约束 `allowChangeColorByImage = allowChangeColorByImage && !appBackground.hasBackgroundColors`。
- 语义：允许按图片主色自适应 UI 配色（ImageToolbox 内图片内容驱动的动态配色）。

### 2.5 AmoledMode（真纯黑 + 扩展）

- 组件：`AmoledModeSettingItem.kt:40`：`PreferenceRowSwitch(checked = isAmoledMode, subtitle = isAmoledModeExtended ? extended_sub : sub)` + `AnimatedVisibility(checked)` 下的 `EnhancedButtonGroup([standard, extended])`（`onModeChange(it == 1)` → `setAmoledModeExtended`）。
- 引擎：`DynamicTheme.kt:900` `ColorScheme.toAmoled(amoledMode)`（见 §3 步骤 ⑥）。
- 扩展档：`core/ui/src/main/kotlin/com/t8rin/imagetoolbox/core/ui/theme/Color.kt:61` 的 `@Composable fun Color.toAmoled()`：当 `isAmoledMode && isAmoledModeExtended && isNightMode` 时把 surface 家族颜色（`surface`、`surfaceDim`、`surfaceBright`、`surfaceVariant`、`surfaceContainerLowest/Low/Container/High/Highest`，见 `isSurfaceColor`）渲染为纯黑/保留 alpha。即：标准档只压黑 `background/surface` 与降亮色阶；扩展档把所有表面容器一并压黑。

### 2.6 ColorBlindScheme（色盲模拟）

- 组件：`ColorBlindSchemeSettingItem.kt:57`。
- 引擎：`lib/dynamic-theme/.../ColorBlindUtils.kt:108` `enum class ColorBlindType { Protanomaly, Deuteranomaly, Tritanomaly, Protanopia, Deuteranopia, Tritanopia, Achromatomaly, Achromatopsia }`；`:119` `fun ColorScheme.toColorBlind(type?)` 用 3×3 矩阵对 scheme 每个颜色 RGB 线性变换（保留 alpha、clamp 0..1）。8 个矩阵已逐项抄入 MAZHA `lib/theme/color_tuple.dart`（`kColorBlindMatrices`）。

### 2.7 BorderThickness（容器边框厚度）

- 组件：`BorderThicknessSettingItem.kt:41`：Slider `0.0–1.5dp` 步长 `0.1` → `onValueChange = setBorderWidth`。
- 语义：容器/卡片描边宽度（`SettingsState.borderWidth`，`-1f` 表示未设置/不描边）。

### 2.8 MainScreenTitle（主屏标题）

- 组件：`MainScreenTitleSettingItem.kt:52`：文本编辑 `mainScreenTitle`，覆盖主界面顶部标题（`MainTopAppBar` 读取）。

### 2.9 AppBackground（应用背景）

- 模型：`core/settings/.../domain/model/AppBackground.kt:22` `data class AppBackground(isEnabled=false, mode=Mode.Gradient, gradient=GradientFill(), photo=Photo.Coast, customPhoto=null, transparency=0.6f, blurRadius=0, useBackgroundColors=false)`；`Mode` L39 `{Gradient, Photo}`；`Photo` L43 `{Coast, Hills, Mountains, Forest, Sunset, Desert, Arctic, CherryBlossom, Aurora, Waterfall, Custom}`；`hasBackgroundColors = isEnabled && useBackgroundColors`；`BlurRadiusRange = 0..32`。
- 组件：`AppBackgroundSettingItem.kt:112`：Switch 启用 → `EnhancedButtonGroup(Mode.entries)`；透明度滑条 `0..1`；模糊半径滑条 `0..32`（整数）；`use_background_colors` Switch；Photo 模式选 10 张内置风景（`R.raw.app_background_*`）+ Custom 自选照片。
- 渐变：`core/domain/src/main/kotlin/com/t8rin/imagetoolbox/core/domain/model/GradientFill.kt:25`（`palette`、`angle`、`type`、`centerX/centerY/radius`）与 `GradientType.kt:20`；`GradientPalette.kt`（约 70+ 预设名，如 Classic、Fire、Ocean、Viridis、Magma、Inferno、Plasma、Turbo、Twilight、Ice、Forest、Neon、Cividis、Cubehelix、Spectral、Aurora、Sunset、Copper、Rocket、Mako、Amethyst、Vaporwave、Earth、…、SoftRainbow）。MAZHA 侧已从该文件提取 76 组色标到 `lib/theme/app_background_palettes.dart`。
- 绘制：`core/ui/src/main/kotlin/com/t8rin/imagetoolbox/core/ui/theme/AppBackground.kt:114`（在主题底层绘制渐变/照片，叠加透明度与模糊）。

### 2.10 AppThemes（主题库：保存/应用/导入导出）

- 组件：`AppThemesSettingItem.kt:61`：`LazyRow` 主题预览（`AppThemePreview.kt`），点选应用、长按拖拽重排、点击「编辑」进入 `AppThemesContent`。
- 模型：`feature/settings/.../domain/model/AppTheme.kt:31` `AppThemeList(themes, selectedId)`；`AppAppearance.kt:28` 为完整外观快照（`nightMode`、`isDynamicColors`、`isAmoledMode`、`isAmoledModeExtended`、`appColorTuple`、`themeContrastLevel`、`themeStyle`、`colorBlindType`、`isInvertThemeColors`、`useEmojiAsPrimaryColor`、`emoji`、`appBackground`、`font`、`fontScale`、`borderWidth`、`iconShape`、`switchType`、`sliderType`、六个阴影开关、`shapeType`、`cornerStrength` 等）并 `applyTo(settings)` 投影回全局设置。
- 仓储：`feature/settings/.../data/AppThemeRepositoryImpl.kt:62`：`SavedThemes`（DataStore JSON）读写、`getTheme/save/rename/delete/import/export`（`.theme` 文件，JSON）。
- 编辑：`ThemeEditorContent.kt`（保存命名对话框 `ThemeNameDialog`、未保存更改确认）与 `ThemeEditorControls.kt`。

### 2.11 其它自定义项（本任务取舍对象）

- `IconShapeSettingItem.kt:67` + `core/settings/.../presentation/model/IconShape.kt:50`：`IconShape(shape, padding=4dp, iconSize=24dp)`，多种 MaterialShapes 形状（Squircle、RoundedCornerShape(15/25/35/45) 等）。
- `EmojiSettingItem.kt:58`：`useEmojiAsPrimaryColor` + `selectedEmojiIndex`（`Emoji` 列表在 core 资源/模型；MAZHA 用 16 个 emoji + 固定色彩近似替代）。
- `NightMode`：`Light / Dark / System`（MAZHA 已有 `ThemeMode` 三态）。
- `Shadows` 6 项开关：`ContainerShadows/AppBarShadows/ButtonShadows/FABShadows/SwitchShadows/SliderShadows`。
- `Font`：`ChangeLanguage`、`ChangeFont`、`FontScale`（MAZHA 已有字体/字号/语言）。
- `Layout` 组（SwitchType/SliderType/ShapeType/CornersSize/…）：属于交互控件形态，**不在本次「视觉自定义」迁移范围**（见 §5）。

---

## 3. 主题生成管线（lib/dynamic-theme）

文件：`lib/dynamic-theme/src/main/java/com/t8rin/dynamic/theme/DynamicTheme.kt`

入口：`rememberColorScheme(...)`（L616）/ `Context.getColorScheme(...)`（带 `isDarkTheme, amoledMode, colorTuple, style, contrastLevel, dynamicColor, isInvertColors, colorBlindType, dynamicColorsOverride`）。

管线（按源码顺序）：

1. **系统动态色**：`dynamicColor && SDK_INT >= 31` → `dynamicDarkColorScheme(context)` / `dynamicLightColorScheme(context)`；否则进入 tuple 调色板路径。
2. **tuple 调色板派生**（`DynamicTheme.kt:274-302`）：
   - secondary：`chroma' = (chroma / 3).coerceIn(14, 28)`，`hue` 同主色，`tone(80)`；
   - tertiary：`hue' = (hue + 60) mod 360`，`chroma' = (chroma / 2).coerceIn(20, 42)`，`tone(80)`；
   - surface：`chroma' = (chroma / 12).coerceAtMost(4)`，`tone(90)`；neutralVariant 同 surface；
   - error：`TonalPalette.fromHueAndChroma(dynamicErrorHue(), style.dynamicErrorChroma()).tone(82)`；`dynamicErrorChroma`：Neutral 56、TonalSpot 72、Expressive 76、Vibrant 80、其它 72；`dynamicErrorHue` 用分段表 `breakpoints [0,3,13,23,33,43,153,273,360] → hues [12,22,32,12,22,32,22,12]`。
   - tuple 槽位非空时直接用 `TonalPalette.fromInt(...)`（surface 槽位进 neutral 调色板，neutralVariant 槽位进 neutralVariant 调色板）。
   - `style == TonalSpot` 用自定义五个调色板构造 `DynamicScheme(variant = TONAL_SPOT, ...)`；其余 8 种走 mcu 内置 `SchemeNeutral/Vibrant/Expressive/Rainbow/FruitSalad/Monochrome/Fidelity/Content`。
3. **`withDynamicErrorColors(style, isDark, errorSeed?)`**（L795）：error hue 取 tuple.error 的 hue 或主色的动态 error hue；error tone dark 70 / light 30，onError 22/84，errorContainer 30/78，onErrorContainer 84/22；`error` 与 `errorContainer` 各 blend 0.15 到 `primary` / `primaryContainer`。
4. **`withExpressiveOnColors(isDark)`**（L819）：onPrimary/onSecondary/onTertiary 取对应 tonal palette 上对比度 ≥ 4.5 的候选 tone（dark 22→10 逐个尝试；light 96/97/98）。
5. **`withContrastingSurfaces(surfaceSeed, isDark)`**（L767，仅浅色）：按 surfaceSeed 的 hue 派生整套表面 tone：surface 97、surfaceBright 99、surfaceDim 82×1.8、ContainerLowest 100、Low 94×1.2、Container 91×1.4、High 88×1.6、Highest 85×1.8、surfaceVariant 85×1.8；chroma 上限 12。
6. **`toAmoled(amoledMode)`**（L900）：darken 策略：primary/container/tertiary/error/fixed 系 ×0.3；on* 系 ×0.1；outline/outlineVariant ×0.2；background/surface = 纯黑；其余 surfaceContainer*/inverseSurface/scrim ×0.5。（扩展档另由 §2.5 的渲染期 `Color.toAmoled()` 实现。）
7. **`toColorBlind(type?)`**（ColorBlindUtils.kt:119）：8 型矩阵。
8. **`invertColors(enabled)`**（L841）：全 scheme 槽位 `xor 0x00FFFFFF`（仅非动态色）。
9. 后处理：`outlineVariant = onSecondaryContainer @0.2 compositeOver(surface + 6dp elevation)`，`background = surface`。
10. **`animateAllColors(animationSpec = tween(300))`**（L414）：对全部槽位做 `animateColorAsState` 颜色过渡（MAZHA 已有 `ThemeCrossFade` 交叉淡出，见 MAZHA 审计）。

`DynamicTheme` 组合函数（L124 起）还负责：方向变化时重新取 tuple、`MaterialExpressiveTheme(colorScheme = rememberColorScheme(...).animateAllColors(...))`、`isInvertColors` 与 `colorBlindType` 的复合次序。

---

## 4. 持久化（DataStore）

文件：`feature/settings/src/main/java/com/t8rin/imagetoolbox/feature/settings/data/keys/AppearanceKeys.kt`

- booleans：`DYNAMIC_COLORS`、`AMOLED_MODE`、`AMOLED_MODE_EXTENDED`、`INVERT_THEME`、`USE_EMOJI_AS_PRIMARY_COLOR`、`USE_RANDOM_EMOJIS`、`USE_ANIMATED_EMOJIS`、`APP_BACKGROUND_ENABLED`、`APP_BACKGROUND_USE_COLORS`、六个 `DRAW_*_SHADOWS`；
- ints：`NIGHT_MODE`、`THEME_STYLE`、`COLOR_BLIND_TYPE`、`ICON_SHAPE`、`SELECTED_EMOJI_INDEX`、`APP_BACKGROUND_BLUR_RADIUS`、`SWITCH_TYPE`、`SLIDER_TYPE`；
- floats：`BORDER_WIDTH`、`FONT_SCALE`、`APP_BACKGROUND_TRANSPARENCY`；
- strings：`APP_COLOR_TUPLE`（JSON ColorTuple）、`APP_BACKGROUND_MODE`、`APP_BACKGROUND_GRADIENT`、`APP_BACKGROUND_PHOTO`、`APP_BACKGROUND_PHOTO_DATA`、`SELECTED_FONT`、`SHAPES_TYPE`；
- 另有 `SettingsState.kt:36` 默认值（`themeStyle` 默认 TonalSpot、`isDynamicColors` 默认 true、`allowChangeColorByImage` 默认 true、`borderWidth = -1f` 等）与 `UiSettingsState.kt` 的派生约束（`usesAutomaticColors`、`allowChangeColorByImage` 门控）。

---

## 5. 迁移取舍（把 ITB 语义映射到 MAZHA，而非照搬组件）

| ITB 能力 | MAZHA R1 处理 |
|---|---|
| 9 种 PaletteStyle | **迁移**：`ColorStyle` 扩为 9 值枚举（`lib/theme/theme_style.dart`），`lib/theme/color_scheme.dart` 管线按 variant 生成 |
| 16 默认 tuple + 自定义 tuple / 对比度 / 反色 / 色盲 / Emoji 主色 | **迁移**：`lib/theme/color_tuple.dart`（ColorTuple、16 默认、派生、8 色盲矩阵、Emoji 主色 16 项）+ 自定义页「配色方案 / 配色元组 / 对比度 / 可访问性 / Emoji 主色」 |
| DynamicColors（系统） | **迁移**：`dynamic_color` 包的 `DynamicColorBuilder`（app.dart）→ `resolveAppearanceScheme`，旧系统回退 `systemAccentProvider` |
| AllowImageMonet | **适配迁移**：MAZHA 无 image_picker，改用 `PosterPalette.monetSeed`（海报主色提取，`lib/common/poster_palette.dart`），开关 `allowImageMonet` 控制是否参与种子优先级 |
| AmoledMode 两档 | **迁移**：`pureBlack` + `amoledExtended`（`AppearanceSettings.amoledLevel` 0/1/2）；`toAmoledScheme` 标准档，扩展档把全部 surface* 压成纯黑；外观页提供三段选择 |
| BorderThickness 0–1.5 | **迁移**：`customization_tokens.dart`（`MazhaCustomizationTokens.borderWidth`），并注入 `ThemeData` 的 card/dialog/bottomSheet/popupMenu shape 描边 |
| 6 个阴影开关 | **迁移（Token）**：写入 `MazhaCustomizationTokens`；容器/应用栏/按钮/FAB 的 elevation 已接入，开关/滑块当前仅存 Token（见最终报告「限制」） |
| MainScreenTitle | **迁移**：`mainScreenTitle` 覆盖「我的」页面标题（mine_view） |
| AppBackground（渐变/照片、透明度 0–32 模糊、背景取色） | **部分迁移**：启用/渐变 76 预设/角度/透明度/模糊（`ImageFiltered`）/10 个内置场景（代替照片，不接系统相册）/背景取色 → 种子；`AppBackgroundLayer` 在 `app_frame.dart` 全局铺底，页面表面族 alpha 按 `1 - easeOutQuad(t) * (dark ? 0.30 : 0.38)` 透出背景 |
| AppThemes 主题库 | **迁移（适配）**：`SavedAppTheme` 列表在 `AppearanceSettings.savedThemes`（随 `appearance_settings` 持久化），支持保存/应用/删除；不做 `.theme` 文件导入导出（本阶段未接文件选择器） |
| IconShape | **迁移（适配）**：`AppIconShape` 5 种（超椭圆/圆角/切角/圆形/胶囊）；`iconContainerShapeOf` 接入 Mine 快捷卡图标容器（其它图标容器可按同一 Token 复用） |
| Font / FontScale / NightMode | **已有能力复用**（字体、字号、主题模式）；不重复迁移 |
| Layout 组（SwitchType/SliderType/ShapeType/…） | **不迁移**：属于控件形态系统，超出「自定义视觉」范围，且 MAZHA 的设计规范有自己的形状/动效 Token（见最终报告「偏离/未迁清单」） |
| 背景照片模式 / 自定义照片、Emoji 动态表情动画、随机表情 | **未迁移**（无系统相册选择器依赖；用内置场景与静态 Emoji 色彩近似），已登记 |

---

## 6. 源码证据索引（本快照）

| 主题 | 文件 |
|---|---|
| 设置分组 | `core/settings/src/main/java/com/t8rin/imagetoolbox/core/settings/presentation/model/SettingsGroup.kt` |
| 设置分派 | `feature/settings/src/main/java/com/t8rin/imagetoolbox/feature/settings/presentation/components/SettingItem.kt` |
| ColorScheme 组件 | `feature/settings/.../presentation/components/ColorSchemeSettingItem.kt:63` |
| ColorScheme 弹层/默认值/取色器 | `core/ui/.../widget/color_picker/AvailableColorTuplesSheet.kt:101,211`；`ColorTupleDefaults.kt:29`；`ColorTuplePicker.kt:71` |
| 各自定义设置项 | `feature/settings/.../presentation/components/DynamicColorsSettingItem.kt:34`、`AmoledModeSettingItem.kt:40`、`AllowImageMonetSettingItem.kt:36`、`ColorBlindSchemeSettingItem.kt:57`、`BorderThicknessSettingItem.kt:41`、`MainScreenTitleSettingItem.kt:52`、`AppBackgroundSettingItem.kt:112`、`AppThemesSettingItem.kt:61`、`IconShapeSettingItem.kt:67`、`EmojiSettingItem.kt:58` |
| 主题引擎 | `lib/dynamic-theme/src/main/java/com/t8rin/dynamic/theme/DynamicTheme.kt:124,274-302,414,502,616,767,795,819,841,900`；`PaletteStyle.kt:20`；`ColorBlindUtils.kt:108,119` |
| AMOLED 扩展 | `core/ui/src/main/kotlin/com/t8rin/imagetoolbox/core/ui/theme/Color.kt:61` |
| 背景模型/绘制 | `core/settings/.../domain/model/AppBackground.kt:22,39,43`；`core/domain/.../model/GradientFill.kt:25`；`GradientType.kt:20`；`core/ui/.../theme/AppBackground.kt:114` |
| 主题库 | `feature/settings/.../domain/model/AppTheme.kt:31`；`AppAppearance.kt:28`；`feature/settings/.../data/AppThemeRepositoryImpl.kt:62` |
| 状态与键 | `core/settings/.../domain/model/SettingsState.kt:36`；`feature/settings/.../data/keys/AppearanceKeys.kt`；`core/settings/.../presentation/provider/LocalSettingsState.kt:24,39` |

---

## 7. 许可证与来源声明

- ImageToolbox 采用 Apache License 2.0；本仓库 `docs/migration/third_party/ImageToolbox-LICENSE.txt` 保留许可证全文。
- 迁移的是**行为/算法**（配色管线、16 默认 tuple、色盲矩阵、9 种 PaletteStyle、渐变预设色标、语义分类），以 MAZHA 自己的 Dart 代码重写，未复制上游 Compose UI 组件；渐变 preset 名与色标来自 `GradientPalette.kt`（已在 `lib/theme/app_background_palettes.dart` 文件头声明 Apache-2.0 来源）。
- 上游快照 commit：`4942d2edcaa0f101051bb98884edc09be939127e`。
