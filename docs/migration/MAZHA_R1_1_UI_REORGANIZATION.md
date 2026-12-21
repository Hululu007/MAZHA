# MAZHA-R1.1-UI-REORGANIZATION · 最终交付报告

> 任务：MAZHA-R1.1-UI-REORGANIZATION-AND-HOME-REDESIGN
> 指令来源：m207277（首轮要求）、m207325（细化）、m207910（纠正：参考图重设计的是「我的 (Mine)」页，不是首页）
> 基线：`HEAD 0fb2dc0`；结论口径：PASS / PARTIAL / BLOCKED / NOT TESTED / UI_ONLY / CORE_ONLY

## 总览

| 交付项 | 落点 | 结论 |
|---|---|---|
| 主题中心单页化（取消「自定义外观」二级页） | `lib/ui/theme/theme_center_view.dart`（414 行）、`lib/ui/theme/theme_center_sections.dart`（782 行，新） | PASS |
| FlClash 式弹出选择菜单（配色方案 / 字体 / 语言 / 动态取色等） | `lib/ui/widgets/choice_menu.dart`（新） | PASS |
| ImageToolbox Simple Variants 颜色选择器（54 色） | `lib/ui/widgets/color_selection_row.dart`（新） | PASS |
| Emoji 主色完整目录 | `lib/ui/widgets/emoji_catalog.dart`（新） | PASS |
| 色盲 / AMOLED 档位统一为胶囊分段（`CapsuleSegmented` 可滚动） | `lib/ui/widgets/segmented_capsule.dart` | PASS |
| Slider 全局统一（统一主题 + 轨道形状 + 数值标签） | `lib/ui/widgets/app_slider.dart`（新）、`lib/theme/app_theme.dart` | PASS |
| 图标形状（5 种 `AppIconShape`） | `theme_center_view.dart` + `appearance_r1_strings.dart` | PASS |
| Mine（我的）页按参考图整体重设计 | `lib/ui/mine/mine_view.dart`（重写 1071 行）+ `mine_r11_strings.dart` + `mine_connectivity_providers.dart` + `liquid_backdrop.dart` + `dock_trailing_inset.dart`（新） | PASS（详见 `MAZHA_MINE_PAGE_REDESIGN_R1_1.md`） |
| 首次启动「开始使用」：只允许有效订阅源后进入主界面，老用户兼容 | `lib/ui/onboarding/start_view.dart`（新）、`lib/l10n/start_r11_strings.dart`（新）、`lib/providers/start_flow_providers.dart`（新）、`lib/ui/shell/app_shell.dart`、`lib/ui/subscription/subscription_view.dart` | PASS（详见 `MAZHA_FIRST_LAUNCH_FLOW.md`） |
| 自动化测试 | `test/itb_customization_r1_test.dart`（24 例）、`test/r1_1_mine_redesign_test.dart`（8 例，新）、`test/r1_1_start_flow_test.dart`（5 例，新）+ 既有回归 | PASS |
| 静态分析 | `flutter analyze --no-pub` 本次修改/新增文件 | PASS（仅 HEAD 既有 `_glyphs` warning） |
| Release APK（versionCode 2490） | `build/app/outputs/flutter-apk/app-release.apk` | 见文末「交付补录」 |
| Fold6 真机证据（内屏 / 外屏 / 横屏） | `docs/evidence/r1_1/` | 见文末「交付补录」 |
| 文档 | 本报告 + Mine 重设计 + 组件映射 + 首次启动流程 | PASS |
| 独立提交、推送、三方 SHA 核对、verify_p9 | 见文末「交付补录」 | 见文末 |

---

## A. 基线与工作区保护 — PASS

- `HEAD 0fb2dc0`，`git rev-parse --abbrev-ref HEAD` = `main`，远端 `https://github.com/zuopie2024/MAZHA.git`。
- P9 WIP（未提交修改 10 文件 + 未跟踪、以及 `docs/evidence/p91`、`docs/reference`、`docs/roadmap`）未触碰、未暂存、未提交。
- 本阶段禁止 `git add -A` / `git add .`；全部文件显式列名。
- 本阶段删除的仅为 R1.1 过程中按错误方向（把参考图理解为首页）写出的未跟踪草稿 `docs/migration/MAZHA_HOME_INFORMATION_ARCHITECTURE_R1_1.md`（从未提交），改为 `MAZHA_MINE_PAGE_REDESIGN_R1_1.md`。

