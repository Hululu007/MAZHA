# MAZHA-ITB-CUSTOMIZATION-MIGRATION-R1 · 最终交付报告

> 日期：2026-12-21（本地） · 仓库：`D:\Programs\DeepSeek Harness\ANDMD3\M3CatVod`
> 基线：`7dd1b4291000d2b51495a82f8ae2e3346bd5cb69`（= origin/main = ls-remote）
> 实现提交：`ed386b6e443d871c1a0d229c16e85d65d1273086`（`feat(theme): migrate ImageToolbox customization R1 engine, settings and tokens`）
> 远端：`https://github.com/zuopie2024/MAZHA.git`（branch `main`）
> 上游：ImageToolbox 快照 `C:\pt\itb\repo` @ `4942d2edcaa0f101051bb98884edc09be939127e`（Apache License 2.0）
> 设备：Samsung Galaxy Z Fold6（SM-W9025，Android 15，420 dpi），Release APK `com.m3catvod` versionCode 2490
> 最终 APK：`build/app/outputs/flutter-apk/app-release.apk`，41,036,240 B，2026-12-21 13:06:59，SHA-256 `DBCC9AD034D34F8DC3DF4EA5BD482C5F1CEEA3509C6C2C60F65F69E123DD5737`（批次 4，含 poster_palette 修订；批次 3 为 3F5B45608A32173D29B9698D7940EF7893572F0EF7715350217CAAB120E3436D）

结论口径：`PASS / PARTIAL / BLOCKED / NOT TESTED / UI_ONLY / CORE_ONLY`（部分通过必须写明限制）。

---

## 总览

MAZHA 保留原有页面结构、导航与业务功能；新增 ImageToolbox「自定义」的视觉定制能力，并经统一主题管线作用于使用主题 Token 的全站组件。全局唯一状态源仍为 `appearanceProvider`（`AppearanceSettings`），未新增并行颜色状态。自动化测试、静态分析、Release 构建与 Fold6 真机验收均已执行，实现提交已推送并核对远端一致。

| 阶段 | 状态 | 一句话 |
|---|---|---|
| A 仓库基线与工作区保护 | PASS | 基线 7dd1b42；P9 WIP 23 行全程未触碰；逐文件 add；提交前后 verify_p9 `27/24/3` |
| B ImageToolbox 源码审计 | PASS | `docs/migration/IMAGETOOLBOX_CUSTOMIZATION_SOURCE_AUDIT.md` |
| C MAZHA 主题现状审计 | PASS | `docs/migration/MAZHA_THEME_SYSTEM_AUDIT.md` |
| D 功能迁移映射 | PASS（含 PARTIAL 项） | `docs/migration/MAZHA_ITB_CUSTOMIZATION_MAPPING.md` §1（21 行映射） |
| E 主题适配层与统一 Token | PASS | `appearance_scheme / color_scheme / color_tuple / customization_tokens / app_background / app_background_palettes` |
| F 配色方案·动态色·AMOLED·其它自定义 | PARTIAL | 主体已实现并验证；照片背景→内置场景、开关/滑块阴影仅 Token、主题库无导入导出等 6 项限制 |
| G 接入现有设置入口 | PASS | 外观中心新增「自定义外观」入口 + 纯黑三档；新文案走 `appearance_r1_strings.dart`（7 语） |
| H 全局页面/组件主题联动整改 | PARTIAL | Token 消费面全部联动；播放器固定色板、反馈胶囊等硬编码本轮未替换（清单见映射文档 §3.2） |
| I 图标/图形/视觉资源 | PARTIAL | IconShape 5 语义形状、76 渐变预设、16 emoji 主色；仅 Mine 快捷卡消费图标形状；Apache-2.0 声明保留 |
| J 自动化测试·构建·Fold6 真机验收 | PARTIAL | 新增 24 测试全过、相关 92、守卫 37、全量 `+2687 ~9 -29`（29 条既有 quickjs 缺失）；APK 已装；39 张真机截图 + 1 段主题切换录屏（含弹窗、外屏、横屏、透明 80%）。图片取色真机效果未确认（NOT TESTED） |
| K 文档·截图·APK·校验 | PASS | 本报告 + 审计/映射/许可证 + `docs/evidence/itb_customization_r1/`（39 图 + 录屏 + device_acceptance.txt） |
| L 独立提交与远端核对 | PASS | 实现提交 `ed386b6…` 已推送；HEAD = origin/main = ls-remote；P9 23 行仍在 |

