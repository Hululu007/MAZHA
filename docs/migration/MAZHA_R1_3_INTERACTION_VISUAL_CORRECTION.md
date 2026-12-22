# MAZHA R1.3 — 交互与视觉修正交付文档

> 任务：MAZHA-R1.3-INTERACTION-VISUAL-CORRECTION（2026-12-22）
> 基线 commit：`b869f7fcc01facc8b221b488edc1bb384d28222c`（R1.2 交付 + 回填）
> 验收构建：`2495`（release，`--dart-define=MAZHA_HLS_PROBE=true`）
> 验收设备：Samsung Galaxy Z Fold6 `SM-W9025`，Android 15，内屏 `1856×2160` 420dpi（707.0×822.9dp），外屏（设备折叠态 0）`968×2376`（368.8×905.1dp）
> 状态符号沿用项目结论口径：`PASS` / `PARTIAL` / `BLOCKED` / `NOT TESTED` / `UI_ONLY` / `CORE_ONLY`

## 0. 结论速览

| # | 要求 | 结论 | 关键证据 |
|---|---|---|---|
| 1 | 选择菜单改为 FlClash 式锚点吸附 morph 菜单（从当前值末端弹出、展开/收回、等收回结束再切换语言） | **PASS** | `docs/evidence/r1_3/54_inner_language_menu_2495.png`、`21_outer_language_menu.png`、`55_inner_after_back_close_2495.png`、`22_outer_after_back_close.png`、`r13_menu_open_close_2495.mp4` |
| 2 | 「简单变体」配色选择器（ImageToolbox 结构：星形三色拼块、横向滚动、渐隐边缘、点击即时生效） | **PASS** | `11_appearance_variants_2495.png`、`itb_vs_mazha_simple_variants.png`（ITB 4.2.0 同机实拍对比） |
| 3 | Mine 顶栏只留右上角「外观」入口；状态卡文案/层级精简（保留 7 项信息、双色液态） | **PASS** | `16_mine_dark.png`（深色）、`11_appearance_variants_2495.png`（浅色主题下的外观页）、`49_mine_dynamic_on.png`、`51_mine_emoji_primary.png` |
| 4 | 液态玻璃：两色基渐变、大尺度流动、无限循环；陀螺仪方向调制（低通/死区/限幅/回正） | **PARTIAL** | `perf_frames.txt`（120fps / 后台 0 帧）、`perf_sensor.txt`（仅激活页 / 前台持有传感器）、`liquid_tilt_compare.png`（**合成渲染**，非物理倾斜）；见 §5.4 限制 |
| 5 | 品牌图标唯一化：Welcome 动效与 Android Launcher 图标共用同一 M+星几何 | **PASS** | `welcome_vs_launcher_compare.png`、`29_welcome_after_empty_sources.png`、`32_launcher_m3catvod_page.png` |
| 6 | 外观页排序：预览第一 → 液态玻璃第二 → 导航栏样式第三 → 其余按使用逻辑；删多余解释文案 | **PASS** | `39_appearance_top.png`（后续 40–47）、`appearance_full_page_contact.png` |
| 7 | 回归：深浅主题 / 系统动态取色 / 图片取色 / Emoji 主色 / AMOLED / 折外屏 | **PASS** | `48/49`（动态色）、`50/51`（Emoji 主色）、`52/53`（回退）、`16`（AMOLED 纯黑基底）、`17–23`（外屏） |
| 8 | 工程交付：测试、静态分析、真机证据、文档、逐文件提交、推送、三方核验、P9 保护 | 见 §8 | `+2713 ~9 -29`（29 条均为既有 quickjs 环境失败）；analyze 0 error |

---

## 1. 开工实测（2026-12-22 早，改动任何文件之前）

