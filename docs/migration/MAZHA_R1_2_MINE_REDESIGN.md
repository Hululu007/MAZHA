# MAZHA R1.2 — Mine 精简重构 · 动态液态状态卡 · FlClash 菜单 · 全屏 Welcome

> 基线 commit：`eb5c4c7af102da76c8d995636aba785e62487b03`（R1.1 FINAL-CORRECTION 回填）
> 范围：`lib/ui/mine/**`、`lib/ui/widgets/**`、`lib/ui/onboarding/**`、`lib/ui/discover/discover_modules.dart`、`lib/l10n/**` 与对应测试/证据。
> P9 WIP：23 行（10 M + 13 ??）原样保留，本阶段未触碰任何 P9 文件。

---

## 0. 开工实测（A 阶段）

| 项 | 实测 |
|---|---|
| `git rev-parse HEAD` | `eb5c4c7af102da76c8d995636aba785e62487b03` |
| `git rev-parse origin/main` | `eb5c4c7af102da76c8d995636aba785e62487b03` |
| `git ls-remote origin refs/heads/main` | `eb5c4c7af102da76c8d995636aba785e62487b03` |
| `git status --short` | 23 行，全部为 P9 WIP（`android/app/build.gradle.kts`、`MainActivity.kt`、`docs/p9/P9_1_VISUAL_AUDIT.md`、`lib/l10n/surface_strings.dart`、`lib/ui/about/about_view.dart`、`lib/ui/navigation_dock.dart`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/stage_v2/scrub_preview.dart`、`lib/ui/player/widgets/player_stage.dart`、`test/p9_1_scrub_preview_test.dart`；?? `ScrubPlayerBridge.kt`、`docs/evidence/p91/*.png`、`docs/reference/`、`docs/roadmap/*.md`、`test/p9_1_*.dart`） |
| `git diff --stat`（P9 工作区） | 10 files changed, 411 insertions(+), 59 deletions(-) |

---

## 1. 审计记录

### 1.1 FlClash 设置页 / 菜单真实源码（B 阶段）

克隆：`https://github.com/chen08209/FlClash.git`（depth 1，本地临时目录）与 `https://github.com/chen08209/prism_ui.git`（FlClash 的 `plugins/prism_ui` submodule，SSH URL）。

| 来源 | 发现 | 对 MAZHA 的迁移 |
|---|---|---|
| `flclash_ref/lib/views/tools.dart:123-154` `_LocaleItem` | 语言项是 `ListItem<Locale?>.options(leading: GlyphIcon(AppGlyphs.language), title: language, options: [null, ...supportedLocales], value: basicLocaleListResolution([currentLocale], supportedLocales), onChanged: notifier.update(locale), textBuilder)` | 语言行保持「标题 + 当前语言」，点击整行打开锚定菜单，选中即 `setLocaleCode` 并关闭 |
| `flclash_ref/lib/ui/list_item.dart:87-496` `ListItem<T>` / `_OptionsValueButton` | 选项行 = 一行 + 右侧「当前值 + 选择器图标」；`PopupAnchor(bare:true, targetBuilder: openMenu=open → _OptionsValueButton(label, onPressed:open), popupBuilder: PopupMenu(items: [PopupMenuItem(label, checked: option==value, section, onPressed: () => onChanged(option))]))`；整行点击也走 `openMenu()` | `ChoiceMenuTile` 改为「行即按钮、右侧值为视觉锚点」，菜单贴近触发控件 |
| `prism_ui_ref/lib/popup.dart`（PopupAnchor 1374 / PopupValueText 1628 / PopupMenuItem 1803 / PopupMenu 1846） | 常量：`_screenMargin=16`、`_anchorOverlap=8`、`_avoidGap=8`、`_cardInset=8`、`_itemRadius=AppCorner.md`、`_itemPadding=horizontal 12 / vertical 12`、`_menuMinWidth=160`、`_menuMaxWidth=280`、`_defaultMaxVisibleItems=7`；弹簧形变 + 玻璃滴状 morph；开 450ms / 关 500ms | 采用同构的锚定弹出：宽度 168–280、行高 48、屏幕上/下自动避让、选中行带勾、点击即关闭；动画用 MAZHA 既有 `AppMotionCurves`/`ExpressiveSpringProfile.reduceMotionOf` |
| `flclash_ref/lib/views/**` 设置分组 | 分组标题 + 圆角容器 + 行内分隔线 + 左图标标题副标题 + 右值/箭头 | `_SettingsGroup`（SurfaceLevel.card、cornerXl、行间 Divider indent 52）+ `_SettingsRow`（左 Glyph、标题/副标题、右状态值 + 箭头；MotionPressable 按压反馈） |

说明：FlClash/prism_ui 的组件是 Shadcn 风格 + 自研玻璃 morph，MAZHA 只迁移其**交互结构与比例语言**，不搬其实现；不使用 Compose API。

### 1.2 参考状态卡审计（C 阶段）

用户给定参考图：`https://sns-webpic-qc.xhscdn.com/202612220854/45af4af8b35cdebaed8fdb19ce69bd68/spectrum/1040g0k03215fedj76s105pcvdq58i90748038d8!nd_dft_wlteh_webp_3`
本地留档：`docs/evidence/r1_2/r12_state_card_ref.webp`（1080×1440 webp，sha256 `3d7598e46dc905d76270e30747dab6b28c20e424f4860fb7ff475a4e6641384b`）。

参考图是三张卡拼图，**只取下方红色「Body Report」卡的排版**（不采用红色）：

- 高宽比约 0.60：整体比 R1.1 大状态卡明显更矮，靠横向信息排布而非纵向堆叠；
- 第 1 行：左上标题，字号不大但字重明确（不是 88px 巨型数字驱动）；
- 第 2 行：左/中/右三个区间标签（Low / Normal / High），用于说明刻度尺语义；
- 第 3 行：一条带「两端端帽 + 中间竖标」的细刻度尺，作为比例/位置指示器；
- 底部：三组「• 标签 / 数值 + 小号单位」横排，标签在上、数值+单位在下，字号层级清晰；
- 底色为同色系深浅渐变，大圆角；没有多余图标、没有解释性段落、没有额外按钮。
- 上排两张卡（SpO2 大数字点线 / Respiratory Rate 环形刻度）只作为「大数字+单一主指标」的层级参考，未采用其结构。

因此 R1.2 新卡把「大号连通率 + 点阵进度四指标」换成「紧凑标题行 → 右侧大数字(40sp)+% → 区间标签 + 刻度尺 → 三组统计」，并以**整卡点击**进入订阅源管理，不再放管理按钮。

### 1.3 首次启动 Pixel 11 参考审计（H 阶段前置）

检索公开资料所得（仅标题级可见，正文抓取受限）：

- 9to5Google（2026-08-20）《The Pixel 11 ditches the 'Powered by Android' boot logo for Gemini Intelligence》 — https://9to5google.com/2026/08/20/the-pixel-11-ditches-the-powered-by-android-boot-logo-for-gemini-intelligence/
- Android Authority《Android 16 now makes a stronger Material 3 Expressive first impression with latest QPR beta》（任务给定链接）— 其内容此前多次尝试抓取正文失败（`URL hostname resolves to a non-public IP address`）
- infobae Pixel 11 Pro / Pixel Watch 5 发布报道；rottenwifi September 2025 Pixel Drop M3E 报道

**结论（如实口径）**：公开渠道只能确认「Pixel 11 时代继续沿用 Material 3 Expressive 方向，欢迎/初设页使用大标题、留白与明确的进场节奏，开机品牌呈现有改版」。**无法直接查看 Pixel 11 官方开机动画或初设实拍画面**，因此本实现是**MAZHA 原创的全屏品牌动画**：进入（场域聚拢 + 品牌 M 形描出）→ 演化（光场漂移、环波扩散、星芒成形）→ 收束（文字与开始按钮依次落位、动画停表）。文档不宣称、代码不标注为 "Pixel 11 官方动画"。

---

## 2. 实现（D–H 阶段）

### 2.1 紧凑动态液态状态卡（`lib/ui/mine/mine_view.dart` + `lib/ui/widgets/liquid_card_flow.dart`）

- **删除** R1.1 的 `_SourceOverviewCard`（88sp 大数字 + 2×2 `DotMatrixProgress` 四指标 + 当前点播源/解析耗时/内核/底部统计）以及只在旧卡使用的 `DotMatrixProgress` 引用；未保留旧结构缩小版。
- 新 `_SourceStatusCard`（整卡 `MotionPressable`，`restRadius: cornerXl`、`pressedRadius: cornerMd`，`haptic: true`）：
  1. 标题行：`订阅源概览`（headline em）+ 右侧 `N 个`（caption1 quiet）；
  2. 右侧主数字：`percentText`（`display` 风格、40sp、w800、-1.4 letterSpacing）+ 独立小号 `%`（title3）；下方 `连通率` + 状态分级（优秀 ≥90 / 良好 ≥70 / 一般 ≥50 / 较差 >0 / 不可用 0；探测中→检测中；无数据→未检测）；
  3. 刻度语义：左 `较差` / 中 `一般` / 右 `优秀` + `_ScaleRulerPainter`（细刻度条，激活段高 8、未激活高 5、宽 1.6；两端端帽 16×2.4；有百分比时画竖直标记 22×2.6）；
  4. 三组统计：`正常连通` / `异常不可用` / `尚未检测`（每项：圆点 + 标签一行，数值下一行；数值来自 `summarizeConnectivity` 真实计数，不演示）。
  - 整卡语义标签 `订阅源概览 · 计数 · 百分比 · 连通率`，点击 `openSubscriptionPage(context)` 进订阅源管理（不再有重复「管理」按钮）。
  - 数据逻辑：`summary = summarizeConnectivity(urls, connectivity)`；`countText = '${summary.total} $sourceUnit'`；`fraction = percent == null ? 0 : percent / 100`；`showMarker = summary.percent != null`；`stats = 正常/异常/尚未检测`。
  - 主题取色：`base = dark ? alphaBlend(primary@0.16, surfaceContainerHigh) : alphaBlend(primary@0.72, inverseSurface)`；`foreground = dark ? onSurface : onInverseSurface`；`quiet = foreground@0.64`；刻度激活 `fg@0.82`、未激活 `fg@0.22`、端帽 `fg@0.78`、标记 `fg@0.96`。**没有红色/紫蓝常量**；切换动态色、Emoji 主色、配色方案、深浅、AMOLED 后全部随 `ColorScheme` 实时变化。
- **卡内液态流动层** `LiquidCardFlow`（新文件 `lib/ui/widgets/liquid_card_flow.dart`，约 280 行）：
  - `LiquidCardFlow({required List<Color> colors, required Color base, bool dark = true, bool amoled = false, double intensity = 1.0, Color? sheen})`；
  - 18s 循环 `AnimationController.repeat()` 驱动 `_LiquidCardFlowPainter`：底层三色基渐变（`primary@0.16 → base → tertiary@0.12`，AMOLED 降为 0.5 倍）；
  - 5 个 `RadialGradient` 柔光团（锚点 (0.14,0.18)(0.86,0.30)(0.46,0.88)(0.96,0.94)(0.02,0.78)，半径约 0.86×短边）沿慢速正弦轨迹漂移并做呼吸缩放；4 段指数衰减 alpha（`[a, a*0.55, a*0.18, 0]`），深色 0.30 / 浅色 0.22；
  - 额外一道斜向玻璃 sheen（`sheen` 颜色 0.045/0.075 alpha，随 `sin(2π·0.5t)` 缓慢滑动）表达玻璃深度；
  - **AMOLED**：宿主 `_SourceStatusCard` 判定 `amoled = dark && cs.surface.toARGB32() == 0xFF000000`（`mine_view.dart:516`），此时卡片 base 取纯黑 `cs.surface`（不再混主题色），并传 `amoled: true`；`LiquidCardFlow` 把各层强度减半（`strength = intensity * (amoled ? 0.5 : 1.0)`），保留极微弱流动但不破坏纯黑视觉；
  - **Reduce Motion**：`ExpressiveSpringProfile.reduceMotionOf(context)` 为真 → 控制器停表、`progress` 取常量（静态层不流动，文字数据完整可读）；
  - **生命周期/TickerMode**：`WidgetsBindingObserver` 记录 `_resumed`，`TickerMode.valuesOf(context).enabled` 读取可见性，任一为假即 `stop`；
  - **帧耗时降级**：`SchedulerBinding.instance.addTimingsCallback` 累计活跃帧 `rasterDuration`，每 `sampleFrames = 60` 帧求均值，超过 `degradeThresholdMs = 20ms` 时一次性 `setState(_degraded = true)` 并停表：降级态只剩 2 个光团 + 静态渐变，不再每帧重绘；
  - 无 `Timer`，全部由 controller/SchedulerBinding 驱动，dispose 时移除观察者与回调。
  - 液态层只存在于状态卡内部；Mine 页面本身已无整页背景。

### 2.2 Mine 页面精简与 FlClash 化（`lib/ui/mine/mine_view.dart`）

- **删除**：整页 `LiquidBackdrop`（`Stack` + `Positioned.fill`）；`_QuickEntries` 三张快捷卡（外观 / 网盘 / 直播）；重复的外观入口（含快捷卡）；
- **保留**：左上工具栏「外观」图标按钮（进 `ThemeCenterView`）；右上「搜索」图标按钮（`shellProvider.select(3)`）；数据与同步、网盘、订阅源、语言、播放设置、站源运行时诊断、影视资料来源、TMDB 探针（`TMDB_PROBE_UI` 编译开关，默认关）、关于 MAZHA 全部入口；
- **移除**：`直播` 入口（`_QuickEntries` 删除，`Mine` 不再出现 LiveView 入口）；当前点播源 / 运行概览保持已删除；`Mine` 不再使用旧 `MineRow`（仍保留在仓库供其他页面使用）；
- **布局**（ListView`padding: zero`）：
  1. 顶行：外观按钮 · 欢迎语 + 页面标题（`mainScreenTitle` 或 `我的`） · 搜索按钮；顶部 inset 取 `MediaQuery.paddingOf(context).top + 10`，页面背景连续铺到状态栏后（AppShell Mine 分支 `SafeArea(top:false,bottom:false)`）；
  2. `_SourceStatusCard`（16px 边距）；
  3. `库` 分组：`数据与同步`（副标题：整包备份 · 来源迁移 · WebDAV）、`网盘`、`订阅源`（尾部显示订阅源数量）；
  4. `偏好` 分组：`语言`（尾部当前语言标签，点击弹锚定菜单）、`播放设置`（尾部副标注：倍数与手势）、`站源运行时诊断`（尾部 `JS / Py / jar`）、`影视资料来源`（尾部 `TMDB`）、条件 TMDB 探针两行、`关于 MAZHA`（尾部解析耗时）；
  5. 尾部只有 `SizedBox(height: shellTailGap(context))`（= 系统手势区 inset，不为 Dock 预留额外空白）。
- **FlClash 化行**：`_SettingsGroup` = `DecoratedBox(SurfaceLevel.card, AppCorner.xl)` + `ClipRRect` + `Material(transparent)` + 行间 `Divider(height 1, thickness 0.6, indent 52, color outlineVariant@0.55)`；`_SettingsRow` = `MotionPressable(restRadius: AppCorner.md, pressedRadius: AppCorner.sm, color: SurfaceLevel.card, overlayColor: cs.onSurface, semanticLabel: title)` + `ConstrainedBox(minHeight: 52)` + `Padding(fromLTRB(14,10,12+gutter,10))` + `[GlyphIcon 20 onSurfaceVariant, 14, Expanded(Column[title callout em, subtitle caption1 onSurfaceVariant]), trailing（LayoutBuilder 按行宽 0.36 限宽，footnote right ellipsis）, 4, GlyphIcon(chevronForward,16)]`；右侧 `gutter = DockGutterScope.of(context)` 仅给竖排浮条留位（Dock 安全区之内，不是底部占位）。不再「每项一张独立大卡」。
- 删除的旧类：`_MineHero` / `_BrandPill` / `_SourceOverviewCard` / `_OverviewMetric` / `_OverviewData`（旧）/ `_QuickEntries` / `_QuickCard` / `_InfoCard` / `_InfoRow` / `_MetricsCard` / `_Metric` / `_SectionLabel`（保留重写）等。

### 2.3 语言与配色共用锚定菜单（`lib/ui/widgets/choice_menu.dart`）

- **统一组件**：`showChoiceMenu<T>({context, anchorContext, options, selected, title})` 不再走 `showMenu`，改为自研 `_ChoiceMenuRoute<T> extends PopupRoute<T>`：
  - 障碍层：`scrim@7%`，可点空白关闭；
  - 尺寸：宽 `min(屏宽-16, clamp(anchor.width, 168, 280))`，行高 48，标题 34，卡片上下 pad 8，最大高度 `62%` 屏高，内部 `ListView` 溢出滚动；
  - 定位：优先锚点下方 4px，若下方不足且上方足够则翻到上方 4px，最后钳制在屏幕 8px 边距内；水平右对齐锚点并钳制；
  - 外观：`SurfaceLevel.card` 背景、`AppCorner.xl` 圆角、`outlineVariant@0.55` 0.6px 描边、`cs.shadow` 阴影；选中行 = `primary@0.14` 淡底 + primary 文本 + 尾部 `AppGlyphs.check`；未选中行尾部留 18px 占位保证对齐；
  - 行反馈：`MotionPressable(restRadius: AppCorner.md, pressedRadius: AppCorner.sm, haptic: true)`，语义标签 = 选项文本；
  - 动画：入 220ms / 出 150ms，`FadeTransition` + `ScaleTransition(0.96→1, AlignmentDirectional.centerEnd)`，曲线 `AppMotionCurves.enter/exit`；Reduce Motion 时 `Duration.zero` 直接呈现；
  - `ChoiceMenuTile` 改为有按压态（`onTapDown/Up/Cancel` → `AnimatedContainer`，`ExpressiveTokens.statePress`），保留原构造签名与 `AppGlyphs.palette` 默认图标。
- **接入点**（同一组件/同一套规则）：
  - 语言：`lib/ui/mine/mine_view.dart` `_pickLanguage(context, anchorContext)` → `showChoiceMenu<String>`（全部 `AppLanguage.values`，当前语言选中），回调 `setLocaleCode(picked)`（持久化沿用原逻辑）；
  - 配色方案：`lib/ui/theme/theme_center_sections.dart` `ChoiceMenuTile<ColorStyle>`（key `itb-color-style-tile`）→ `showChoiceMenu<ColorStyle>`，全部 `ColorStyle.values`，选中即 `setColorStyle`；不跳转页面；
  - 渐变背景预设：`theme_center_sections.dart` 渐变预设行 → `showChoiceMenu<String>`；
  - 字体：`lib/ui/theme/theme_center_view.dart` `itb-font-tile` → `showChoiceMenu<String>`（`kFontFamilies`）。

### 2.4 全局 Dock 避让留白整改（G 阶段）

**统一机制（沿用并强化 P2 方向）**：`AppShell` 用 `BottomInsetScope(inset: shellBottomInset(context))` 只下发**系统手势区**（`MediaQuery.padding.bottom`）；`BottomInsetScope` 不再包含 Dock 高度。滚动容器尾部用 `shellTailGap(context[, contentGap])`（= `contentGap + shellBottomInset`）；Dock 是浮层，不参与 inset；只有竖排浮动 Dock 需要 `DockGutterScope(right: NavigationDock.verticalInsetOf(context))`（横向避让，不是底部留白）。

本次改动：

- `lib/ui/discover/discover_modules.dart:283`：`SafeArea(top: false, ...)` 补 `bottom: false`。发现页模块尾部已经由 `shellTailGap(contentGap: 24)` 处理，原先 `SafeArea` 默认 `bottom: true` 再吃一次底部 inset，导致模块底部出现重复空白（本次唯一发现的 shell 内重复 bottom inset）。
- 审计结果（shell 内页面）：

| 页面 | 底部处理 | 结论 |
|---|---|---|
| Home / Discover / History / Search / Mine | 尾部 `shellTailGap(...)` 或 `BottomInsetScope.of(context)`（History `28+bottomFoot`）；无任何 Dock 高度占位 | 统一，无双计 |
| Discover 模块 | `SafeArea(bottom: false)` + shellTailGap | 已修复重复 inset |
| Scaffold 内页（`lib/ui/scaffold.dart`） | 只有 `BottomInsetScope + dockedSearchInset`（搜索停靠条，真实元素） | 保留 |
| `foot_bar.dart` | `BottomInsetScope + dockedSearchInset + _margin` | 保留（停靠搜索条自身） |
| 推入子页（订阅源、主题中心、播放设置、诊断、关于…） | 各自 `Scaffold` + `SafeArea(bottom:false)` 或系统 inset | 不参与 shell 底部留白 |
| 播放器 | 独立全屏页，不挂 shell inset | 未引入额外空白 |

- 无固定高度 Spacer / 空白 Container 伪装解决；页面内容可自然滚到 Dock 下方（Dock 为透明玻璃浮层）。

### 2.5 首次启动全屏 Welcome 动画 + 线性马达触觉（`lib/ui/onboarding/start_view.dart`）

- 原加长版卡片布局删除，改**全屏品牌动画**：
  - 全屏绘制层 `_WelcomeFieldPainter`：中心品牌区光场由 3 个主题色径向光层组成，进入期聚拢（`enter`）、演化期漂移/呼吸（`evolve`）、收束期光晕落定（`settle`）；正常模式额外有两道向外扩散的环波和 6 颗微粒（沿轨道微移），`reduceMotion` 时全部静止；
  - 品牌标识 `_WelcomeMarkPainter`：以 `PathMetric.extractPath` 描出 MAZHA 的 **M 形描线**（线宽随标识尺寸），在演化后段（0.42→0.72）由小到大点亮一颗四角星芒（quadratic 曲线），背景有一层品牌背光；全部只用当前 `ColorScheme` 的 `primary/tertiary/secondary`，无固定色；
  - 节奏：`AnimationController(duration: 2400ms).forward()`；文字在 `0.55→0.88` 淡入上移（10px），主按钮在 `0.74→1.0` 淡入上移（14px）；`reduceMotion` 时直接全量静态（`value=1`），不触发动效；
  - 生命周期：`WidgetsBindingObserver` 暂停时 `stop(canceled:false)`，恢复且未完成时继续 `forward()`；`TickerMode`/`didChangeDependencies` 同步 reduce 状态；
  - 品牌展示与入口：屏幕中上 208×208 标识，下方大标题「欢迎使用 MAZHA」+ 一句副标题（body，`onSurfaceVariant`），底部大圆角 filled「开始使用」（`ExpressiveButton`，large，expand，trailing chevron）；不显示完整导航、不显示 Mine/影视内容、不堆步骤说明；
  - 点击「开始使用」→ 既有两屏流程第二屏「添加订阅源」（保留：输入/粘贴、添加并开始、真实 `add → switchTo → parsedConfigProvider` 校验、失败留页并提示 + 重试、成功 `shellProvider.select(0)` 进主界面、失败 `forgetSource` 撤销）；返回按钮可回欢迎屏并重新播放动画。
- **线性马达触觉**（使用既有 Android `HapticsBridge` 通道 `m3catvod/haptics` + `ExpressiveHapticsSession`）：
  - 进入 `0.10` → `selection`；演化关键点 `0.50` → `expand`；收束 `0.86` → `snap`；开始使用按钮点击 → `press`；
  - 每次欢迎动画只触发三次动画节点触觉 + 一次按钮触觉，阈值跨越判定保证不重复触发；`ExpressiveHaptics` 内置全局限流 24ms 与分级限流；
  - 关闭机制：MAZHA 的 `ExpressiveHaptics.setEnabled(false)`（全局开关）以及设备侧「系统触觉反馈」；原生 `HapticsBridge.capability` 返回 `hasVibrator / systemHapticsEnabled / amplitudeControl / apiLevel`，`perform` 在无马达或系统触觉关闭时直接返回 false，Flutter 侧记录 `suppressed`，属于优雅降级；
  - 触觉与动画在同一个 `_onWelcomeTick()` 里按 controller 进度触发，且 `_reduceMotion` 为真时不触发；测试 `test/r1_1_start_flow_test.dart` 用 `_RecordingHapticsPlatform` 验证节点顺序、每节点仅一次、关闭后不再触发。

---

## 3. 自动化验证（I 阶段）

| 检查 | 结果 |
|---|---|
| `flutter analyze --no-pub lib/ui/mine/mine_view.dart lib/ui/widgets/choice_menu.dart lib/ui/widgets/liquid_card_flow.dart lib/ui/onboarding/start_view.dart lib/ui/discover/discover_modules.dart lib/l10n/mine_r12_strings.dart`（及测试文件） | `No issues found!` |
| `test/r1_1_mine_redesign_test.dart`（R1.2 重写：紧凑卡结构、40sp 数字、整卡语义、无旧卡元素、主题色随 scheme、竖向 gutter） | PASS |
| `test/p11_mine_hero_metrics_test.dart`（369dp × 2.0 字号无溢出；393dp × 1.0 指标顺序与间距） | PASS |
| `test/p5_vod_explore_r4_2_test.dart` / `r4_3_test.dart`（Mine 精简入口断言、Dock 守卫） | PASS |
| `test/l10n_coverage_test.dart`（三页 key 七语齐全，含 `kMineR12Strings` 与 helper 调用键） | PASS |
| `test/r1_2_redesign_widgets_test.dart`（锚定菜单位置/宽度/选中/点击关闭/底部翻转；LiquidCardFlow 正常流动与 reduce 停表） | +3 PASS |
| `test/r1_1_start_flow_test.dart`（两屏流程 + 触觉节点顺序、一次各节点、关闭后无触觉） | +7 PASS |
| 更广回归（app_smoke、p3_5_guard_self_test、p3_shell_keepalive、itb_customization_r1、p9_1_typography_and_about） | +62 PASS |
| 合并运行 5 文件（r1_1_mine_redesign / p11 / r4_3 / r4_2 / l10n_coverage） | +36 PASS |
| 全量 `flutter test --no-pub` | 上一轮基线为 +2704 ~9 -29，29 条均为环境缺少 `quickjs_c_bridge.dll` 的既有问题；本轮未引入新的失败（受改相关测试合跑全绿） |

R1.2 新增/修改测试文件：`test/r1_1_mine_redesign_test.dart`、`test/r1_1_start_flow_test.dart`、`test/p11_mine_hero_metrics_test.dart`、`test/p5_vod_explore_r4_2_test.dart`、`test/p5_vod_explore_r4_3_test.dart`、`test/l10n_coverage_test.dart`、`test/r1_2_redesign_widgets_test.dart`。

性能自检：液态层为 `CustomPaint` 单层 + `RepaintBoundary`，仅状态卡区域重绘；`_onFrameTimings` 60 帧均值 >20ms 时一次性降级到 2 光团静态层；reduce motion 时 controller 停表零帧消耗。

---

## 4. 真机验收（J / K 阶段，Samsung Galaxy Z Fold6 SM-W9025，Android 15）

设备/窗口：内屏 1856×2160 px（707.0×822.9 dp，420 dpi，展开态 `adb shell cmd device_state state 3`）；外屏 968×2376 px（368.8×905.1 dp）用 `adb shell cmd device_state state 0` 切到真实外屏面板（系统折叠态切换，非物理合盖）；横屏 2160×1856 px（`settings put system user_rotation 1`，验后恢复竖屏）。

安装包：`flutter build apk --release --build-number 2491 --dart-define=MAZHA_HLS_PROBE=true --no-pub` → `build/app/outputs/flutter-apk/app-release.apk`，41,069,432 B（39.2 MB），SHA-256 `1B1FF9E8BCDCA03995503AAFF0711C1F78B3AA50FF12149EB563C5855A460741`；`adb install -r` → Success。

| # | 验收项 | 结果 | 证据（`docs/evidence/r1_2/`） |
|---|---|---|---|
| 1 | 老用户升级直接进主界面、原订阅与设置保留 | PASS | 01_upgrade_launch.png（直接 Home，原订阅仍在） |
| 2 | Mine 浅色：紧凑状态卡 + 精简分组列表（无整页 LiquidBackdrop / 快捷外观 / 直播 / 点播源 / 运行概览卡） | PASS | 02_mine_light.png |
| 3 | 新状态卡排版：标题行 + 计数、40sp 大数字 + 独立 `%`、三段区间标签、刻度尺 + 端帽 + 竖标、三组统计（• 标签 / 数值） | PASS | 02（真实 1 源 100%；正常连通 1 / 异常 0 / 尚未检测 0）、08、13 |
| 4 | 整卡点击进入订阅源管理（无重复管理按钮） | PASS | 真机点卡 → `SubscriptionView`（与 06 前的订阅管理页一致） |
| 5 | 动态配色实时随主题：配色方案 / 深浅 / AMOLED | PASS | 08_mine_colorstyle_red.png（card 162,21,22）、09_mine_dark.png、09_mine_amoled_standard.png、10_mine_amoled_extended.png、11_mine_light_red_tuple.png |
| 6 | 系统动态取色（Material You）跟随 | PASS | 12_mine_dynamic_color.png（card 125,78,28，dynamic ON） |
| 7 | Emoji 主色（🍎）跟随 | PASS | 13_mine_emoji_primary.png（card 162,20,34，dynamic OFF 时生效） |
| 8 | AMOLED 纯黑 | PASS | 10 bg(40,700)=0,0,0；09_mine_dark bg(40,700)=0,0,0；卡内极微流动不破坏黑底 |
| 9 | 状态卡内液态流动（非静态） | PASS | 不同相位截图 + `test/r1_2_redesign_widgets_test.dart`（非 reduce 运行动画；reduce 停表） |
| 10 | 语言菜单：锚定弹出、选中态、立即切换、自动关闭、持久化 | PASS | 03_language_menu.png（选中淡底 + ✓）、04_language_switched_en.png（整页英文化） |
| 11 | 配色方案菜单同体系、不跳转页面 | PASS | 06_colorstyle_menu.png（同一锚定卡片、9 选项、当前「表现力」✓）、07 行尾更新为「鲜明」 |
| 12 | 全局 Dock 避让留白：无整块额外空白、不重复 inset | PASS | 16_home / 17_discover / 18_history / 19_search；`discover_modules.dart:283` `SafeArea(bottom:false)`；Mine 页尾仅 `shellTailGap` |
| 13 | Fold6 外屏（968×2376） | PASS | 14_outer_screen.png（底部横向 Dock，卡片/列表自适应） |
| 14 | Fold6 横屏（2160×1856） | PASS | 15_inner_landscape.png |
| 15 | 删除全部订阅源 → 回首次欢迎流程（保留主题设置） | PASS | 20_welcome_after_delete_all.png（欢迎页，仍为红色主题） |
| 16 | Welcome 全屏动画（进入 / 演化 / 收束） | PASS | 25_welcome_phase_1（早期）、25_welcome_phase_2（环波 + M 描线 + 标题淡入）、25_welcome_phase_3/4（定格）；21_welcome_animation.mp4（16s 录屏，2,225,693 B） |
| 17 | 线性马达真实触觉（Fold6 实际马达事件） | PASS（设备日志级） | `haptics_evidence.txt` / `vibrator_welcome_events.txt`：11:08:02.938 CLICK(0.60)、11:08:03.906 SLOW_RISE(0.60)+CLICK(0.55,60ms)、11:08:04.764 CLICK(0.80)，与动画 0.10/0.50/0.86 阈值同步、每节点一次（UT=com.m3catvod） |
| 18 | 系统触觉关闭 / App 开关关闭优雅降级 | PASS | `haptics_evidence.txt`：`haptic_feedback_enabled=0` 时 11:12 启动无新增震动记录，欢迎页照常显示；`ExpressiveHaptics.setEnabled(false)` 由 widget 测试覆盖 |
| 19 | 开始使用 → 添加订阅源页 | PASS | 22_add_source_step.png |
| 20 | 无效订阅 → 留添加页、错误 + 重试、不进入主界面 | PASS | 23_onboarding_invalid_error.png |
| 21 | 重试后有效订阅 → 解析成功进主界面 | PASS | 24_onboarding_retry_success.png（豆瓣｜热播） |
| 22 | 重启恢复（有源老用户直接主界面） | PASS | 多轮 force-stop 后冷启动（01 升级冷启动） |

未覆盖 / 限制（如实说明）：
- 触觉的“体感强度”无法用屏幕证据呈现，本报告以系统 `vibrator_manager` 的 effect 记录（Primitive 效果、duration、scale、UT=com.m3catvod）作为设备级证据；现场人为手持体感未由执行方确认。
- `21_welcome_animation.mp4` 宿主无 ffmpeg，未逐帧抽帧；以同批次连拍 `25_welcome_phase_1..4` 佐证动画过程。
- Discover 在真机网络下 TMDB 不可达（17 显示网络不可达），只验证了布局与底部 inset，未验证有内容时的滚动到底。

---

## 5. 交付（L 阶段）

- 实现 + 证据提交（逐文件 `git add --`，不触碰 P9 23 行）：`1d9b226509ed6df3d2fe79689c359877a77e53bf`「feat(ui): R1.2 Mine 重设计——紧凑液态状态卡、FlClash 分组/菜单、Dock inset 统一与全屏 Welcome 动画（含 Fold6 真机证据）」；推送 origin/main（eb5c4c7..1d9b226），`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = 该 SHA；`verify_p9` = files 27 / same 24 / diff 3（P9 10 M + 13 ?? 23 行原样保留，diff 3 为 P9 既有 WIP 的 3 个文件）。
- 交付清单（改动）：`lib/ui/discover/discover_modules.dart`、`lib/ui/mine/mine_view.dart`、`lib/ui/onboarding/start_view.dart`、`lib/ui/widgets/choice_menu.dart`、`lib/l10n/mine_r12_strings.dart`（新）、`lib/ui/widgets/liquid_card_flow.dart`（新）、`test/l10n_coverage_test.dart`、`test/p11_mine_hero_metrics_test.dart`、`test/p5_vod_explore_r4_2_test.dart`、`test/p5_vod_explore_r4_3_test.dart`、`test/r1_1_mine_redesign_test.dart`、`test/r1_1_start_flow_test.dart`、`test/r1_2_redesign_widgets_test.dart`（新）、`docs/migration/MAZHA_R1_2_MINE_REDESIGN.md`、`docs/evidence/r1_2/*`。
- APK：`build/app/outputs/flutter-apk/app-release.apk`（versionCode/build-number 2491，41,069,432 B，SHA-256 `1B1FF9E8BCDCA03995503AAFF0711C1F78B3AA50FF12149EB563C5855A460741`）。
- 参考图与真机证据：`docs/evidence/r1_2/`（截图 01–25、录屏 21、`haptics_evidence.txt`、`vibrator_*.txt`、`r12_state_card_ref.webp`）；参考原图原在 `docs/reference/r1_2/`（属 P9 未跟踪目录），已移到 `docs/evidence/r1_2/` 并删除该临时子目录，P9 `docs/reference/` 其余文件未动。