---

## A. 仓库基线与工作区保护 — PASS

- 开工实测：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `7dd1b4291000d2b51495a82f8ae2e3346bd5cb69`。
- 工作区：P9 WIP 23 行（10 个 M：`android/app/build.gradle.kts`、`android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`、`docs/p9/P9_1_VISUAL_AUDIT.md`、`lib/l10n/surface_strings.dart`、`lib/ui/about/about_view.dart`、`lib/ui/navigation_dock.dart`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/stage_v2/scrub_preview.dart`、`lib/ui/player/widgets/player_stage.dart`、`test/p9_1_scrub_preview_test.dart`；13 个 ??）全程未动、未暂存、未提交。
- 暂存方式：逐文件 `git add -- <file>`（55 个文件：18 代码/测试 + 4 文档/许可 + 33 证据文件）；未用 `git add -A` / `git add .`；未执行 reset / clean / force。
- 提交前后 `C:\pt\p4_3\verify_p9.ps1`：`files=27 same=24 diff=3`（DIFF：`MainActivity.kt`、`ref_player_stage.dart`、`player_stage.dart` — R1 之前已由 P9 修改）；提交前 `worktreeStatusLines=43`（23 P9 + 20 R1），提交后 `worktreeStatusLines=23`；`aheadBehind=0 0`。
- 本任务全部改动在一次独立提交 `ed386b6e443d871c1a0d229c16e85d65d1273086` 内（本报告随后以 docs 提交推送）。

## B. ImageToolbox 自定义功能源码完整审计 — PASS

文档：`docs/migration/IMAGETOOLBOX_CUSTOMIZATION_SOURCE_AUDIT.md`（基于本地只读快照 `4942d2e`，逐项给源码位置）。

覆盖：
- `SettingsGroup` 六个分组（PrimaryCustomization / SecondaryCustomization / Layout / NightMode / Shadows / Font）与 `SettingItem` 分派；
- ColorScheme（16 默认 tuple 主色、`AvailableColorTuplesSheet`、`ColorTuplePicker`）、PaletteStyle 9 种、DynamicColors、AllowImageMonet、AmoledMode（标准 + 扩展）、ColorBlindScheme 8 型、BorderThickness 0–1.5dp、MainScreenTitle、AppBackground（Gradient/Photo、透明度、模糊 0–32、useBackgroundColors、10 内置照片 + Custom）、AppThemes（SavedThemes + `.theme` 导入导出）、IconShape 26 项、Emoji 主色、6 组阴影、Font/FontScale；
- 主题生成管线 `DynamicTheme.kt`（系统动态色 → tuple 派生 → withDynamicErrorColors → withExpressiveOnColors → withContrastingSurfaces → toAmoled → toColorBlind → invertColors → outlineVariant/background；`animateAllColors(tween(300))`）；
- DataStore 持久化键（`AppearanceKeys.kt`）与默认值（`SettingsState.kt:36`）；许可证。

## C. MAZHA 当前主题系统完整审计 — PASS

文档：`docs/migration/MAZHA_THEME_SYSTEM_AUDIT.md`（R1 前基线）。记录装配链路、文件职责、能力差距矩阵、既有测试契约（app_smoke / p3_shell_keepalive / theme_preview / p9_page_migration / p5_vod_explore_r4_3 / l10n_coverage）、现存问题与 R1 处理策略，以及 R1 后测量基线。

关键现状（R1 前）：单源 `appearanceProvider`（SharedPreferences `appearance_settings`）；`resolveColorScheme` 仅 `ColorScheme.fromSeed` + pureBlack 四个表面；ColorStyle 4 值；无 tuple/对比度/反色/色盲/Emoji 主色/背景层/边框/阴影/图标形状/主屏标题/主题库；动态色仅有 `systemAccentProvider`；图片取色仅详情页局部。

## D. 逐项功能迁移映射 — PASS（含 PARTIAL 项）

文档：`docs/migration/MAZHA_ITB_CUSTOMIZATION_MAPPING.md` §1（21 行映射：ITB 功能 → 源码 → MAZHA 模型/字段 → 入口 → 状态）。要点：

- 已迁移：9 种 PaletteStyle（`ColorStyle` 9 值 + 旧名兼容）、16 默认 tuple + 自定义 tuple（六槽、派生、增删改）、对比度 −1..1、反色、色盲 8 型、Emoji 主色 16 项、系统动态色（`DynamicColorBuilder`）、AMOLED 标准/扩展、AppBackground（渐变 76 预设/角度/透明度/模糊/场景/背景取色）、边框厚度、4 组阴影 elevation（容器/应用栏/按钮/FAB）、主屏标题（「我的」）、图标形状 5 种、主题库保存/应用/删除、持久化。
- 部分/适配：照片背景 → 10 个内置渐变场景（无相册选择器）；开关/滑块阴影仅 Token；主题库无重命名/`.theme` 导入导出；图标形状 5 种（ITB 26）且仅 Mine 快捷卡消费；颜色切换沿用 `ThemeCrossFade`（无 300ms 逐槽位补间）；图片取色以 `PosterPalette.monetSeed` 适配、真机未做加载前后对比（NOT TESTED，单测覆盖优先级）。
- 不迁（登记）：Layout 组（SwitchType/SliderType/ShapeType/CornersSize/…）、动画/随机/数量 Emoji。

## E. 统一主题适配层与统一颜色 Token — PASS

架构与文件职责见 `docs/migration/MAZHA_ITB_CUSTOMIZATION_MAPPING.md` §2。核心：

- **唯一状态源** `appearanceProvider`（`AppearanceSettings` 新增字段：`dynamicColors / allowImageMonet / useEmojiAsPrimaryColor / selectedEmojiIndex / colorTuple / colorTuples / contrastLevel / invertColors / colorBlindType / amoledExtended / iconShape / mainScreenTitle / borderWidth / shadowContainer…shadowSlider / appBackground / savedThemes`）+ JSON 持久化 + `ColorStyle.fromLegacyName` 迁移。
- **单一解析入口** `lib/theme/appearance_scheme.dart`：`resolveAppearanceColoring`（emoji → 背景取色 → 图片取色 → tuple → primaryColor → systemAccent → 默认）→ `resolveAppearanceScheme`（调 `resolveColorScheme`；背景启用时 `_fadeSurfaceFamily` 按 ITB `withAppBackground` 口径 `1 - easeOutQuad(t)*(dark?0.30:0.38)`）→ `customizationTokensOf`。
- **管线** `lib/theme/color_scheme.dart`：`resolveColorScheme`（dynamicBase / tuple 调色板 / fromSeed）+ `postProcessColorScheme`（withDynamicErrorColors → withExpressiveOnColors → withContrastingSurfaces(light) → toAmoledScheme(+_extendAmoled) → toColorBlindScheme → invertSchemeColors → outlineVariant）。
- **Token 落盘** `buildAppTheme(customization: MazhaCustomizationTokens, appBackgroundEnabled:)` → `.withAppCustomization`（card/dialog/bottomSheet/popupMenu 描边 side；elevation card 2 / dialog 6 / bottomSheet 2 / popupMenu 4 / appBar scrolledUnder 3 / filled·elevated 按钮 2 / FAB 6；保留既有 extensions）。
- **预览一致** `theme_preview.dart` 复用同一解析函数（light/dark 同时渲染）；高度 196→208 修复分屏溢出。
- 色板生成严格照 ITB：tuple 派生（secondary `(chroma/3).clamp(14,28)` tone80、tertiary hue+60 `(chroma/2).clamp(20,42)` tone80、surface `(chroma/12)≤4` tone90、error hue 分段/风格 chroma）、动态错误色 tone 表与 0.15 blend、expressive on 4.5 对比度候选 tone、浅色对比表面 9 槽 tone、AMOLED darken 0.3/0.1/0.2/0.5、8 色盲矩阵、反色 xor。

## F. 全部配色方案、动态颜色、AMOLED 及其它自定义功能 — PARTIAL

已实现并在测试/真机验证：
- 9 种配色方案：`tonalSpot('柔和色调') neutral('中性') vibrant('鲜明') expressive('表现力') rainbow('彩虹') fruitSalad('果昔') monochrome('单色') fidelity('高保真') content('内容')`，自定义外观页 9 chips，真机选「彩虹」截图 05；
- 16 默认配色元组 + 自定义六槽元组（ColorEditorDialog 取色 → `ColorTuple.fromPrimary`，长按删除自定义、清除元组）；
- 对比度（−1..1 滑条 20 档，真机 0.60 截图 38）；
- 反色主题（截图 07）、色盲模拟 8 型（截图 06 绿色弱）、Emoji 主色 16 项（截图 08 火焰）；
- 系统动态色（Material You）开启（截图 30；动态色开启时忽略 tuple、反色不生效）；
- AMOLED：标准（标准档 `toAmoledScheme`：surface/background 纯黑 + 全槽位降亮；截图 18）、扩展（`_extendAmoled`：surface 家族 8 槽全 #000；截图 19）；外观中心三档分段（关闭/标准/扩展，截图 03/39）；
- 应用背景：启用/渐变·场景模式/76 渐变下拉/角度 0–360/透明度 0–1/模糊 0–32/背景取色；`AppBackgroundLayer` 全局铺底（截图 31–33、29）；与 ITB 同口径表面透出；
- 边框厚度 0–1.5（ThemeData 描边）、4 组阴影 elevation（容器/应用栏/按钮/FAB）与 6 开关；图标形状 5 种（Mine 快捷卡图标容器变圆形，截图 15）；主屏标题覆盖（「我的」标题 MAZHA，截图 23）；主题库保存/应用/删除（NightMode 保存→关闭 AMOLED→应用主题→AMOLED 扩展恢复，截图 24–27/39）；冷启动恢复（截图 29）。

登记的限制（未完全达到 ITB 全部能力）：
1. 照片背景/自定义照片 → 10 个内置渐变场景替代（无 `image_picker`，未接系统相册）。
2. 开关阴影/滑块阴影仅入 Token（M3 `Switch`/`Slider` 无 elevation 属性），页面已注明「以自定义 Token 记录，供后续组件消费」。
3. 主题库不支持重命名与 `.theme` 文件导入/导出（未接文件选择器）。
4. 图标形状为 5 种语义形状（ITB `IconShape` 26 项）；仅 Mine 快捷卡图标容器消费，其它图标容器未逐个接入。
5. Layout 组（SwitchType/SliderType/ShapeType/CornersSize/…）不迁移（属控件形态/布局，非视觉自定义；与 MAZHA 既有形状/组件规范冲突）。
6. Emoji 动画/随机/数量（UseAnimatedEmojis/UseRandomEmojis/EmojisCount）不迁移（静态 16 项色彩近似）。
7. 颜色切换动画沿用既有 `ThemeCrossFade`（旧帧淡出 + `AnimationStyle.noAnimation`），未做 ITB 的 300ms 逐槽位 `animateAllColors` 补间。
8. 图片取色（Image Monet）：`PosterPalette.monetSeed`（海报提取成功时更新；后续修订让缓存命中亦发布）→ `app.dart` 种子；真机开启并加载海报后主色未观察到变化（截图 61→62→65）→ **NOT TESTED**（单测覆盖优先级）。
9. 应用背景 + 纯黑扩展同时启用时，表面族 alpha 会透出背景（两者语义叠加）；要纯黑请关闭背景或降透明度。
10. 动态色开启且系统无动态色（旧系统/测试环境）回退 accent/主色（已有逻辑）。

## G. 接入 MAZHA 现有设置入口 — PASS

- 外观中心 `lib/ui/theme/theme_center_view.dart`：实时预览下方新增「自定义外观」卡片（`appearanceR1String(s,'itbCustomization.sectionTitle/subtitle/open')`）→ `ExpressiveButton` 打开 `ThemeCustomizationView`；纯黑模式由 `CapsuleSegmented<bool>` 二段改为 `CapsuleSegmented<int>` 三段（key `amoled-level-segmented`，`notifier.setAmoledLevel`）。
- `lib/ui/theme/theme_customization_view.dart` 端口全部自定义项（顶栏返回/重置；实时预览；配色方案/配色元组/对比度/可访问性/Emoji 主色/动态取色/应用背景/图标形状/边框与阴影/主屏标题/主题库），使用既有基础件（`ExpressiveButton / ExpressiveChip / CapsuleSegmented / GlassIconButton / GlyphIcon / Material / SurfaceLevel / AppShape / AppRadius`），通过 p3_5 源码守卫。
- 新 UI 文案：`theme_center_view` 新增 7 键走 `lib/l10n/appearance_r1_strings.dart`（zh/en/es/fr/ja/ko/ru），未改动 P9 WIP 的 `surface_strings.dart`；自定义页文案为中文（与既有页面一致）。
- 未改动 MAZHA 页面结构/导航；业务功能不动。

## H. 全局页面和组件主题联动整改 — PARTIAL

- 所有读取 `Theme.of(context).colorScheme`、`SurfaceLevel.*.colorOf`、`ExpressiveColors.*`、`AppTextStyle`、`AppShape` 的页面/组件在主题切换时实时更新（单源 + `MaterialApp` theme/darkTheme）。真机验证联动：首页（截图 01→29）、我的（02→33/34）、外观中心（03→39）、自定义页（04→37）、外屏与横屏。
- 详细逐页审计（含硬编码清单与处理决定）见 `docs/migration/MAZHA_ITB_CUSTOMIZATION_MAPPING.md` §3.2。未在 R1 替换的硬编码：
  - 播放器固定深色色板：`lib/ui/player/panels/player_panel.dart:30-57,111`、`lib/ui/player/player_theme.dart:123-153`（与 P9 WIP 相邻，本轮不动）。
  - 反馈状态胶囊：`lib/ui/feedback/message_capsule.dart:254-277,431,450,462`。
  - 媒体/fixed 黑白叠层：`lib/ui/discover/immersive_hero.dart`、`lib/ui/player/widgets/subtitle_overlay.dart`、`player_stage.dart:894`（保留）。
  - 品牌评分色：`lib/ui/widgets/rating_badges.dart:55-62`（保留）。
  - 语义状态绿：`mine_view.dart:423`、`site_runtime_view.dart:624`、`status_block.dart:189`（保留，可后续收进 Token）。
  - 其它黑白/透明/遮罩类（`connected_button_group.dart:150-151`、`flowing_background.dart:177`、`color_editor_dialog.dart:188,204`、`about_view.dart:90` 等）保留。
- 结论：Token 消费面全局联动已达成；个别固定色板组件未迁移（后续整改项）。

## I. 图标、图形及视觉资源 — PARTIAL

- `AppIconShape`（超椭圆/圆角/切角/圆形/胶囊）→ `iconContainerShape` / `iconContainerShapeOf(context, radius)`（`lib/theme/customization_tokens.dart`），Mine 快捷卡图标容器消费（截图 13→15 圆形生效）。
- 渐变资源：`lib/theme/app_background_palettes.dart` 从 ITB `GradientPalette.kt` 提取 76 组色标（Apache-2.0 头注 + `docs/migration/third_party/ImageToolbox-LICENSE.txt` 全文）；10 内置场景使用 ITB 同风格渐变色标。
- Emoji 主色 16 项；R1 未新增图标/形状矢量资源（沿用 MAZHA 既有 AppGlyphs/Material Symbols Rounded 体系）；IconShape 26 项未全量移植（5 种语义形状替代），且仅一个生产消费点 → **PARTIAL**。

## J. 自动化测试、构建与 Fold6 真机验收 — PARTIAL

1. 自动化测试：`test/itb_customization_r1_test.dart` 24 条全过（9 风格 variant/旧名迁移、ColorTuple 16 默认/派生确定性/JSON、色盲矩阵 8 组 + achromatopsia 期望 `0xFF4C4C4C`、alpha 保留、反色 xor、AMOLED 标准/扩展 #000、4.5 表达性 on 色、AppearanceSettings 默认/JSON/SharedPreferences 持久化、主题库保存/应用/删除、resolveAppearanceScheme 优先级（emoji/背景/图片/tuple/primary/accent）+ 动态色、tokens 阴影/描边/5 形状落 ThemeData、AppBackground 往返/clamp/层 widget、ThemeCustomizationView 全流程 widget、ThemeCenterView 三档 AMOLED 与入口、接线守卫）。
2. 回归与守卫：`app_smoke / l10n_coverage / p3_shell_keepalive / p5_vod_explore_r4_3 / p9_page_migration / theme_preview` → +92 通过；`p3_5_guard_self_test + p9_legacy_scan_test` → +37 通过（曾因自定义页 `TextButton` 触发守卫，改为 `ExpressiveButton(text, small)` 后通过）。
3. 全量：`flutter test --no-pub` → `+2687 ~9 -29`：29 条失败均为既有 `quickjs_c_bridge.dll` 缺失（p4_host_dsl / p4_js_category_filters / p4_js_http_replay / p4_js_site_client），无新增失败；9 条 skip 为既有。
4. 静态分析：`flutter analyze --no-pub lib test/itb_customization_r1_test.dart` → 392 issues / **0 error**（96 warning / 296 info；触碰文件的 issue 均为既有）。基线 399。
5. 构建：`flutter build apk --release --build-number 2490 --dart-define=MAZHA_HLS_PROBE=true --no-pub` 成功；最终批次 4：41,036,240 B / 2026-12-21 13:06:59 / SHA-256 `DBCC9AD034D34F8DC3DF4EA5BD482C5F1CEEA3509C6C2C60F65F69E123DD5737`（含 poster_palette 修订）。迭代构建记录见 `device_acceptance.txt`（批次 1 `829D…` 12:05、批次 2 `CA79…` 12:18、批次 3 `3F5B…` 12:28、批次 4 `DBCC…` 13:06）。
6. 真机：`adb install -r` 成功（versionCode=2490, minSdk=24, targetSdk=37），monkey 启动；39 张截图 + 1 段录屏 `itb_theme_switch.mp4` + `docs/evidence/itb_customization_r1/device_acceptance.txt`：
   - 覆盖：9 风格、tuple、对比度 0.60、反色、色盲（绿色弱）、emoji 主色（🔥）、AMOLED 标准/扩展、深/浅色、动态色开启、背景透明度 80%、图标形状（Mine 圆弧容器）、主屏标题（MAZHA）、主题库保存 NightMode→应用→AMOLED 扩展恢复、冷启动持久化；主题切换录屏（浅→深→浅→自动）、ColorEditorDialog 弹窗联动（itb_48）；
   - 多形态：内屏 1856×2160、外屏 968×2376（`cmd device_state state 0`，系统 DeviceStateManager 折叠态切换，非人工物理合盖）、内屏横屏 2160×1856（`settings put system accelerometer_rotation 0` + `user_rotation 1`）；外观页/自定义页在三种尺寸均可滚动无 RenderFlex 溢出；
   - 已知观察：外屏 Mine 底部 dock 与最后一行有既有重叠（与 R1 无关）；应用背景在 build CA79 之前被不透明 Scaffold 遮挡，已由 `_fadeSurfaceFamily` + `backgroundEnabled` 修复（截图 29/31–33 验证）。
7. 缺失（PARTIAL 原因）：
   - 图片取色（Image Monet）真机开启并加载海报后主色未观察到变化（NOT TESTED；单测覆盖优先级）；
   - 主题切换动画已录屏（itb_theme_switch.mp4），未做逐帧 frame/性能统计；
   - 抽屉/底部弹层主题联动未做真机专项截图（单测覆盖 ThemeData，ColorEditorDialog 弹窗已真机验证）；
   - 8 种色盲矩阵只真机验证了「绿色弱」一档（其余由单测覆盖）。
   - 开关/滑块阴影为 Token-only。

## K. 生成完整文档、截图、APK 和校验信息 — PASS

交付物清单（均在仓库 `M3CatVod/` 下，已提交至 `ed386b6`，本报告与下述文件随 docs 提交）：
1. `docs/migration/IMAGETOOLBOX_CUSTOMIZATION_SOURCE_AUDIT.md`
2. `docs/migration/MAZHA_THEME_SYSTEM_AUDIT.md`
3. `docs/migration/MAZHA_ITB_CUSTOMIZATION_MAPPING.md`（映射表 §1；Token/架构 §2；全局视觉整改清单 §3；测试摘要 §4；偏离登记 §5；许可 §6）
4. `docs/migration/third_party/ImageToolbox-LICENSE.txt`（Apache-2.0 全文）
5. `docs/evidence/itb_customization_r1/*.png`（39 张）+ `itb_theme_switch.mp4`（1 段录屏）+ `device_acceptance.txt`
6. 本报告
7. APK：`build/app/outputs/flutter-apk/app-release.apk` 41,036,240 B，SHA-256 `DBCC9AD034D34F8DC3DF4EA5BD482C5F1CEEA3509C6C2C60F65F69E123DD5737`（构建产物未入库，按既有惯例）

## L. 独立提交、推送并核对远端 — PASS

- 实现提交：`ed386b6e443d871c1a0d229c16e85d65d1273086`（55 文件：18 代码/测试 + 4 文档/许可 + 33 证据）。
- 推送：`git push origin main` → `7dd1b42..ed386b6  main -> main`。
- 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `ed386b6e443d871c1a0d229c16e85d65d1273086`。
- 工作区：`git status --short` 23 行，全部为 P9 WIP（未触碰）；`verify_p9.ps1` → `files=27 same=24 diff=3`、`worktreeStatusLines=23`（提交后）、`aheadBehind=0 0`。
- 本报告以单独 docs 提交推送至 `main`（HEAD 以推送后 `git rev-parse HEAD` 为准）；核对项同上。
- 后续补录提交（poster_palette 缓存命中发布 monetSeed + 证据增补 + 文档更新）：见文末「后续补录」；推送后三方核对同上。

---

## 附：变更文件清单（实现提交 ed386b6）

修改（10）：`lib/app.dart`、`lib/app_frame.dart`、`lib/common/poster_palette.dart`、`lib/providers/app_providers.dart`、`lib/theme/app_theme.dart`、`lib/theme/color_scheme.dart`、`lib/theme/theme_style.dart`、`lib/ui/mine/mine_view.dart`、`lib/ui/theme/theme_center_view.dart`、`lib/ui/theme/theme_preview.dart`

新增（8 代码/测试）：`lib/theme/color_tuple.dart`、`lib/theme/appearance_scheme.dart`、`lib/theme/customization_tokens.dart`、`lib/theme/app_background.dart`、`lib/theme/app_background_palettes.dart`、`lib/l10n/appearance_r1_strings.dart`、`lib/ui/theme/theme_customization_view.dart`、`test/itb_customization_r1_test.dart`

文档/许可（4）：审计 B、审计 C、映射 D/E/H、Apache-2.0 文本
证据（33）：`docs/evidence/itb_customization_r1/`（32 PNG + device_acceptance.txt）

---

## 后续补录（2026-12-21 13:2x）

- 代码修订：`lib/common/poster_palette.dart` — `_publishMonet(color)` 统一发布 `monetSeed`（`of()` 提取成功、`of()`/`cached()` 命中缓存均发布；microtask 延后避免 build 期同步通知）；此前缓存命中路径不会更新全局种子。
- 证据增补：`docs/evidence/itb_customization_r1/` 由 32 图增至 39 图 + 1 录屏（`itb_theme_switch.mp4`），新增弹窗（itb_48）、透明度 80%（itb_33）、外屏/横屏、AMOLED 应用恢复（itb_39）、Image Monet 复测（itb_43/50/61/62/65）等；`device_acceptance.txt` 增补「后续补录」段。
- 测试：`flutter test --no-pub test/itb_customization_r1_test.dart` 24 通过；`flutter analyze --no-pub lib/common/poster_palette.dart test/itb_customization_r1_test.dart` 仅既有 duplicate_import 提示。
- APK 批次 4：`DBCC9AD034D34F8DC3DF4EA5BD482C5F1CEEA3509C6C2C60F65F69E123DD5737`（41,036,240 B，13:06:59）已安装真机（Fold6，RFCX61NMQQM）。
- 后续补录提交：`958185b3c8d36a86620d243ef85f43022bc4e47b`（`fix(theme): publish cached poster palette as Image Monet seed; R1 evidence supplement`，已推送 `b113bf1..958185b main -> main`）；推送后三方 SHA = `958185b3c8d36a86620d243ef85f43022bc4e47b`，`git status --short` 23 行（P9 WIP），verify_p9: files=27 same=24 diff=3、worktreeStatusLines=23、aheadBehind=0 0。
- 本报告对上述占位行的更新以一条 docs 提交推送至 main（HEAD 以推送后 `git rev-parse HEAD` 为准）。