## B. 主题中心单页化 — PASS

- `ThemeCenterView`（`lib/ui/theme/theme_center_view.dart`，427 行）为单页：顶部返回 / 标题 / 重置按钮，下方一个 `ListView` 顺序承载以下全部能力（原先落在已删除的二级页 `theme_customization_view.dart` 与一级页各处）：
  1. `ThemeLivePreview` 实时预览；
  2. `ThemePaletteSection`：配色方案弹出菜单（9 种 `ColorStyle`）、配色元组（`AppColorSelectionRow`，16 个默认 + 自定义 + 恢复）、外观模式（浅色/深色/跟随系统）、纯黑（AMOLED）三档（关 / 标准 / 扩展，`CapsuleSegmented`）、对比度滑条（`AppSlider`）；
  3. `ThemeColorSourcesSection`：系统动态取色（Material You）开关、图片取色（Image Monet）开关与来源选择（`showChoiceMenu`）、Emoji 主色（`showEmojiPrimaryPicker`）；
  4. `ThemeAccessibilitySection`：色盲模拟（弹出菜单）、反色主题开关；
  5. `ThemeBackgroundSection`：应用背景开关、渐变预设选择、渐变选项 chips、透明度 / 模糊 / 角度 `AppSlider`、背景取色开关；
  6. 图标形状：`AppIconShape.values` 的 `ExpressiveChip`（key `itb-icon-shape-<name>`）；
  7. `ThemeDetailsSection`：边框与阴影相关开关、主屏标题输入框、主题库（保存/应用/删除）；
  8. 导航栏样式：`CapsuleSegmented<NavigationBarStyle>`；内屏时追加 `vertical` / `horizontal` 胶囊；
  9. 切换动画：`CapsuleSegmented<TabAnimation>`；
  10. 液态玻璃：`LiquidGlassPicker`；
  11. 导航栏自定义 `_NavOrderEditor` + 重置按钮；
  12. 字体：`ChoiceMenuTile`（key `itb-font-tile`）→ `showChoiceMenu<String>`（`kFontFamilies`）；
  13. 文字大小：`AppSlider` 0.8–1.5（14 档）；
  14. `DiagSection` 诊断；
  15. 页脚：当前风格 + 主色 hex。
- 已删除 `lib/ui/theme/theme_customization_view.dart`；`test/itb_customization_r1_test.dart` 中「单页承载」断言同步改写（24 例全过）。
- 主屏标题仍写入 `appearanceProvider.mainScreenTitle`，Mine 页标题读取它（`test/itb_customization_r1_test.dart` 接线守卫保留）。

## C. FlClash 式弹出菜单 — PASS

`lib/ui/widgets/choice_menu.dart`（新）：

- `ChoiceMenuOption<T>({required value, required label, int? preview})`。
- `showChoiceMenu<T>({required BuildContext context, required BuildContext anchorContext, required List<ChoiceMenuOption<T>> options, required T? selected, String? title})`：基于 `showMenu`，以 `anchorContext` 的 `RenderBox` 为锚点（相对 `Overlay` 的 `RelativeRect`）弹出：`AppRadius.all(16)`、`SurfaceLevel.card`、elevation 4、约束 220–320 宽；标题 `caption1`；每项 48 高，选中项 w700 + check 图标；点击即关闭。
- `ChoiceMenuTile<T>({key, required label, required valueLabel, required onTap, caption, leadingIcon = AppGlyphs.palette, previewColor})`：设置行样式（Value 预览 + chevron），内部 `GestureDetector` 仅存在于 `choice_menu.dart`（不进 `mine_view.dart`，满足页面迁移守卫）。
- 接入点：字体（主题中心）、配色方案（主题中心）、背景预设（主题中心）、Emoji（主题中心）、图片取色来源（主题中心）、语言（Mine 页，替代旧 `showExpressiveSheet`）。

## D. ImageToolbox Simple Variants 颜色选择器 — PASS

`lib/ui/widgets/color_selection_row.dart`（新）：