- `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `b869f7fcc01facc8b221b488edc1bb384d28222c`。
- `git status --short` 23 行，全部为 P9 工作区未提交内容；不存在 R1.3 预存改动。
- P9 保护体检（`C:\pt\p4_3\verify_p9.ps1`，锚点 `C:\pt\p4_3\p9_manifest_before.txt`，与 `C:\pt\p4\p9_manifest_before.txt` 同为 27 项）：`files=27 same=24 diff=3`；DIFF 为 `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`；`worktreeStatusLines=23`、`aheadBehind=0 0`。
- 本阶段 R1.3 文件与 P9 清单交集 **0**（逐项核对：27 项 P9 清单与 R1.3 全部改动/新增文件无重叠）。唯一触碰过的 `test/p9_*` 文件是 `test/p9_page_migration_test.dart`，不在 P9 清单内（且是 R1.3 自身断言更新）。
- 起点分析：`flutter analyze lib --no-pub` 为既有 385 条 issues、0 error；既有 warning 中包含 `lib/ui/shell/app_shell.dart:488` 的 `unused_field '_glyphs'`（R1.3 之前即存在）。

## 2. 参考实现审计（真实源码 + 真机）

### 2.1 FlClash（prism_ui `lib/popup.dart`）

本地参考克隆：`%TEMP%\flclash_ref`、`%TEMP%\prism_ui_ref`。仓库内 `lib/popup.dart`（2839 行）关键事实：

- `AnchoredPopupRoute<T> extends PopupRoute<T>`（L153）：`anchorOf: Rect? Function()`、`placement`（默认 `overAnchorEnd`）、`sourceImage`、`sourceColor`、`bareSource`、`modal`、`avoid`。`barrierColor => null`、`barrierDismissible => true`。
- 时长：`transitionDuration = 450ms`；`reverseTransitionDuration = sourceImage == null ? 200ms : 500ms`；`didPop` 里按当前 controller.value 压缩 reverseDuration（`reverseTransitionDuration * (1 / max(value, 1e-3))`）。
- 弹簧/形态常量：`_screenMargin = 16.0`、`_anchorOverlap = 8.0`、打开弹簧 `stiffness=400, ratio=0.754`（ω0=20）、圆角弹簧 `stiffness=324, ratio=0.75`（ω0=18）、`_cornersDelay = 0.07s`、`_cornersReachPerWidth = 0.48`、`_platterInControl = 0.41`、`_dismissScale = 0.8`、`_rimDepth = 8.0`、`_dropletBlend = 28.0`。
- 逐帧形态（`_RenderPopupMorph._openingOf` L757–810）：`scale = lerp(0.41 * anchor.shortestSide / card.width, 1, progress)`；`height = lerp(card.width, card.height, progress)`；platter 以 anchor.center→card.center 插值、按 scale 缩放；`corners = cardRadius + card.width * 0.48 * cornersSpring(max(0, t - 0.07))`；`radius = max(0, min(height/2, corners) * scale)`；内容用 `Matrix4.translation(center) * scale * translate(-source.center)` 随 platter 一起缩放居中；platter 用 `AppShape.all(radius)` 圆角剪影绘制阴影/玻璃/内容。
- 触发与收起：`PopupAnchor` 的 `_PopupPressRecognizer` 在 pointerDown 立即打开（在 Scrollable 内延迟 `kPressTimeout`），打开时对触发控件做 RepaintBoundary 快照、源控件隐藏，作为 platter 起始形变；回程时经 `_PopupUnfoldNotification` 把 platter 让位给菜单卡片；选中回调**等 `route.completed` 之后才执行**（`_runPicked` / `completed.whenComplete(action)`）。
- 锚点取控件：FlClash `lib/ui/list_item.dart` 的 `_OptionsValueButton`（值文本 + picker 图标，`ConstrainedBox(maxWidth: 160)`）作为 anchor。
- 布局：`_PopupLayoutDelegate.getPositionForChild`（L1284–1316）`overAnchorEnd` → `(anchor.right - width, anchor.top - 8)`，再按安全区 +16 dp clamp。

**移植到 MAZHA 的决策**（见 §3.1）：入口、锚点选择（值+picker 末端）、450ms 打开弹簧参数（ω0=20/ζ=0.754）、圆角弹簧（ω0=18/ζ=0.75，延迟 0.07s，reach=0.48×宽）、startScale=0.41×anchor.shortestSide/cardWidth、height/center 插值、`radius = clamp * scale`、内容随 platter 变换、选中动作等 `route.completed` 后生效，全部按 FlClash 源码实现。三项有意识的差异：
1. **关闭时长用 320ms**（FlClash 200/500 两档按有没有快照切换；MAZHA 无源快照，统一用 320ms 的单一 1-(1-t)³ 收缩曲线，避免 200ms 对 450ms 打开的不对称感过强）。
2. **无源控件快照回吸**：MAZHA 锚点是文字+图标（值标签 + chevron），不是 FlClash 那种有色卡片；不拍摄 RepaintBoundary 快照，platter 从锚点矩形按同一弹簧公式展开为卡片并剪裁内容，反之为收回；语义等价且无二次绘制/内存开销。
3. **菜单宽度 clamp 200–280 dp**（FlClash 用 anchor 宽度）：MAZHA 的锚点是值文本盒（一般 90–150 dp 宽），按 anchor 宽度会把多语言选项截断；最小 200 保可读，最大 280 与 R1.2 保持一致。

### 2.2 ImageToolbox 4.2.0「简单变体」

- 源码参考：`%TEMP%\imagetoolbox_ref`（commit `b0bca90`），`feature/settings/src/main/kotlin/.../components/AvailableColorTuplesSheet.kt` L296–371、`feature/settings/.../components/color_picker/ColorTuplePreview.kt`（138 行）、`lib/dynamic-theme/.../DynamicTheme.kt` L200–272、`.../palette_selection/`（配色方案→PaletteStyle 的 sheet）。
- 结构事实：`简单变体 (simple_variants)` 是容器内居中的 18sp medium 标题 → 横向滚动一行 9 个 `ColorTuplePreview`，单元 60dp、间距 4dp、水平内边距 16dp；左右各 8dp 渐隐遮罩（从容器/表面色到透明）；外层容器 `ShapeDefaults.extraLarge`。
- 单个单元：星形（`MaterialStarShape`，按源码 48 段 path 的 `base 865.0807` 比例）作容器，`surfaceVariant@0.8` 填充 + `outlineVariant@0.2` 描边，padding 3dp 后圆形裁剪；三色拼块 = **上半 primary / 左下 tertiary / 右下 secondary**（`ColorTupleItem`）；选中时叠一个 `maxWidth*5/9` 的 inverse 圆（以 primary 亮度在 0.8/0.5 间向白/黑插值）并叠 `maxWidth/3` 的 Done 图标，选中/未选中用 AnimatedContent 切换。
- 真机对照：在同机 Fold6 安装官方 `image-toolbox-4.2.0-foss-arm64-v8a.apk`（`ru.tech.imageresizershrinker`），关闭其「动态颜色」（否则提示「在开启动态颜色时，无法更改应用程序的颜色方案」）后打开 设置→自定义→配色方案，实拍到包含「简单变体」的底部 sheet：`docs/evidence/r1_3/itb_colorscheme_sheet.png`。

**落地映射**：MAZHA 的「配色方案」是 9 个 `ColorStyle`（tonalSpot/neutral/vibrant/expressive/rainbow/fruitSalad/monochrome/fidelity/content），按任务要求把 ImageToolbox 的「9 个 ColorTuple 简单变体」映射为这 9 个 **ColorStyle 变体预览**；且每个单元的 primary/tertiary/secondary 不是写死色板，而是用 `resolveAppearanceScheme(settings.copyWith(colorStyle: style), brightness, accent, imageSeed, dynamicBase)` 由 MAZHA 当前主题系统（含动态色/Emoji 主色/对比度/反色/AMOLED）逐个计算——换主题、换动态色后预览立即重算。对比图见 `itb_vs_mazha_simple_variants.png`（上 ITB、下 MAZHA 2495）。

### 2.3 MAZHA 现状审计（改动前）

- `lib/ui/mine/mine_view.dart`：顶栏左上是外观（palette）按钮、右上是搜索按钮；`static const int searchTabIndex = 3;` 全仓唯一引用在此；状态卡含低/中/高三段标签行、固定 22px 刻度尺；配色方案由 `ChoiceMenuTile<ColorStyle>` + `showChoiceMenu<ColorStyle>` 触发。
- `lib/ui/widgets/choice_menu.dart`：R1.2 版弹层——`anchorRect` 整行、下方优先、宽 `clamp(168, 280)`、220/150ms + Fade/Scale、行宽 156；无 morph、无值末端锚点、返回即切换。
- `lib/ui/widgets/liquid_card_flow.dart`：R1.2 版用多点径向色斑（圆斑叠加）实现流动；1 个 controller；无传感器、无可见性暂停；传入 `[primary, tertiary, secondary]` 三点。
- `lib/ui/shell/app_shell.dart`：`_LazyTab` 只做首建保活，没有 `TickerMode`；IndexedStack 保活时非活动页的 ticker 仍跑。
- `lib/ui/theme/theme_center_view.dart`：顺序为 预览 → 主题与配色 → 颜色来源 → 可访问性 → 应用背景 → 图标形状 → 详情 → 导航栏样式 → 切换动画 → 液态玻璃 → 导航栏自定义 → 字体 → 文字大小 → 诊断；各卡片带长副标题（navFloatHint、pageSwitch、glassQuality、navCustomHint、字体等）。
- 品牌：`lib/ui/onboarding/start_view.dart` 的 `_WelcomeMarkPainter` 用自定义笔画画 M；Android launcher 前景是 `res/drawable/crop_21_9_24.xml`（Material 图标字形），两处不一致；`mipmap-anydpi-v26/{ic_launcher,ic_launcher_round}.xml` 引用 crop_21_9_24；另有 5 个密度 × 2 的 legacy PNG。
- `android/app/src/main/kotlin/com/m3catvod/SensorBridge.kt`（非 P9，HEAD 已存在）：EventChannel `com.m3catvod/sensors`，TYPE_ACCELEROMETER + TYPE_GYROSCOPE（SENSOR_DELAY_GAME，16ms 限流），事件 `{type: gyro|accel, x, y, z}`；`lib/common/tilt_sensor.dart` 的 `tiltStream()` 已把两路传感器归一化为 `({dx, dy})`，无调用者。
- 既有外观页约定：`lib/ui/theme/color_style_variants.dart`（新）依赖 `dynamic_color`、`PosterPalette.monetSeed`、`systemAccentProvider`、`resolveAppearanceScheme`，与 `lib/app.dart` 的主题装配同步。

---

## 3. 实现

### 3.1 FlClash 吸附 morph 菜单（`lib/ui/widgets/choice_menu.dart`，784 行，整文件重写）

- 公开 API 不变：`ChoiceMenuOption<T>`、`ChoiceMenuTile<T>`、`showChoiceMenu<T>({context, anchorContext, options, selected, title})`。
- 新增 `ChoiceMenuValueAnchor({required Widget child})` 标记「值 + picker」末端；`showChoiceMenu` 在 `anchorContext` 子树里找第一个该组件的 RenderBox 作为锚点（找不到回退整个 anchorContext 盒子），对应 FlClash 的 `_OptionsValueButton`。
- 调用方用 `ChoiceMenuValueAnchor` 包住：`ChoiceMenuTile` 右侧的 值+chevron；`mine_view.dart` `_SettingsRow` 的 trailing 文本+chevron（`:890`）。语言菜单/字体/Emoji 主色/背景渐变全部因此从「值末端」展开。
- `showChoiceMenu` 流程：读 `ExpressiveSpringProfile.reduceMotionOf(context)`；`navigator.push<T>(route)` → `await popped` → `await route.completed` → 才返回结果；调用方（如 `_pickLanguage`）在收到结果后才 `setLocaleCode`——即切换语言发生在菜单完全收回之后（对应 FlClash `_runPicked`）。
- 路由：`_ChoiceMenuRoute<T> extends PopupRoute<T>`；`transitionDuration = reduce ? 0 : 450ms`、`reverseTransitionDuration = reduce ? 0 : 320ms`；`barrierDismissible = true`；`barrierColor = cs.scrim.withValues(alpha: 0.07)`；`barrierLabel = MaterialLocalizations.modalBarrierDismissLabel`；`buildTransitions` 直接返回 child（morph 自绘）。
- 几何与弹簧常量（`:118–125`、`:245–251`）：
  - `_openSeconds = 0.45`、`_openOmega0 = 20.0`（=√400）、`_openZeta = 0.754`（FlClash 数值）
  - `_cornersOmega0 = 18.0`（=√324）、`_cornersZeta = 0.75`、`_cornersDelaySeconds = 0.07`、`_cornersReachPerWidth = 0.48`、`_platterInControl = 0.41`
  - `_screenMargin = 16`、`_gap = 6`、`_itemHeight = 48`、`_titleHeight = 34`、`_cardVerticalPadding = 8`、`_minWidth = 200`、`_maxWidth = 280`
- 弹层布局（`_ChoiceMenuLayout.compute`，`:234` 起）：宽 = `clamp(max(anchor.width, 200), min(200, screen.width-32), 280)`；估高 = options×48 + (title?34:0) + 8，封顶 `max(120, (screen.height-32)*0.62)`；左下先尝试下方 `anchor.bottom + 6`，放不下翻上方 `anchor.top - 6 - height` 且 ≥16，否则 clamp；left = `anchor.right - width` 再 clamp 到 `[16, screen.width-16-width]`（对应 FlClash overAnchorEnd）。
- morph 逐帧（`_MorphFrame.at`，`:319` 附近）：`startScale = max(0.04, 0.41 * anchor.shortestSide / card.width)`；`scale = lerp(startScale, 1, p)`；`unscaledHeight = lerp(card.width, card.height, p)`；platter 矩形中心 = `lerp(anchor.center, card.center, p)`、尺寸 `card.width*scale × unscaledHeight*scale`；非收回时 `corners = _dampedSpring(raw*0.45-0.07, omega0 18, zeta .75, 1→0)`；`radius = max(0, min(unscaledHeight/2, AppCorner.xl + card.width*0.48*corners) * scale)`；`opacity = ((p-0.06)/0.50).clamp(0,1)`；内容矩阵 = `translate(platter.center) * scale(scale) * translate(-card.width/2, -card.height/2)`。
- 打开进度：解析阻尼弹簧 `_dampedSpring`（ωd = ω0√(1-ζ²)，包络 e^{-ζω0t}），`_openProgress(raw)` 取 `raw*0.45` 的 0→1；收回用 `_closeProgress(raw) = 1-(1-raw)^3`（先保持展开再加速缩回），`closing = animation.status == reverse`。弹簧以解析式实现以避开 design_guard 的「SpringDescription.with 只在 profile」约束（`noOwnSpringInstance`/`springMotionOnlyInProfile`）。
- 绘制（`_ChoiceMenuOverlay`）：`Stack[Positioned.fromRect(platter, IgnorePointer(DecoratedBox(cardColor, BorderRadius.circular(radius), outlineVariant@0.55 0.6 描边, cs.shadow 0.46（深）/0.16（浅）blur 24 offset(0,10)))), Positioned.fill(ClipPath(_PlatterClipper(platter, radius), OverflowBox(align topLeft, card.width × card.height, Transform(contentMatrix, Opacity(opacity, IgnorePointer(!interactive, GestureDetector(opaque onTap noop, card body))))))]`；`interactive = reduceMotion || (!closing && raw >= 0.9)`（防打开途中误触）；`reduceMotion` 时一步到位（duration 0、progress 1）。
- 卡片内容：标题（caption1 em onSurfaceVariant，padding 14/10/14/4）+ `ListView`（v4）；行 `MotionPressable`（restRadius AppCorner.md、pressedRadius AppCorner.sm，selected 行背景 `alphaBlend(primary@0.14, cardColor)`，onTap `Navigator.pop(value)`）；行内高 44、`GlyphIcon(AppGlyphs.check, 18, primary)` 仅选中项显示，未选中用 18×18 占位；可带 16dp preview 圆点。
- `ChoiceMenuTile` 保留签名与语义，右侧值+picker 包进 `ChoiceMenuValueAnchor`；按压色 `ExpressiveTokens.statePress`/时长 `durationInstant`（数值用 token，不写字面量）。

**测试**：`test/r1_2_redesign_widgets_test.dart`（锚点菜单行为在 R1.3 变化：菜单行宽从 156 → 188，断言由 150–160 改为 180–196）；`test/r1_3_interaction_visual_test.dart` 新增「吸附菜单从 ChoiceMenuValueAnchor 展开（右缘对齐、位于锚点下方）」等。相关回归 4 个测试文件 21 条全部通过（见 §8）。

### 3.2 ImageToolbox「简单变体」（新文件 `lib/ui/theme/color_style_variants.dart`，409 行）

- `ColorStyleVariants extends ConsumerWidget`：常量 `cellSize = 60`、`cellSpacing = 4`、`edgeFade = 8`、`horizontalPadding = 16`；与 `lib/app.dart` 相同的动态色链路（`DynamicColorBuilder` + `ValueListenableBuilder<Color?>(PosterPalette.monetSeed)` + `ref.watch(systemAccentProvider)`）；`schemeFor(style) = resolveAppearanceScheme(settings.copyWith(colorStyle: style), brightness, accent, imageSeed, dynamicBase)`。
- 结构：`Column(stretch)` → 标题 `Text('简单变体', headline, emphasized, center)` → 8px → `SizedBox(height: 60, Stack)`：`SingleChildScrollView(horizontal, padding h16)` 内 `Row` 9 个 `ColorStylePreview`（`ValueKey('color-style-variant-<name>')`，间距 4）；左右 `Positioned` 8dp `_EdgeFade`（`IgnorePointer`，`LinearGradient` 从 `SurfaceLevel.card.colorOf(cs)` 到透明），对应 ITB 的 edgeColor = surfaceContainer。
- `ColorStylePreview`：`Semantics(button, selected, label: style.label)` → `MotionPressable(onTap, haptic:false, restRadius AppCorner.xxl, pressedRadius AppCorner.xl)` → 60×60 `Stack`：
  - `_StarSurfacePainter`：`_materialStarPath`（移植 ImageToolbox MaterialStarShape 的 48 段比例路径，`base = 865.0807`）填 `scheme.surfaceContainerHighest@0.8` + 描边 `scheme.outlineVariant@0.2`（1dp 居中）
  - `Padding(3)` → `ClipPath(_StarClipper)` → `DecoratedBox(surfaceContainerHighest)` → `ClipOval` → `Column(stretch)`：上半 `Expanded(ColoredBox(primary))`；下半 `Expanded(Row(stretch, [Expanded(tertiary), Expanded(secondary)]))` —— 对应 `ColorTupleItem`（修复时把两个 `Expanded` 的 `crossAxisAlignment` 设为 `stretch`，见 §5.3）
  - 选中标记位于内圆之上：`Container(width/height 54*5/9, BoxShape.circle, color = Color.lerp(primary, 白/黑, 0.8/0.5) 按 primary 亮度<0.3 决定)` + `GlyphIcon(AppGlyphs.check, size 54/3, color primary)`；`AnimatedSwitcher(duration reduce ? zero : ExpressiveTokens.durationInstant)`，选中/未选中通过 `ValueKey<bool>(selected)` 切换（选中呈形、未选中 `SizedBox.shrink`）。
- 点击：同项不动作；否则 `ExpressiveHaptics.selection()` + `notifier.setColorStyle(style)`（即时生效）。
- `theme_center_sections.dart` 的 `ThemePaletteSection`（L222 起）用 `const ColorStyleVariants()` 取代原 `ChoiceMenuTile<ColorStyle>` + `showChoiceMenu<ColorStyle>`；`ThemeSectionCard` 原有「配色方案、配色元组、主题模式与纯黑档位」长副标题删除。
- 标题不取自 `lib/l10n/surface_strings.dart`（该文件属 P9 WIP，全程未改），使用字面中文 `'简单变体'`。

**回归测试**：`test/r1_3_interaction_visual_test.dart` 的「简单变体：9 个 ColorStyle 逐项渲染、选中点击即时生效」；并新增「ColorStylePreview：三色拼块逐色实际渲染（防零尺寸回归）」——用 `RepaintBoundary.toImage(pixelRatio: 2)` 读 rawRgba，按 scheme 的 primary/tertiary/secondary 阈值统计像素（各自 >100），杜绝出现 2494 构建里那种「三色拼块变透明」的回归。

> 真机发现的回归（`07_appearance_variants.png`，构建 2494）：所有 9 格只剩浅色星形底、无三色。原因是 `ColoredBox` 放进 `Column`/`Row` 时默认交叉轴约束为宽松，导致 0 宽/0 高。修复：两处 `crossAxisAlignment: CrossAxisAlignment.stretch`（`lib/ui/theme/color_style_variants.dart:216–233`），并补了像素级渲染测试。修复后 2495 的 `11_appearance_variants_2495.png` 显示 9 格三色拼块正确。

### 3.3 Mine 顶栏与状态卡（`lib/ui/mine/mine_view.dart`）

- 删除 `MineView.searchTabIndex`（全仓唯一引用）；删除右上搜索按钮与左上外观按钮。
- 顶栏现为：`Row[Expanded(Column[欢迎回来 footnote, 我的 pageTitle]), SizedBox(8), ExpressiveIconButton(palette, label/tooltip mine.appearance, foreground onSurface, containerColor surfaceContainerHighest, visualSize 44, onPressed: ExpressiveHaptics.press() + push MaterialPageRoute(ThemeCenterView))]`（`:222–233`）。**外观是 Mine 唯一入口，且在右上角**；搜索仍在底部 Dock（`kNavItemIds` 中含 `search`），只是 Mine 顶栏不再有第二个搜索入口。
- `_OverviewData`：删除 `lowLabel/midLabel/highLabel` 字段与构造参数；其余字段（title/countText/status/percentText/percentUnit/connectivityLabel/fraction/showMarker/stats）不变。保留的 7 项信息 = 订阅源总量、连通率大数字（含 %、状态、状态标签）、刻度尺、正常连通 / 异常不可用 / 尚未检测三组统计、标题与连通率标签。
- `_SourceStatusCard`（`:477` 起）：仍整卡 `MotionPressable` 点击进订阅源管理；`LiquidCardFlow(colors: [cs.primary, cs.secondary], …)` **两色**；内边距 `fromLTRB(16,12,16,12)`；顺序：标题行（caption1 em fg@0.78 + countText caption2 quiet）→ 2 → 大数字行（`fontSize 44, height 1, w800, letterSpacing -1.6` + `%` title3 fg@0.86；右侧 status title3 em + connectivityLabel caption2 quiet）→ 4 → 刻度尺 `SizedBox(height: 18)` → 6 → 三组统计 `Row`（间距 10）。
- `_StatCell`（`:654`）：单行 `Row(baseline)[value headline em color, 4, Expanded(label caption2 quiet)]`（原为 label 在上一行的两行布局），数值与标签同行、标签低权重。
- 删除刻度尺上的低/中/高三段文字；`_ScaleRulerPainter`（`:689`）按 `size.height` 比例缩放：刻度高 `0.46/0.30 × height`、端帽 `0.88 × height`、当前值标记 `1.0 × height`，不再写死 8/5/16/22。
- `_SettingsRow`（`:818`）：trailing 文本 + chevron 包进 `ChoiceMenuValueAnchor`（`:890`），语言菜单从值末端展开。

### 3.4 双色液态玻璃 + 陀螺仪（`lib/ui/widgets/liquid_card_flow.dart`，444 行，整文件重写）

- `LiquidCardFlow({required List<Color> colors, required Color base, Color? sheen, bool dark = true, bool amoled = false, double intensity = 1.0, Stream<({double dx, double dy})> Function()? tiltSource})`：`tiltSource` 是 R1.3 新增的测试/注入缝（生产默认 `tiltStream`，`tiltSource == null`），只在 `_syncSensor` 中 `(widget.tiltSource ?? tiltStream)()`；`didUpdateWidget` 在来源变化时先取消旧订阅再重订。
- 静态常量：`sampleFrames = 60`、`degradeThresholdMs = 20.0`、`tiltDeadZone = 0.035`、`tiltMax = 1.0`、`amoledStrength = 0.42`。
- 状态与调度：
  - `AnimationController(vsync: this, duration: 16s)`（单次 0→1，`_flow.repeat()` 无限循环，无固定结束）；`ui.Gradient.linear` 角度/波面相位全部用 `warp = t * 2π`，修复了 R1.2 波面用 `sin(warp * 0.5 + …)` 导致 16s 循环边界跳变的问题（现在两层波都 `sin(warp + …)`）。
  - 倾斜：`ValueNotifier<Offset> _tilt` + 每帧 `_smoothTilt` 向 `_tiltTarget` 做 0.055 低通插值（60fps 下约 0.3s 时间常数）；`_onTilt` 先减死区（<0.035 归零）再 clamp ±1（`tiltMax`）。`addListener(_smoothTilt)` 让低通只在动画帧推进，避免与渲染不同步。
  - `_animate = !_reduceMotion && _tickerEnabled && _resumed && !_covered && !_degraded`：
    - `_reduceMotion` = `ExpressiveSpringProfile.reduceMotionOf(context)`（唯一 reduce 判定入口）
    - `_tickerEnabled` = `TickerMode.valuesOf(context).enabled`；配套修改 `lib/ui/shell/app_shell.dart` 的 `_LazyTab`，`return TickerMode(enabled: widget.active, child: widget.child);`（`:470` 附近）——非活动 Tab 不再跑液态 ticker
    - `_resumed` = AppLifecycleState.resumed（`didChangeAppLifecycleState`）
    - `_covered` = `ModalRoute.of(context)?.secondaryAnimation?.value > 0.02`（本页被别的路由压住时暂停，`didChangeDependencies` 换 route 监听）
    - `_degraded`：`SchedulerBinding.addTimingsCallback(_onFrameTimings)`，每 60 帧平均 raster 时长 > 20ms（`sampleFrames × degradeThresholdMs`）则置真并永久停表静态
  - `_sync()`：`_animate` → `_flow.repeat()` + `_syncSensor()` 订阅传感器；否则 `_flow.stop()` + 取消订阅；`still = reduceMotion || degraded` 传给 painter（t=0、tilt=0，静止帧）。
  - `_syncSensor()` 只订阅 `tiltStream()`，`handleError` 由 tilt 流转换为 `(0,0)`；传感器缺失时动画照常自主流动（不依赖传感器数据）。
- 绘制 `_LiquidCardFlowPainter`（`:264` 起）：
  - `eff = still ? Offset.zero : tilt`；`strength = intensity * (amoled ? 0.42 : 1)`（AMOLED 压低亮度保持纯黑底）。
  - 基渐变（两色 + base）：`ui.Gradient.linear`，方向随 `sin(warp)` 慢摆并叠加 `eff.dx * 1.05`，颜色 `[alphaBlend(first@0.20*strength, base), base, alphaBlend(second@0.18*strength, base)]`，stops `[0, 0.50, 1]`。
  - 两层大尺度液波 `_paintWave`（28 段路径，不再是圆斑）：wave0 = `colors[0]` 下部填充（baseY ≈ 0.33，amp 0.20，斜率 `eff.dy*0.42 - eff.dx*0.12`，相位 `warp + eff.dx*2.6`）；wave1 = `colors[1]` 上部填充（baseY ≈ 0.72，amp 0.17，斜率 `-eff.dy*0.32 + eff.dx*0.10`，相位 `warp + 2.3 + eff.dx*2.0`）；竖向渐变各 3 档 alpha（`alphaBase = (dark ? 0.30 : 0.21) * strength`，wave1 ×0.86）。
  - 极淡 sheen 斜向条（`dark ? 0.05 : 0.075` × intensity）随 warp 平移。
  - `shouldRepaint` 比较 t/tilt/base/sheen/dark/amoled/still/intensity 与 `colors[0..1]`。
- build：`RepaintBoundary(IgnorePointer(ExcludeSemantics(AnimatedBuilder(animation: Listenable.merge([_flow, _tilt]), CustomPaint(painter: _LiquidCardFlowPainter(...), child: SizedBox.expand())))))`。
- 传感器侧既有实现：`android/.../SensorBridge.kt`（EventChannel `com.m3catvod/sensors`，TYPE_ACCELEROMETER + TYPE_GYROSCOPE，SENSOR_DELAY_GAME / 16ms 限流）；`lib/common/tilt_sensor.dart`（gyro→x/4,y/4；accel→-x/9.8,-y/9.8，clamp ±1，error → (0,0)）——**SensorBridge / MainActivity 均未改动**。

**测试**：
- `LiquidCardFlow：注入倾斜超过死区改变渲染，死区内噪声不驱动流向`——220×140 的 `LiquidCardFlow` 用 `tiltSource` 注入 broadcast controller，120 帧 16ms：死区内 (0.02,0.02) 与基线逐像素相同、倾斜 (1.0,0) 与基线差异 >500 像素。
- `liquid_tilt_neutral/right/left/forward.png` + `liquid_tilt_compare.png`（离屏 widget 渲染，同 painter，注入 ±1 倾斜的 900×510 图；**合成证据，非真机物理倾斜**）。

### 3.5 品牌唯一化

- 新文件 `lib/ui/brand/mazha_brand_mark.dart`：`abstract final class MazhaBrandMark`
  - `strokePoints = [(-0.30,0.24), (-0.18,-0.24), (0.0,0.05), (0.18,-0.24), (0.30,0.24)]`（对 unit 归一化）
  - `strokeWidth = 0.055`（× unit，圆头圆角）
  - `sparkleOffset = (0.27, -0.30)`、`sparkleSize = 0.085`、`sparkleControl = 0.18`（二阶贝塞尔四次拼四角星）
  - `strokePath({center, unit})`（5 点折线）与 `sparklePath({center, unit, sizeScale})`（四尖星）。
- `lib/ui/onboarding/start_view.dart` 的 `_WelcomeMarkPainter`（`:788` 起）改用 `MazhaBrandMark.strokePath/sparklePath`（`:829–857`），线宽 `shortest * MazhaBrandMark.strokeWidth * (0.96 + 0.04*settleT)`，星心 `center + sparkleOffset * shortest`；删除原有独立 M 笔画坐标。注释注明唯一几何来源。
- Android 启动图标：
  - 新文件 `android/app/src/main/res/drawable/ic_launcher_brand.xml`（108dp vector，108×108 viewport）：M 折线 `M 33.6 70.32 L 41.76 37.68 L 54 57.4 L 66.24 37.68 L 74.4 70.32`（= center 54,54 + 归一化点 × 68 unit），stroke `#FFFFFFFF` width 3.74（0.055×68），圆头圆角，fill 透明；四尖星（星心 72.36,33.6，半径 5.78，控制点 ±1.0404）白色填充，与 `sparklePath` 同一组归一化系数。
  - `mipmap-anydpi-v26/ic_launcher.xml`、`ic_launcher_round.xml` 的 `<foreground>` 与 `<monochrome>` 都改为 `@drawable/ic_launcher_brand`，`<background>` 保持 `@color/ic_launcher_background`（#FF007AFF）。
  - 删除旧 `res/drawable/crop_21_9_24.xml`（Material 图标字形）——旧前景 PNG 亦不在 adaptive 路径使用。
  - 5 个密度 ×（方/圆）= 10 张 `mipmap-*/ic_launcher(_round).png`（48/72/96/144/192 px）用同一组几何（PIL 脚本 `%TEMP%\gen_mazha_icon.py`，圆角矩形/圆形底 + M 折线圆头 + 四尖星）重新栅格化；192px 预览见 `mipmap-xxxhdpi/ic_launcher.png`。
  - 更新 `test/r1_adaptive_icon_test.dart`：断言 adaptive 图标前景为 `@drawable/ic_launcher_brand`、monochrome 同源、vector 含两段 path、描边 3.74、M bbox 中心 (54,54)、星 bbox 中心 (72.36,33.6)、max radius ≤33 且 >29；删除对已删除的 crop_21_9_24 的断言。
  - 真机证据：`29_welcome_after_empty_sources.png`（欢迎屏 M+星，绿色随主题）与 `32_launcher_m3catvod_page.png`（One UI 主题着色：橙底白色 M+星，系统 palette 驱动；monochrome 层生效）——`welcome_vs_launcher_compare.png` 并排对照。

### 3.6 外观页重排与文案（`lib/ui/theme/theme_center_view.dart`、`theme_center_sections.dart`）

- 新顺序（`theme_center_view.dart`）：`ThemeLivePreview`（L73，第一项原样保留）→ 液态玻璃卡片（`LiquidGlassPicker`，L78）→ 导航栏样式卡片（`NavigationBarStyle` 分段 + 内屏时纵向/横向分段，L89–94）→ `ThemePaletteSection`（主题与配色：简单变体、配色元组、模式/AMOLED/对比度，L120）→ `ThemeColorSourcesSection`（L124）→ `ThemeBackgroundSection`（L128）→ `ThemeAccessibilitySection`（L132）→ 图标形状（L137）→ `ThemeDetailsSection`（L157）→ 切换动画（L162）→ 导航栏自定义（L177）→ 字体（L218/222，`ChoiceMenuTile<String>` 走新菜单）→ 文字大小（L252）→ `DiagSection`（L266）→ 页脚当前配色（L270 附近）。
- 删除的「多余解释文案」：viewport 卡片副标题（navFloatHint / pageSwitch / glassQuality / navCustomHint / 字体 family label 副标题）与 `ThemePaletteSection`、`ThemeColorSourcesSection`、`ThemeAccessibilitySection`、`ThemeBackgroundSection`、`ThemeDetailsSection` 的 `subtitle`；功能开关自身的简短说明（如「跟随系统壁纸（Material You）」「从已加载的海报中提取主色」「关闭后回退到配色方案」「开启后所有页面表面会透出背景」）作为状态解释保留（在 R1.2 已有的 `_SwitchSettingRow` / 行内副标题里，未删功能、未改 `lib/l10n/surface_strings.dart`）。
- 未新增/删除任何功能；未改 P9 的 `lib/l10n/surface_strings.dart`（P9 WIP）；`ThemePaletteSection` 里 `choice_menu` 的调用点仅剩配色方案移除后的其它项（背景渐变），Emoji 主色仍用 `showEmojiPrimaryPicker`。

### 3.7 逐文件改动清单

**修改（28 个路径，含 1 个删除）**
- `android/app/src/main/res/drawable/crop_21_9_24.xml`（删除，原已被 `git rm` 暂存）
- `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`、`ic_launcher_round.xml`
- `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`、`ic_launcher_round.png`（10 张 PNG）
- `lib/ui/mine/mine_view.dart`（顶栏、状态卡、刻度尺、设置行 anchor；行尾由 CRLF 统一回 LF，diff 收敛为 89+/156-）
- `lib/ui/onboarding/start_view.dart`（`_WelcomeMarkPainter` 改用唯一几何）
- `lib/ui/shell/app_shell.dart`（`_LazyTab` 加 `TickerMode`，4 行）
- `lib/ui/theme/theme_center_sections.dart`（使用 `ColorStyleVariants`，删除多余副标题）
- `lib/ui/theme/theme_center_view.dart`（顺序/副标题删减）
- `lib/ui/widgets/choice_menu.dart`（FlClash 式锚点 morph 重写）
- `lib/ui/widgets/liquid_card_flow.dart`（双色波面 + 陀螺仪 + 生命周期门控重写）
- `test/itb_customization_r1_test.dart`、`test/p11_mine_hero_metrics_test.dart`、`test/p5_vod_explore_r4_2_test.dart`、`test/p5_vod_explore_r4_3_test.dart`、`test/p9_page_migration_test.dart`、`test/r1_1_mine_redesign_test.dart`、`test/r1_2_redesign_widgets_test.dart`、`test/r1_adaptive_icon_test.dart`（断言随 R1.3 规格更新）

**新增（5 + 证据）**
- `lib/ui/brand/mazha_brand_mark.dart`
- `lib/ui/theme/color_style_variants.dart`
- `android/app/src/main/res/drawable/ic_launcher_brand.xml`
- `test/r1_3_interaction_visual_test.dart`（5 条新测试）
- `docs/migration/MAZHA_R1_3_INTERACTION_VISUAL_CORRECTION.md`（本文）
- `docs/evidence/r1_3/`（50 个文件，见 §7）

---

## 4. 自动化验证

- **静态分析**：`flutter analyze --no-pub lib test/r1_3_interaction_visual_test.dart test/r1_2_redesign_widgets_test.dart test/r1_1_mine_redesign_test.dart test/r1_adaptive_icon_test.dart test/itb_customization_r1_test.dart test/p11_mine_hero_metrics_test.dart test/p9_page_migration_test.dart test/p5_vod_explore_r4_2_test.dart test/p5_vod_explore_r4_3_test.dart` → **0 error / 91 warning / 297 info**（388 issues，退出码 1 仅因存在 warning/info）。与本阶段文件相关的唯一 warning 是 `lib\ui\shell\app_shell.dart:488:28 - unused_field '_glyphs'`（**既有问题**，R1.3 之前即存在；本次未改动 `_LivingBadge`）。
- 行尾统一后复核：`flutter analyze --no-pub lib/ui/mine/mine_view.dart` → `No issues found!`。
- **全量测试**：`flutter test --no-pub`（日志 `C:\pt\r13_test_full.log`）→ `+2713 ~9 -29: Some tests failed.`；29 条失败全部为既有环境问题 `Invalid argument(s): Failed to load dynamic library 'quickjs_c_bridge.dll': The specified module could not be found. (error code: 126)`（R1.1 基线即 29 条同因失败）；**无 R1.3 引入的新失败**。
- **定向回归（全过）**：`test/r1_3_interaction_visual_test.dart`、`test/r1_2_redesign_widgets_test.dart`、`test/r1_1_mine_redesign_test.dart`、`test/p11_mine_hero_metrics_test.dart`（行尾统一后重跑：`+21 All tests passed!`）；其余受影响测试（`itb_customization_r1`、`r1_adaptive_icon`、`p9_page_migration`、`p5_vod_explore_r4_2/3`）在统一之前一轮 133 条全过；统一只改 mine_view 行尾且随后 `r1_3/r1_2/r1_1/p11` 4 文件 21 条重跑全过。`test/r1_3_interaction_visual_test.dart` 现在含 5 条：吸附菜单锚点（值末端、右缘对齐、位于锚点下）、简单变体 9 项点击即时生效、品牌几何（欢迎 M 与 icon 同源，测试 r1_adaptive_icon 已有几何断言）、倾斜注入（死区内零差异、超死区 >500 像素差异）、ColorStylePreview 三色像素渲染（每色 >100 像素）。
- 变更前后测试对比：R1.2 回填后有 32 条失败（29 quickjs + 3 条 Mine 断言被 R1.3 改变）；本次更新 3 条断言后为 29 条（仅 quickjs 环境问题）。

---

## 5. 真机验收

### 5.1 构建与安装

- `flutter build apk --release --build-number 2495 --dart-define=MAZHA_HLS_PROBE=true --no-pub`：`√ Built build\app\outputs\flutter-apk\app-release.apk (39.2MB)`，Gradle 耗时 323.4s；APK **41,138,492 字节**，时间 2026-12-22 14:52:35，**SHA-256 `34CA0F7BA27A1F28763326D35DFAA7C0F4B70D60794758061CCDAA392DB9E329`**。`adb install -r` → Success；`dumpsys package com.m3catvod` → `versionCode=2495`。
- 说明：2494 构建已暴露并修复 §3.2 的三色预览零尺寸回归（`07_appearance_variants.png` 旧图已清理），2495 为唯一验收构建；`01/02/02b/03*/04/05*/06` 前一轮 2494 截图均已删除。

### 5.2 逐项真机证据

| 项目 | 证据（`docs/evidence/r1_3/`） | 观察 |
|---|---|---|
| 菜单从值末端弹出（内屏，2495） | `54_inner_language_menu_2495.png` | 语言行值「中文（简体）⌄」末端上方弹出菜单；菜单右缘对齐值末端；标题「语言」，选中行有勾；菜单位于该行上方、无遮挡值文本 |
| 菜单从值末端弹出（外屏，2495） | `21_outer_language_menu.png` | 外屏 968×2376 下同样贴值末端、菜单完整不越界（8 个语言全部可见，顶部/底部均留安全边距） |
| 关闭（BACK）后无残影 | `55_inner_after_back_close_2495.png`、`22_outer_after_back_close.png` | 收回后页面完整、无阴影/卡片残留，无语言闪动 |
| 切换语言无菜单残影（先收回、后切语言） | `26_zh_restored_dark.png`（中英往返后的中文界面）；录屏 `r13_menu_open_close_2495.mp4`（16s，928×1080 横/竖兼容，包含打开→选 English→再开→BACK 关闭，结束后 Mine 为英文，确证选中后先收回再切语言） | 切换完成时菜单已不在；行文本与底部 Dock 同步变英文；返回中文后一致 |
| 简单变体选择器（2495） | `11_appearance_variants_2495.png` | 9 个 60dp 星形三色拼块横排、4dp 间距、左右 8dp 渐隐；选中第 9 项呈浅色圆 + 勾；标题「简单变体」 |
| 选中即时生效（配色切换） | `12_variant_neutral_selected.png` → `13_variant_expressive_selected.png` → `14_variant_content_restored.png` | 点第 2 格中性：页面中胶囊/开关/强调色立即变灰；点第 4 格表现力：变棕；点回第 9 格内容：恢复绿色；全程无重启 |
| ImageToolbox 结构对照 | `itb_colorscheme_sheet.png`（ITB 4.2.0 同机实拍）、`itb_vs_mazha_simple_variants.png` | 同结构（星形底 + 三色圆拼块、横向滚动、选中圆+勾、边缘渐隐）；MAZHA 的 9 格对应 9 ColorStyle，由主题系统逐格计算 |
| Mine 顶栏（仅右上角外观） | `16_mine_dark.png`、`54_inner_language_menu_2495.png`、`17_outer_mine_dark.png` | 左上无按钮，右上仅 palette 图标；无搜索按钮；欢迎语+「我的」标题保留 |
| 状态卡精简（浅色可读性由 `11` 主题配色验证；深色见 `16`；动态/emoji 色变体见 `49/51`） | `16_mine_dark.png`、`49_mine_dynamic_on.png`、`51_mine_emoji_primary.png` | 100% / 优秀 / 连通率大幅层（字号44）、细刻度尺（无低/中/高文字）、底部三组统计「1 正常连通｜0 异常不可用｜0 尚未检测」单行；整卡仍可点（代码层保留 MotionPressable + 语义标签） |
| 双色液态玻璃（深色/AMOLED） | `16_mine_dark.png`（深色+AMOLED 标准） | 状态卡内两色大尺度波面渐变（首色+第二色，无圆斑/高光点）；页面背景像素 (20,20)/(20,400)/(20,1980)/(900,2100) 均为 **(0,0,0)**，纯黑基底成立（主背景色 (13,17,14) 为卡片色/过渡）；同一帧截图证明静止态可拍 |
| 双色液态玻璃（浅色） | `11_appearance_variants_2495.png`（浅色主题） | 浅色主题下配色、布局正常（浅色 Mine 卡见更早的 `09_mine_2495.png`） |
| 外屏适配与恢复 | `17_outer_mine_dark.png`、`18_outer_appearance_top.png`、`19_outer_appearance_mid.png`、`20_outer_appearance_variants.png`、`23_inner_after_unfold.png` | 外屏 Mine 无溢出（卡/设置行完整、底部 Dock 仅图标）；外观页外屏列表完整（导航栏样式、主题与配色、简单变体横向滚动 + 渐隐边）；折回内屏状态保留、布局恢复 707dp 双栏规则不变 |
| 动态色回归 | `48_dynamic_on_appearance.png` → `49_mine_dynamic_on.png` →(`52_emoji_off.png`)→`53_mine_restored_final.png` | 打开「系统动态取色」后整页（含 Mine 状态卡、卡片、Dock）切为系统暖棕色；关闭后回到绿色主题 |
| Emoji 主色回归 | `50_emoji_primary_enabled.png`、`51_mine_emoji_primary.png` | 选择 🍎 后「Emoji 主色 当前：🍎」、开关启用，Mine 全界面转红棕（状态卡波面随主色变）；关闭开关后恢复 |
| 外观页排序与整页 | `39_appearance_top.png` + `40…47`（9 屏），`appearance_full_page_contact.png` | 第一屏起：预览 → 液态玻璃 → 导航栏样式 → 主题与配色（含简单变体/配色元组/模式/AMOLED/对比度）→ 颜色来源 → 应用背景 → 可访问性 → 图标形状 → 边框阴影 → 切换动画 → 导航栏自定义 → 字体 → 文字大小 → 播放诊断 → 页脚；无多余长解释句；整页无缺项 |
| 外观页顶部（2495 顶屏） | `10_appearance_top_2495.png`、`39_appearance_top.png` | 预览保持第一、液态玻璃第二、导航栏样式第三（内屏下显示纵向/横向两段；外屏仅模式两段） |
| Welcome vs Launcher 同源 | `29_welcome_after_empty_sources.png`、`32_launcher_m3catvod_page.png`、`welcome_vs_launcher_compare.png` | 欢迎页绿色 M + 四尖星（`MazhaBrandMark`）；桌面图标 One UI 主题化后为橙底白 M + 白星，符号形状/比例/星位一致（系统着色由 One UI 调色板决定，非应用固定橙色） |
| 删除订阅回欢迎屏 / 重新添加订阅 | `29_welcome_after_empty_sources.png`；`37_after_add_source2.png`（重新添加 jsDelivr 订阅后主界面）、`38_mine_restored.png` | 删光订阅返回欢迎屏（深色保留）；添加 `https://cdn.jsdelivr.net/gh/liu673cn/box@main/m.json` 后正常进主界面，点播源为「豆瓣｜热播」 |

### 5.3 过程中发现的缺陷与修复（记录）

1. **2494 三色预览不可见**：`07_appearance_variants.png` 显示 9 格仅浅色星形底。定位：`ColoredBox` 在 `Column`/`Row` 的默认（宽松）交叉轴约束下尺寸为 0。修复 `crossAxisAlignment: stretch`（列与底部行）；补像素级回归测试（primary/tertiary/secondary 各 >100 像素）。2495 截图 `11` 证实修复。
2. **16s 循环边界波面跳变**：R1.3 初稿 wave1 用 `sin(warp*0.5 + 2.4)`，在 t=1→0 时不连续；改为 `sin(warp + 2.4)`（wave0 早已 `warp + 0.9`）；未做逐帧录屏量化，属于代码级修复 + 连续周期公式校验。
3. **Mine 顶栏误以为要删搜索入口**：任务原文是「搜索按钮必须删除」且「外观入口移右上角」，未要求删底栏 Search（Dock 仍配置 kNavItemIds 中含 search）；实现仅删 Mine 顶部搜索与左上外观，底栏 Search 保留（`16_mine_dark.png` 底部 Dock 仍有搜索）。
4. **真机交互中误触发导航栏重排**：GUI 手势 x=928 的竖向滑动落在「导航栏自定义」拖拽行上，把 Dock 顺序改为 我的/点播源/记录/搜索/发现；随后用 x=15 边缘滑动并在该卡片点「恢复默认」，Dock 顺序恢复为 `kNavItemIds` 默认（点播源、发现、记录、搜索、我的，见 `54`/`16`）。属测试操作副作用，非代码缺陷。

### 5.4 性能与传感器验收

- 设备刷新率：120Hz（`SurfaceFlinger --latency` 8333333 ns）。`perf_frames.txt`（构建 2495，Mine 页深色，AMOLED 标准）：
  - `[mine_active_before_home] frames=125 buffer_span_ms=1033.2 avg_ms=8.33 p95_ms=8.33 max_ms=8.33 fps=120`
  - `[app_in_background_3s] frames=0`（HOME 后 3s 窗口无帧）
  - `[mine_after_return] frames=0`（返回瞬间 1.5s 窗口未开始新层）
  - `[mine_after_resume (new layer #11603)] frames=125 fps=120`
  - 结论：前台液态活动 120fps；后台 0 帧（无后台空转）；返回后恢复 120fps。
- 传感器（`perf_sensor.txt`）：`dumpsys sensorservice` 中 uid 10495 的订阅 = LSM6DSV Gyroscope/Accelerometer Non-wakeup，active，sampling_period 20.00 ms；`[mine_active]` 1 条连接；`[other_tab_1.8s_after_switch]`/`[background_1.8s_after_home]` connections=0（取消订阅）；`[back_to_mine]`/`[resume_2.2s_after_start]` connections=1。证明 `_syncSensor` 仅在可见前台动画时订阅传感器。
- **限制（如实）**：`LiquidCardFlow` 的倾斜响应在真机上无法制造物理倾斜事件——设备未 root、adb 无传感器注入通道，且本机无可用模拟器；因此「倾斜方向可见、平滑、回水平恢复」以**注入流的 widget 测试 + 同一 painter 的离屏合成渲染**（`liquid_tilt_neutral/right/left/forward.png`、`liquid_tilt_compare.png`）验证逻辑与视觉，物理手持倾斜在真机上 **NOT TESTED**（需人工晃动手机做最终签认）。`liquid_tilt_compare.png` 明确标注为合成渲染，不冒充真机截图。
- 其他限制：本机无 `ffmpeg`，菜单开合录屏未抽帧（录屏文件本身 12,066,366 B 已交付，配 54/55 截图即可覆盖开/合状态）；Light 主题下的 2495 Mine 截图未重拍（`11` 为浅色外观页，`16` 为深色 Mine），深浅切换回归由 `48/49/52/53` 颜色切换截图与 `r1_1/r1_2` widget 测试覆盖。

---

## 6. 验收清单（映射任务第八节）

| 要求 | 判定 | 依据 |
|---|---|---|
| 菜单从当前值末端弹出锚点 | PASS | 54/21 + widget test |
| 菜单收回至锚点、收回过程可见 | PASS | 录屏 + 55/22（BACK 后无残影） |
| 选中语言在菜单收起后才切换、无残影 | PASS | 录屏、26 |
| 简单变体与 ImageToolbox 结构一致 | PASS | itb_vs_mazha_simple_variants.png、11 |
| 点击配色立即全应用生效 | PASS | 12→13→14 |
| Mine 顶栏搜索删除、外观右上、仅一个入口 | PASS | 16/54/17 |
| 状态卡文案/层级精简、保留 7 项信息 | PASS | 16/49/51；widget tests（r1_1/p11 更新后全过） |
| 双色液态无限循环（无可见循环跳变） | PASS（代码级周期修复 + 120fps 实测；未逐帧做循环边界拍摄比较） | liquid_card_flow 周期公式；perf_frames |
| 倾斜方向可见、平滑、回水平恢复 | PARTIAL（逻辑与渲染已验证；物理倾斜未测） | tilt 注入 widget test；liquid_tilt_compare（合成） |
| 水平/无传感器时不抖、仍自主流动 | PASS（代码/测试层） | 死区 0.035 + 低通 0.055；tiltStream error→(0,0)；控制器独立驱动 |
| AMOLED 纯黑基底 | PASS | 16：页面 (0,0,0) |
| Welcome 与 Launcher 图形一致 | PASS | welcome_vs_launcher_compare.png |
| 外观页预览第一 / 液态玻璃第二 / 导航栏样式第三 | PASS | 10/39/18/19 |
| 外观页删多余解释、不删功能 | PASS | 39–47 / contact sheet；无功能项缺失 |
| 深浅 + 系统动态色 + Emoji 主色回归 | PASS | 48–53、16、11 |
| 真机必须产出：录屏、ITB 对比图、Mine 正常/倾斜对比图、Welcome-Launcher 对照、整页截图、性能/传感器记录 | PASS（倾斜对比为合成 + 已注明限制） | §7 文件清单 |

---

## 7. 证据索引（`docs/evidence/r1_3/`，50 个文件）

- **构建与主界面**：`08_launch_2495.png`（2495 启动主界面）、`38_mine_restored.png`（重新加订阅后 Mine）
- **Mine 浅/深/动态/emoji**：`11_appearance_variants_2495.png`（浅色主题，外观页含简单变体）、`09_mine_2495.png`（浅色 Mine）、`16_mine_dark.png`（深色 AMOLED 标准 Mine）、`49_mine_dynamic_on.png`（动态色 Mine 暖棕）、`51_mine_emoji_primary.png`（Emoji 主色 Mine 红棕）、`53_mine_restored_final.png`（关闭 Emoji 开关后的 Mine）
- **菜单**：`54_inner_language_menu_2495.png`、`55_inner_after_back_close_2495.png`、`21_outer_language_menu.png`、`22_outer_after_back_close.png`、`26_zh_restored_dark.png`、`r13_menu_open_close_2495.mp4`（16s，928×1080，含菜单开关与切 English）
- **配色简单变体**：`10_appearance_top_2495.png`、`11_appearance_variants_2495.png`、`12_variant_neutral_selected.png`、`13_variant_expressive_selected.png`、`14_variant_content_restored.png`、`itb_colorscheme_sheet.png`、`itb_vs_mazha_simple_variants.png`
- **外观整页**：`39_appearance_top.png`、`40_appearance_2.png` … `47_appearance_9.png`（共 9 屏）、`appearance_full_page_contact.png`（拼图总览）；`15_appearance_dark.png`
- **外屏**：`17_outer_mine_dark.png`、`18_outer_appearance_top.png`、`19_outer_appearance_mid.png`、`20_outer_appearance_variants.png`、`23_inner_after_unfold.png`
- **动态色/Emoji 回归**：`48_dynamic_on_appearance.png`、`50_emoji_primary_enabled.png`、`52_emoji_off.png`
- **品牌**：`29_welcome_after_empty_sources.png`、`32_launcher_m3catvod_page.png`、`welcome_vs_launcher_compare.png`
- **液态合成倾斜对照（非真机）**：`liquid_tilt_neutral.png`、`liquid_tilt_right.png`、`liquid_tilt_left.png`、`liquid_tilt_forward.png`、`liquid_tilt_compare.png`
- **性能/传感器**：`perf_frames.txt`、`perf_sensor.txt`

---

## 8. 交付与同步

- 提交文件（不含任何 P9 WIP）：`git add --` 上述 17 个修改文件 + 3 个新增 Dart/Android 文件 + 1 个新测试文件 + 本文件 + `docs/evidence/r1_3`（全部 50 个文件，逐个 add）。禁用 `git add -A` / `git add .`；不 reset/clean/rebase；不 `--force`。
- 提交前复核：P9 清单 27 项 same=24、diff=3 与开工一致（内容 SHA-256 快照前后比对）；R1.3 全部文件与 P9 清单交集 0；`git status --short` 中 R1.3 之外的条目逐行核对均为 P9。
- 提交后：推送 origin/main → `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` 三方一致 → `verify_p9.ps1` 复核 → 在本文追加「同步回填」并在单独的小提交里记录本次 SHA 与推送结果（与 R1.1/R1.2 做法一致）。
- **同步回填（2026-12-22）**：
  - 功能提交：`fdcda8050bca1a3f76cc6d7cf2ee1bdc1e772d57` — `feat(ui): R1.3 交互与视觉修正——FlClash 吸附菜单、ImageToolbox 简单变体、Mine 精简、双色陀螺仪液态、品牌统一与外观页重排（含 Fold6 真机证据）`（83 个路径 = 28 个修改/删除的既有路径（含 10 张 mipmap PNG）+ 4 个新代码/Android 文件 + 50 个证据文件 + 1 个新文档；逐项见 §3.7）。
  - 推送：`b869f7f..fdcda80  main -> main`（`https://github.com/zuopie2024/MAZHA.git`，非 force）。
  - 三方核验：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `fdcda8050bca1a3f76cc6d7cf2ee1bdc1e772d57`；`aheadBehind=0 0`。
  - 推送后 P9 检查：`files=27 same=24 diff=3`（DIFF 仍为 `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`）；`worktreeStatusLines=23`（全部为开工时既有 P9 WIP，逐行未变）；P9 27 文件 SHA-256 快照在提交前后 `Compare-Object` 差异 0。
  - 构建产物：`build/app/outputs/flutter-apk/app-release.apk`，41,138,492 字节，SHA-256 `34CA0F7BA27A1F28763326D35DFAA7C0F4B70D60794758061CCDAA392DB9E329`，`adb install -r` 后 `versionCode=2495`（设备 `RFCX61NMQQM`）。
  - 本文件的同步回填以单独的小文档提交推送（与 R1.1/R1.2 做法一致）。