- `const List<int> kSimpleVariantColorList`（54 色 ARGB）。
- `AppColorSelectionRow({required List<int> colors, required int selected, required ValueChanged<int> onSelected, VoidCallback? onAdd, addLabel = '自定义颜色', semanticColorPrefix = '颜色'})`：横向滚动的圆形色点行，选中态外环 + 勾选，点击回调；`onAdd` 存在时末尾追加「+」自定义色入口；每颗色点语义标签 `$semanticColorPrefix #RRGGBB`。
- 接入：主题中心 `ThemePaletteSection` 的配色元组行。

## E. Emoji 主色 — PASS

`lib/ui/widgets/emoji_catalog.dart`（新）：

- `enum EmojiPrimaryCategory`、`class EmojiPrimaryOption { emoji, argb, category }`、`const List<EmojiPrimaryOption> kEmojiPrimaryOptions`（约 69 项，覆盖水果/食物/自然/动物/符号等分类，每项绑定一个 ARGB 主色）。
- `Future<int?> showEmojiPrimaryPicker({required BuildContext context, required int? selected})`：`showMazhaSheet` 风格选择器，按分类展示 Emoji，点选返回 ARGB。
- 接入：主题中心「使用 Emoji 作为主色」行 → 选择 Emoji → 写入 Emoji 主色（`resolveAppearanceScheme` 中种子优先级 emoji > 背景取色 > 图片取色 > tuple > primaryColor > 强调色 > 默认，`itb_customization_r1_test.dart` 断言）。

## F. 胶囊统一（色盲 / AMOLED / 切换动画 / 导航栏）— PASS

- `lib/ui/widgets/segmented_capsule.dart`：`CapsuleSegmented<T>` 新增 `scrollable`（横向滚动模式，长选项不再挤压/截断），保持既有 `values / labels / selected / onChanged / height / padding`。
- AMOLED 三档由旧的分段控件换为 `CapsuleSegmented<String>`（`amoled.off/standard/extended`，7 语）；色盲模拟、Tab 动画、导航栏样式均统一使用同一胶囊组件。
- `test/p9_page_migration_test.dart` 等守卫保持通过。

## G. Slider 全局统一 — PASS

`lib/ui/widgets/app_slider.dart`（新）：

- `class AppSliderTrackShape extends SliderTrackShape with BaseSliderTrackShape`：统一轨道（全圆角胶囊）、激活/未激活色、刻度点、拇指半径与描边，跟随 `ColorScheme`。
- `AppSlider({required value, required min, required max, minAllowed, maxAllowed, required onChanged, divisions, label, valueLabel, semanticLabel, ...})`：包装 `Slider`，在拇指上方/右侧显示 `valueLabel`，语义标签合并，禁用/边界处理，`AppTextStyle` 排版。
- `appSliderTheme(ColorScheme)` 注入到 `buildAppTheme`（`sliderTheme`），全局 `Slider` 默认获得一致轨道形状与配色。
- 接入：主题中心（对比度、文字大小、背景透明度/模糊/角度、边框/阴影相关）各滑条；外观中心其它滑条。

## H. 图标形状与外观字符串 — PASS

- `appearance_r1_strings.dart` 新增 `itb.iconShape`（图标形状）、`itb.iconShapeSubtitle`（自定义快捷卡与入口图标容器的圆角形状）等 7 语键；`AppIconShape`（5 种）在主题中心以 `ExpressiveChip` 选择（key `itb-icon-shape-<name>`）。
- `iconContainerShapeOf(context, radius: 14)` 在 Mine 快捷卡图标容器生效（形状随设置改变）。

## I. Mine（我的）页整体重设计 — PASS

详见 `docs/migration/MAZHA_MINE_PAGE_REDESIGN_R1_1.md`。要点：

- 顶部液态渐变 hero + 内嵌深色大状态卡（订阅源数量 64 号 + 真实连通率，整卡点击进订阅管理）；
- 双行信息卡（当前点播源 / 运行状态）；三张等宽快捷卡（外观 / 网盘 / 直播，`secondaryContainer` 全页恰好 3 个）；底部大圆角指标卡（运行概览：解析耗时 / 订阅地址 / 内核）；原有入口全部保留；整页 `LiquidBackdrop`（无 Timer；reduceMotion / TickerMode / 生命周期暂停）。

## J. 首次启动「开始使用」— PASS

详见 `docs/migration/MAZHA_FIRST_LAUNCH_FLOW.md`。要点：

- `AppShell.build` 门控：`startFlowProvider.busy` → `StartView`；无订阅地址、无配置站点、无本地单文件站源 → `subscriptionProvider` 还在 loading 时 `SizedBox.shrink()`，落定后仍无 → `StartView`（不显示 dock / 页面）；有任一 → 正常主界面（老用户兼容）。
- `StartView`：订阅地址输入（TextField，2–4 行）+ 粘贴 + 「添加并开始」；提交时 `subscriptionListProvider.notifier.add(input)` → `activeSourceProvider.notifier.switchTo(input)` → `await parsedConfigProvider.future`；`parsed == null || siteCount <= 0` 或异常 → 提示并 `forgetSource(input)` 撤销、留在引导页；成功 → `shellProvider.select(0)` 进入主界面。
- 顺带修复 `lib/ui/subscription/subscription_view.dart` 的 `_submit()`：空 active 时 `reloadCurrent()` 空转 → 改用 `switchTo(input)`。

## K. 自动化测试 / 静态分析 / 真机 / 构建

- 新测试：`test/r1_1_mine_redesign_test.dart` 8 例（连通率口径 4 + MineView 布局/交互/主题 4：50% 真实探测、未检测、0%、浅/深/AMOLED + 大卡整卡点击 → `SubscriptionView` + 三张 `secondaryContainer` 卡）；`test/r1_1_start_flow_test.dart` 5 例（全新用户见引导无 dock、空输入提示、无效订阅留页并撤销、有效订阅进主界面、老用户直接进主界面）。
- 既有回归：`p5_vod_explore_r4_2 / r4_3`、`p11_mine_hero_metrics`、`l10n_coverage`、`p9_page_migration`、`p3_5_guard_self_test`、`p3_shell_keepalive`、`app_smoke`、`itb_customization_r1`、`p9_1_typography_and_about` 等 12 个相关测试文件 **164 例全部通过**（`flutter test --no-pub <12 files>` → `+164: All tests passed!`）；其中 `itb_customization_r1_test.dart` 24 例通过。
- 静态分析：`flutter analyze --no-pub` 针对本次修改/新增文件无新增问题（仅 HEAD 既有 `_glyphs` unused_field 警告）；全仓 `flutter analyze --no-pub` 609 issues（lib 385 issues，全是既有存量 warning/info）。
- 全量 `flutter test --no-pub` 的 29 条 `[E]` 均为既有环境问题：`quickjs_c_bridge.dll` 缺失（p4_host_dsl 10 / p4_js_category_filters 2 / p4_js_http_replay 9 / p4_js_site_client 8），与本轮无关。
- 构建与真机证据见文末「交付补录」。

## L. 提交、推送与核对

见文末「交付补录」。

---

## 附：变更文件清单（R1.1 实现提交）

修改（M，8）：
- `lib/l10n/appearance_r1_strings.dart`
- `lib/theme/app_theme.dart`
- `lib/ui/shell/app_shell.dart`
- `lib/ui/subscription/subscription_view.dart`
- `lib/ui/theme/theme_center_view.dart`
- `lib/ui/typography.dart`（新增 `TextStyle spec({bool emphasized})` 供 guard 白名单内构造样式）
- `lib/ui/widgets/segmented_capsule.dart`
- `lib/ui/mine/mine_view.dart`

删除（D，1）：
- `lib/ui/theme/theme_customization_view.dart`

新增（??，14 代码/测试）：
- `lib/l10n/mine_r11_strings.dart`
- `lib/l10n/start_r11_strings.dart`
- `lib/providers/mine_connectivity_providers.dart`
- `lib/providers/start_flow_providers.dart`
- `lib/ui/onboarding/start_view.dart`
- `lib/ui/theme/theme_center_sections.dart`
- `lib/ui/widgets/app_slider.dart`
- `lib/ui/widgets/choice_menu.dart`
- `lib/ui/widgets/color_selection_row.dart`
- `lib/ui/widgets/dock_trailing_inset.dart`
- `lib/ui/widgets/emoji_catalog.dart`
- `lib/ui/widgets/liquid_backdrop.dart`
- `test/r1_1_mine_redesign_test.dart`
- `test/r1_1_start_flow_test.dart`

测试改动（M）：
- `test/itb_customization_r1_test.dart`（主题中心单页化断言同步改写）

文档（4 新增 + 1 个未跟踪草稿删除）：
- `docs/migration/MAZHA_MINE_PAGE_REDESIGN_R1_1.md`
- `docs/migration/MAZHA_R1_1_UI_REORGANIZATION.md`
- `docs/migration/MAZHA_R1_1_COMPONENT_MAPPING.md`
- `docs/migration/MAZHA_FIRST_LAUNCH_FLOW.md`
- 删除 `docs/migration/MAZHA_HOME_INFORMATION_ARCHITECTURE_R1_1.md`（未跟踪草稿）

真机证据（新增）：
- `docs/evidence/r1_1/`（清单见其中 `device_acceptance.txt`）

---

## 交付补录（R1.1 实现提交后填写）

- APK：`flutter build apk --release --build-number 2490 --dart-define=MAZHA_HLS_PROBE=true --no-pub`；产物 `build/app/outputs/flutter-apk/app-release.apk`，41,119,168 B，构建 2026-12-21 20:03:13，SHA-256 `B00C20CFB91AE245DCE113A6CD54D83564F2305419C4556F2BFF3908C091D388`；versionCode 2490 / versionName 0.1.0 / minSdk 24 / targetSdk 37。
- Fold6 真机验收：见 `docs/evidence/r1_1/device_acceptance.txt`（内屏 1856×2160 px = 707.0×822.9 dp，device_state=3 OPENED；外屏 968×2376 px = 368.8×905.1 dp，device_state=0 CLOSED 经 DeviceStateManager 切换；内屏横屏 2160×1856 px = 822.9×707.0 dp；内屏 cutout top 82px≈31.2dp，外屏 top 88px≈33.5dp；截图 19 张 + 录屏 1 段；验收项 A–M 全部 PASS）。
- 提交与推送（2026-12-21）：
  - 提交前 `verify_p9.ps1`：`files=27 same=24 diff=3`（DIFF：MainActivity.kt / ref_player_stage.dart / player_stage.dart，均为既有 P9 WIP）、`worktreeStatusLines=52`（= 23 P9 基线 + 29 R1.1 文件）、`aheadBehind=0 0`、`head=0fb2dc04ef6163f8e200240c493c948a459530dd`。
  - 提交 `3c41480`（`3c414805b59ecb8b542825f1f867a6644f9f9145`）：`feat(ui): R1.1 主题中心单页化、Mine 页重设计与首次启动「开始使用」`（49 文件，+5147/-1939；逐文件 `git add --`，未用 `-A`/`.`）。
  - 推送：`git push origin main` → `0fb2dc0..3c41480  main -> main`。
  - 三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `3c414805b59ecb8b542825f1f867a6644f9f9145`。
  - 推送后 `verify_p9.ps1`：`files=27 same=24 diff=3`、`worktreeStatusLines=23`（只剩 P9 WIP）、`aheadBehind 0 0`、`head=3c414805b59ecb8b542825f1f867a6644f9f9145`。
  - 本段回填提交：`docs(r1.1): 回填 R1.1 交付补录与提交 SHA`（见 `git log --oneline -3`；回填后 HEAD 为该 docs 提交）。

---

## 交付补录 2（Emoji 主色下标修复 + 真机补充证据，2026-12-21 晚）

### 发现与修复
- 真机验证 Emoji 主色时发现：`resolveAppearanceColoring`（`lib/theme/appearance_scheme.dart`）用 `kEmojiPrimaries`（16 项，`lib/theme/color_tuple.dart`）的下标索引，但主题中心选择器 `showEmojiPrimaryPicker` 返回的是 `kEmojiPrimaryOptions`（71 项，`lib/ui/widgets/emoji_catalog.dart`）的下标 → 选第 17 项之后（例如 🍓）时种子不生效，主题仍停留在旧主色（真机 `23_theme_emoji_primary.png` / `24_theme_emoji_applied.png`）。
- 修复：`lib/theme/appearance_scheme.dart` 改为 `kEmojiPrimaryOptions[index].argb`（导入 `ui/widgets/emoji_catalog.dart`），`kEmojiPrimaries` 旧常量保留不动。
- 测试：`test/itb_customization_r1_test.dart` 增补断言——🍓 的下标必须大于 15，且 `resolveAppearanceColoring` 的 seed 必须等于 `kEmojiPrimaryOptions[strawberryIndex].argb`。
- 分析：`flutter analyze --no-pub lib/theme/appearance_scheme.dart test/itb_customization_r1_test.dart` → No issues found。
- 回归：`flutter test --no-pub test/itb_customization_r1_test.dart test/r1_1_mine_redesign_test.dart test/r1_1_start_flow_test.dart test/l10n_coverage_test.dart test/p9_page_migration_test.dart test/p3_5_guard_self_test.dart` → `+140: All tests passed!`（itb 24 例）。
- 重新构建 APK：`flutter build apk --release --build-number 2490 --dart-define=MAZHA_HLS_PROBE=true --no-pub` → `build/app/outputs/flutter-apk/app-release.apk`，41,123,432 B，构建 2026-12-21 20:45:54，SHA-256 `08E868D30600523F77160AF2CE637F8C28E9ECD09246BD9C7E4500B72CE89844`（versionCode 2490 / versionName 0.1.0）。

### 真机补充证据（docs/evidence/r1_1/）
- `20_returning_user_relaunch.png`：老用户（有订阅）强制停止后重开 → 直接进主界面（无 StartView）。
- `21_theme_dynamic_color.png`：主题中心开启「系统动态取色」开关。
- `22_emoji_picker.png`：Emoji 主色选择器（分类 / 搜索 / 网格）。
- `23_theme_emoji_primary.png` / `24_theme_emoji_applied.png`：修复前——已选 🍓 且开关打开，但主题主色未变（即上述下标 bug 现场）。
- `25_emoji_after_fix_home.png` / `26_emoji_after_fix_home2.png` / `27_mine_emoji_theme.png`：修复后重新安装 → 主界面与 Mine 页主色变为草莓粉（emoji 种子生效）。
- `28_empty_sources_back_to_start.png`：在订阅管理删除全部订阅后返回 → 重新出现「开始使用」引导（无 dock）。
- `29_readd_after_empty_start.png`：在空源引导重新添加有效订阅 → 再次进入主界面。
- `30_font_menu.png`：字体选择弹出菜单。
- `31_text_size_slider.png`：文字大小 `AppSlider`（拖动后 100%→125%）。
- 说明：动态取色在 Fold6 上默认强调色与系统 Material You 调色板同源（`systemAccentProvider` 读 `DynamicColorPlugin`），开关前后色调相近属预期，截图证明开关状态与主题中心渲染；临时文件（`_theme_scrolled.png` / `_tmp_*.png` / `_ui.xml`）已删除。

### 提交与推送（2026-12-21 晚）
- 提交 `0a641a2`（`0a641a2cbd2233bbe008cd457959037bdd6609ef`）：`fix(theme): 修复 Emoji 主色仅前 16 项生效并补齐 R1.1 真机证据`（19 文件，+109/-4；逐文件 `git add --`，未用 `-A`/`.`；P9 23 行未动）。
- 提交前 `verify_p9.ps1`：`files=27 same=24 diff=3`（DIFF：MainActivity.kt / ref_player_stage.dart / player_stage.dart，均为既有 P9 WIP）、`worktreeStatusLines=42`、`aheadBehind=0 0`、`head=3e370e6745e022667683048617721c3227af3289`。
- 推送：`git push origin main` → `3e370e6..0a641a2  main -> main`。
- 三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `0a641a2cbd2233bbe008cd457959037bdd6609ef`。
- 推送后 `verify_p9.ps1`：`files=27 same=24 diff=3`、`worktreeStatusLines=23`（只剩 P9 WIP）、`aheadBehind 0 0`、`head=0a641a2cbd2233bbe008cd457959037bdd6609ef`。
- 本段回填提交：`docs(r1.1): 回填 Emoji 主色修复提交 SHA`（见 `git log --oneline -3`；回填后 HEAD 为该 docs 提交）。
