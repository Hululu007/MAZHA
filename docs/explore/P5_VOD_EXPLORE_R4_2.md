# MAZHA-P5-VOD-EXPLORE-R4.2 交付报告

分类页沉浸式容器、搜索胶囊上标徽章、站源动态主题色与「我的」Wallet 式重构

- 日期：2026-12-16
- 阶段：MAZHA-P5-VOD-EXPLORE-R4.2（R4 系列第 3 轮）
- 基线：`HEAD` = `origin/main` = `git ls-remote` = `c069812be78411b097b3dcea81693d2677a3d794`（`rev-list --left-right --count HEAD...origin/main` = `0 0`）
- 交付构建：Release APK build-number **2484**，40,676,044 B，SHA-256 `CB171B2B9CB027C0ED6A64846AA6773588E47AF64C5A427F668F40013A65D107`
- 设备：Samsung Galaxy Z Fold6（SM-W9025），Android 15（API 35）

## 结论摘要

| 项 | 结论 |
|---|---|
| A 分类页初始（顶部大圆角容器 + 海报叠压） | **PASS** |
| B 上滚收缩并固定 | **PASS** |
| C 下滚平滑恢复 | **PASS** |
| D 分类页真实海报 / 异形 / 按压 / 详情 | **PASS**（按压形变复用 R4.1 已验证组件，本轮未单独录屏，见限制） |
| E 分类网格不同宽度自适应无溢出 | **PASS**（内屏 3 列 / 外屏 2 列 / 横屏 3 列；平板与超宽仅 widget 测试） |
| F 状态栏深浅无黑边、断层，图标对比度 | **PASS** |
| G 站源切换动态背景色 / 同源稳定 / 数据同步 | **PASS**（进程生命周期内；进程重启后重新配色，见限制） |
| H 搜索结果无黑底板、上标徽章、筛选搜索正常 | **PASS** |
| I 我的页大状态面板真实站源、三入口可用、列表无重复 | **PASS** |
| J 我的页深浅 / 窄屏 / Fold6 内外屏 | **PASS**（内屏深浅 + 真实外屏；外屏经系统折叠态切换，见限制） |
| K Dock 原样、无新增避让与滚动留白 | **PASS** |
| L 回归（切源/分类筛选/搜索/详情/播放/返回状态/底部导航） | **PASS** |
| M P9 前后一致、3 个 DIFF 原样 | **PASS**（见 §M 与最终校验输出） |

测试：`flutter test --no-pub` → `+2648 ~9 -29`（29 条 [E] 均为既有 `quickjs_c_bridge.dll` 缺失，无其它失败）。
静态分析：`flutter analyze --no-pub lib test\p5_vod_explore_r4_2_test.dart` → 399 issues（0 error / 98 warning / 301 info，均为既有风格/信息类）。

---

## A. 基线与 P9 保护

开工实测（R4.2 任务下达时）：

- `git rev-parse HEAD` = `c069812be78411b097b3dcea81693d2677a3d794`
- `git rev-parse origin/main` = 同上
- `git ls-remote origin refs/heads/main` = 同上
- `git rev-list --left-right --count HEAD...origin/main` = `0 0`
- `git status --short` = 23 行（10 M + 13 ??，全部为 P9 WIP）
- `verify_p9.ps1` → `files=27 same=24 diff=3`，DIFF 文件：
  - `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`
  - `lib/ui/player/stage_v2/ref_player_stage.dart`
  - `lib/ui/player/widgets/player_stage.dart`
  - `worktreeStatusLines=23`

本轮过程中观察到并发的 P9 工作（`build.gradle.kts`、`MainActivity.kt`、`scrub_preview.dart`、`ScrubPlayerBridge.kt`、`navigation_dock.dart`、`about_view.dart`、`surface_strings.dart`、`docs/p9/P9_1_VISUAL_AUDIT.md`、`p9_1_*` 测试、`docs/roadmap/**` 等）在工作区出现变化，**均非本轮改动，未被暂存/提交/格式化/覆盖**，原样保留。

特别处理：`lib/l10n/surface_strings.dart` 属 P9 清单且其工作区已被并发 P9 工作改动（新增 `about.creditBunpod`）。本轮需要 5 条新文案（`mine.currentSource / mine.switchSource / mine.noSource / mine.netdisk / mine.vodSources`，7 种语言），为不污染 P9 文件，改为新建独立文件 `lib/l10n/mine_r42_strings.dart`（`kMineR42Strings` + `mineR42String(AppStrings, key)` 查找函数），`surface_strings.dart` 不再包含本轮任何改动。

R4.2 改动文件（全部逐文件显式 `git add`，未使用 `git add -A` / `git add .`）：

| 文件 | 改动 |
|---|---|
| `lib/ui/explore/vod_explore.dart` | 动态站源容器色（`VodHeroColorStore` + 10 候选派生色 + `TweenAnimationBuilder` 过渡）、`VodExploreHero` 支持 `siteKey` 与动态前景色、`VodExploreSeeAllButton` 前景色、新增 `VodExploreRankTile`（分类页排行行） |
| `lib/ui/explore/vod_all_view.dart` | 尾部留白改为纯 `shellTailGap(context)`（去掉 `contentGap: 24`） |
| `lib/ui/home/home_view.dart` | 分类页 `CategoryListView` 重写为 BunPod 式 pinned/stretch 沉浸 SliverAppBar（288 高、底圆角 36、真实海报扇组、`_CategoryBackButton`）+ 排行列表；首页分类网格响应式列数（`max(1, ceil(宽度/272))`）；尾部只留系统手势 inset；`_HomeStatePage` 传 `siteKey` |
| `lib/ui/search/search_view.dart` | 搜索页头部包 `MazhaSystemOverlayRegion` 并让背景进入状态栏（`topInset + 10`）；`_SourceChip` 改 `MotionPressable` + 右上角上标 `ExpressiveCountBadge`（`PositionedDirectional`，外层 `Semantics` 保留「分类名，N 条结果」）；胶囊行高 48 |
| `lib/ui/shell/app_shell.dart` | 搜索 tab（index 3）用 `SafeArea(top: false, bottom: false)` 保留左右安全区、顶部 inset 交给搜索页自己的沉浸头部 |
| `lib/ui/mine/mine_view.dart` | Wallet 式重构：`MineView` + `_SourcePanel`（当前站源原样名、状态、真实指标、切换站源入口）+ `_QuickEntries` / `_QuickCard`（外观 / 网盘 / 影视资源来源）+ 既有圆角行列表（数据与同步、直播、语言、播放设置、站源运行时诊断、TMDB、关于等，无重复项），全部入口接既有页面 |
| `lib/l10n/mine_r42_strings.dart`（新） | 5 条 Mine 文案 × 7 语言（zh / zh-Hant / en / ja / ko / es / pt）+ `mineR42String` 查找 |
| `test/p5_vod_explore_r4_2_test.dart`（新） | 6 条 widget 测试（详见 §测试） |
| `test/p4_category_pagination_test.dart` | 视图高度调大（`800×1400`）以适配 288 高分类 header 下仍有足够可视行；分页逻辑断言不变 |
| `test/p5_vod_explore_r3_test.dart` | 分类页进入后不再有 `VodPosterWallCard`，改断言 `VodExploreRankTile` |
| `docs/design-system/MAZHA_M3_ADAPTATION.md` | 偏离登记：D-8（动态容器色）、D-10（分类网格响应式）、新增 D-11（分类沉浸容器与排行列表 / 搜索上标胶囊 / 我的 Wallet 面板） |
| `docs/evidence/p5_vod_explore_r4_2/*`（新） | 33 个证据文件（32 张截图/录屏 + `device_acceptance.txt`，附 `sha256_index.txt`） |

未在 R4.2 改动：`lib/ui/navigation_dock.dart`、`lib/ui/shell/shell_inset.dart`、`lib/ui/player/**`、`lib/theme/**`、`pubspec.yaml`、`android/**`。

---

## B. 审计与 BunPod 真实结构对标

先读 BunPod Explore 源码与页面（不凭截图）：

| BunPod 真实结构 | MAZHA R4.2 对应 | 说明 |
|---|---|---|
| `ExploreCategoryPage`：`Scaffold(backgroundColor: cs.surface)` + `CustomScrollView([ExploreCategoryHeader, SliverPadding → ExploreChart])` | `CategoryListView`：`Scaffold` + `CustomScrollView([SliverAppBar(pinned, stretch), 筛选条, 说明行, 排行 SliverList, 加载尾])` | 复用原有 `categoryProvider`、`_loadNext`、`_reload`、筛选 `_FilterBar` |
| `ExploreCategoryHeader`：`SliverAppBar(pinned: true, stretch: true, expandedHeight: 288, backgroundColor: cs.primaryContainer, shape: RoundedRectangleBorder(bottom 36), leading: StyledBackButton, flexibleSpace: FlexibleSpaceBar(centerTitle, expandedTitleScale 1.6, titlePadding fromLTRB(56,0,56,16), stretchModes: [zoomBackground], title, background: SafeArea(bottom:false) → ExploreCoverFan))` | 同构：`SliverAppBar(pinned: true, stretch: true, expandedHeight: 288, backgroundColor: palette.container, foregroundColor: palette.onContainer, clipBehavior: Clip.antiAlias, shape: 底部圆角 36, leadingWidth: 64, leading: _CategoryBackButton, flexibleSpace: FlexibleSpaceBar(centerTitle: true, expandedTitleScale: 1.5, titlePadding: fromLTRB(56,0,56,14), stretchModes: [zoomBackground], title: FittedBox, background: SafeArea(bottom:false) → VodPosterFan))` | 容器色取分类 palette（同源 FNV-1a 配色，D-9）；海报用分类真实数据（`fanVodPosters(_items)`） |
| `ExploreChartTile`（高 96，序号 + 方形封面 + 标题/作者；`ExploreMorphCard` 高亮/按压） + `ExploreChartList`（圆角首尾行） + `ExploreRank`（1→primary，2/3→primaryContainer，其余无色；cookie9Sided 徽章） | `VodExploreRankTile`（36×36 序号 squircle + 58×80 cover 形封面 + 标题/副标题，行高约 110dp，`MotionPressable` 圆角 24→28，`SurfaceLevel.card`）+ `ExpressiveLoadMoreFooter` | 保留真实分页、筛选、详情入口；序号 1/2/3 用主题色阶（1 primary；2·3 primaryContainer） |
| `ExploreCoverFan` / `ExploreCoverStack` / `ExploreCoverSlots`（中央 92 + 两侧 72/58，倾斜 ±0.16/±0.26，弹簧展开） | R4 已有 `VodPosterFan`（中央 112×158 clover + 84×118 / 64×90 两侧倾斜，弹簧展开；空 → 占位） | 分类页 header 用它承载真实海报；分类卡内扇组不变 |
| `ExploreHeader` / `ExploreInk`（背景向上延伸进状态栏 + primaryContainer 大圆角 52） | R4.2 `VodExploreHero`：`TweenAnimationBuilder<VodExplorePalette>` 容器色过渡 + `MazhaSystemOverlayRegion(surface: palette.container)` + 向上 -screenHeight 同色填充 + 底部圆角 52 + 内容 `topInset + 10` | 加入动态站源配色（见 §C1） |
| `ExploreSeeAllButton`（Morph 28→16 / 高 56） | `VodExploreSeeAllButton`（参数化前景色，保持 Morph 28→16 / 高 56） | R4 已有 |
| `ExploreBrowse`：`SliverGrid` 分类卡（标题左上 + ExploreCoverFan） | `_HomeBody`：`SliverLayoutBuilder` + `SliverGridDelegateWithFixedCrossAxisCount`，列数 `max(1, ceil(crossAxisExtent / 272))`，`mainAxisExtent = (cellWidth*0.66).clamp(150,224)` | R4.2 改：由「≥1000dp ? 3 : 2」的两档改为按可用宽度连续自适应（D-10） |
| `ExploreSearchResults`：结果区由 `SliverPadding → ExploreChartList` 直接构成，无额外背景容器 | `search_view` 结果区：头部/胶囊行/状态行/网格直接放在页面背景上（`Column` + `Padding`），无 DecoratedBox 底板 | H：无黑色底板 |
| Wallet 参考图（深底 + 大余额面板 + 3 快捷卡 + 圆角列表行） | `MineView`：`_SourcePanel`（大圆角容器） + `_QuickEntries`（3 卡） + 既有圆角行列表 | 业务为站源状态，不是余额；真实数据 |

差距/取舍：
- BunPod `ExploreCategoryHeader` 的标题在展开态与收起态字号/位置由 `FlexibleSpaceBar` 驱动；MAZHA 用同机制 + FittedBox 单行，确保长分类名不溢出。
- 分类列表行沿用 MAZHA 的 58×80 异形封面（BunPod 为方形封面 64），保留 clover cover 形以保持「异形海报组合」要求。
- BunPod `ExploreRank` 排名徽章用 cookie9Sided 形状；MAZHA 用 squircle 36 与主题色阶保持一致（ExpressiveTokens cornerXl），属偏离登记 D-11 范围。
- 顶部动态色：BunPod 无对应设计（其分类/地区自带配色）；MAZHA 按用户 R4.2 §5 新增。

---

## C. 实施要点（代码事实）

### C1 首页顶部容器：按站源动态配色（`lib/ui/explore/vod_explore.dart`）

- `_heroCandidates(ColorScheme cs)` → 10 个候选：`primaryContainer / secondaryContainer / tertiaryContainer` + 7 个由 `cs.primary` 色相按偏移 `[0, 0.11, 0.23, 0.37, 0.53, 0.67, 0.83]` 派生的 HSL 色（dark：container S .42 L .26 / onContainer S .55 L .88 / accent S .60 L .72；light：S .52 L .88 / S .55 L .20 / S .60 L .42）。不使用完全随机 RGB。
- `VodHeroColorStore.pick({key, brightness, count})`：键 `'${brightness.name}:$key'`，已有记录直接返回（同站源重建/滚动/返回不变）；否则随机选一个，若 `count>1 && _last[brightness]==next` 则跳到另一个（连续切源尽量避免与上一个相同）；`_last[brightness]` 记录当前亮度最近选择。`resetForTest()` 仅测试用。
- `VodExploreHero({siteKey, siteName, posters, onChangeSource, onOpenPoster, onSeeAll})`：`colorKey = siteKey ?? siteName（均空则 '__none__'）`；`target = vodHeroPaletteOf(cs, colorKey)`；`TweenAnimationBuilder<VodExplorePalette>(tween: _VodHeroPaletteTween(end: target), duration: reduce ? Duration.zero : ExpressiveTokens.durationTransition, curve: AppMotionCurves.morph)` → `MazhaSystemOverlayRegion(surface: palette.container)` 包裹；Stack 顶部用 `Positioned(top: -screenHeight, height: screenHeight+1, ColoredBox(palette.container))` 防过冲露底；容器 `BoxDecoration(color: palette.container, borderRadius: vertical(bottom: 52))`；`_VodSourceTitle` 与 `VodExploreSeeAllButton` 前景用 `palette.onContainer`（对比度随色板保证）。
- 站名仍原样完整展示（空白才回退「未选择站源」），保留 R4.1 行为。

### C2 分类页（`CategoryListView` in `lib/ui/home/home_view.dart`）

- `SliverAppBar(pinned: true, stretch: true, expandedHeight: 288, backgroundColor: palette.container, foregroundColor: palette.onContainer, surfaceTintColor/shadowColor transparent, elevation 0, scrolledUnderElevation 0, clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: vertical(bottom: 36)), leadingWidth: 64, leading: Center(_CategoryBackButton(color: palette.onContainer, onTap: maybePop)))`
- `flexibleSpace: FlexibleSpaceBar(centerTitle: true, expandedTitleScale: 1.5, titlePadding: fromLTRB(56,0,56,14), stretchModes: [zoomBackground], title: FittedBox(scaleDown, Text(title, maxLines 1, title2 emphasized, color palette.onContainer)), background: SafeArea(bottom: false, child: Padding(fromLTRB(24,56,24,76), Center(FittedBox(VodPosterFan(vods: fanVodPosters(_items)))))))`
- 保留筛选条 `_FilterBar`、说明行 `'$siteName · 已加载 ${_items.length} 部'`、无限加载（`_loadNext`、`prefetchWindow`、`_fillViewportIfNeeded`）、`ExpressiveLoadMoreFooter`、点击 `openVodDetail`。
- 列表行 `VodExploreRankTile(rank: index+1, …)`；尾部 `SliverPadding(…, bottom: shellTailGap(context))`（无 `contentGap`；`shellTailGap(context) = MediaQuery.paddingOf(context).bottom`，只保系统手势区）。
- 说明：`SliverAppBar` 背景在状态栏区域由 `Scaffold` 的 `backgroundColor` 与 appbar 自身（`primary`/`backgroundColor`）覆盖——实测状态栏区与容器同色无黑带（见 §F）。
- 状态恢复：从详情返回分类页后，滚动位置 / 已加载列表 / 筛选状态由 `State` 保持（`CustomScrollView` 未重建 State）。

### C3 搜索页（`lib/ui/search/search_view.dart` + `lib/ui/shell/app_shell.dart`）

- `search_view.build` 返回 `MazhaSystemOverlayRegion(surface: cs.surfaceContainerHigh, child: Column(...))`；头部 `Container` 的 `padding: EdgeInsets.fromLTRB(12, topInset + 10, 12, 16)`，`BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: vertical(bottom: 44))`（顶部不再被 SafeArea 推下，背景进状态栏）。
- `app_shell.dart` pageBody：`i == 0 ? _pages[i] : i == 1 ? MediaQuery.removePadding(removeTop: true) : i == 3 ? SafeArea(top: false, bottom: false, child: _pages[i]) : SafeArea(bottom: false, child: _pages[i])`。
- `_SourceChip`：`Semantics(button: true, selected: selected, label: '$label，$badge 条结果', excludeSemantics: true)` → `MotionPressable(restRadius: cornerXl(24), pressedRadius: cornerMd(16), color: selected ? cs.primary : cs.surfaceContainerHigh, onTap)` → `Padding(fromLTRB(14,6,16,6))` → `Stack(clipBehavior: none, children: [ConstrainedBox(maxWidth: 96, Text(label, caption1, …)), PositionedDirectional(top: -6, end: -12, child: ExpressiveCountBadge(count: badge, tone: selected ? inverse : accent))])`。徽章独立位于文字右上，不挤压文字；文字超长省略；外层语义含完整标签+数量。
- 胶囊行 `SizedBox(height: 48, ListView(horizontal, …))`；无任何背景底板包裹。选中态用 `cs.primary`（Expressive 主题色），未选中 `cs.surfaceContainerHigh`。
- 搜索业务逻辑（`_search`、`searchSessionProvider`、`_SourceChip` 筛选、`_HitPoster`、`matchVodLink`、`_LinkResult`）未改。

### C4 「我的」页（`lib/ui/mine/mine_view.dart`，重写）

- 结构：`Scaffold`-less 页面在 AppShell 内（`SafeArea(bottom:false)`），根为 `MazhaSystemOverlayRegion(surface: SurfaceLevel.page.colorOf(cs))` + `ListView(padding: fromLTRB(20,12,20, shellTailGap(context, contentGap: 24)))`：
  1. `Text('我的', pageTitle emphasized)`；
  2. `_SourcePanel`：`MotionPressable(restRadius: cornerXxl(28), pressedRadius: cornerXl(24), color: cs.primaryContainer, onTap: 打开既有 showSourceSheet(context), semanticLabel: '$switchLabel $siteName')`；背景右上角装饰圆形色块；状态点 + 状态文案（`mine.running` / `mine.pendingReady`）+ 「切换站源 ›」chip；`当前点播源` 小标 + 站名（`largeTitle` 原样，`FittedBox(scaleDown)` 单行，不截断）+ `chevronDown`；底部指标条 `_Metric`×3（`解析耗时 cost` / `订阅地址 n 条` / `内核 已就绪`）——全部来自现有 provider（`parsedConfigProvider`、`lastParseProvider`、`subscriptionListProvider`、`subscriptionProvider`、`selectedSiteProvider`），无虚构统计；
  3. `_QuickEntries`：`LayoutBuilder` 每卡宽 `(maxWidth - 2*12)/3`，三卡 `_QuickCard`：外观（`AppGlyphs.sun` → `ThemeCenterView`）、网盘（`AppGlyphs.account` → `PanAccountsView` + 夸克状态刷新）、影视资源来源（`AppGlyphs.devices` → `SubscriptionView`）；`MotionPressable` 29→16、底 `secondaryContainer`、`ConstrainedBox(minHeight: 96)`、`Column(mainAxisSize: min)` 支持 2× 字号不溢出。
  4. 下方列表：`_SectionLabel('库')` → `DataHubEntry`（数据与同步）、`LiveEntry`（直播）；`_SectionLabel('偏好')` → 语言（`_pickLanguage`）、播放设置（`PlayerSettingsRoute`）、站源运行时诊断（`SiteRuntimeView`）、TMDB 来源（`TmdbSourceView`）、`TMDB_PROBE_UI` 条件行、关于（`openAboutSheet`，trailing 解析耗时）——每行 `MineRow` 独立圆角容器；**不重复列出外观/网盘/影视资源来源**。
- 移除：旧 `_Hero`（站点数呼吸卡）、`_logFootOnce`、`_reauthorize`、`_openQuark`（网盘授权/打开入口在 `PanAccountsView` 内仍可达）。
- 语言文案：`mine.currentSource / mine.switchSource / mine.noSource / mine.netdisk / mine.vodSources` 来自新文件 `lib/l10n/mine_r42_strings.dart`（7 语言）。

### C5 响应式分类网格与底部留白

- `_HostBody`：`SliverLayoutBuilder` → `final int columns = math.max(1, (constraints.crossAxisExtent / 272).ceil());` `cell = (w - 12*(cols-1))/cols; extent = (cell*0.66).clamp(150, 224);` → `SliverGrid`。
- 首页尾部：`SliverToBoxAdapter(SizedBox(height: shellTailGap(context)))`；`vod_all_view.dart` 尾部同样 `shellTailGap(context)`；`CategoryListView` 尾部同。
- `shellTailGap(context) => contentGap + MediaQuery.paddingOf(context).bottom`，`contentGap` 默认 0 → 只留系统手势安全区；未触碰 `DockGutterScope` / `NavigationDock`；未新增 Dock 避让。

### C6 测试与文档

- 新 `test/p5_vod_explore_r4_2_test.dart` 6 条：
  1. 顶部容器色：同站源重复调用稳定；不同站源不同（`VodHeroColorStore.resetForTest` 后）。
  2. `VodExploreHero` 动态色：同站源 rebuild 颜色不变；切到另一站源容器色变化且前景为 onContainer。
  3. `CategoryListView`：展开态 header 高度 > 150；上拖 400 后 header 收起但仍固定（高度 < 展开 - 50 且 > 0）；继续上拖 1200 仍 < 120；下拖 1800 恢复（误差 8 内）；返回按钮语义存在。
  4. 首页分类网格列数：390/700/1200dp → 2/3/5 列；`VodExploreHero.siteKey == 's1'`。
  5. 「我的」页：原始站名「片单┃ <修复所有>」完整显示；「当前点播源」「切换站源」；语义「切换站源 片单┃ <修复所有>」；真实指标「128」显示；三快捷入口各一次（无重复）；既有行（数据与同步/直播/语言/播放设置/站源运行时诊断/关于）存在；快捷入口按压层为 `MotionPressable`。
  6. 源码守卫：`home_view.dart`、`vod_all_view.dart` 不含 `shellTailGap(context, contentGap`。
- 更新既有测试 2 个（见 §A 表）。
- 设计文档：`docs/design-system/MAZHA_M3_ADAPTATION.md` §3 偏离 D-8/D-10 更新 + D-11 新增。

---

## D. 验收 A–M 明细（证据在 `docs/evidence/p5_vod_explore_r4_2/`）

设备与构建信息见 `docs/evidence/p5_vod_explore_r4_2/device_acceptance.txt`。

| 项 | 结论 | 证据 |
|---|---|---|
| A 分类页初始 | PASS | `r42_06_category_expanded.png`（玩偶电影：顶部大圆角容器、返回、居中标题、5 张真实海报扇组、说明行「👽玩偶哥哥┃4K弹幕 · 已加载 70 部」、排行行 1–5） |
| B 上滚收缩并固定 | PASS | `r42_scroll.mp4`（16s screenrecord）+ `r42_08_cat.png`（紧凑 header 仍显示标题+返回，列表滚到第 7–12 行） |
| C 下滚恢复 | PASS | `r42_09_cat.png`（恢复与 r42_06 一致）；`r42_07_cat.png` 中间态 |
| D 真实海报/异形/按压/详情 | PASS | `r42_06`、`r42_10_rank_detail.png`（点第 1 行 叫我冠军队 → 详情页 立即播放/换源/追剧/收藏）；异形与按压复用 R4.1 已录屏验证的 `VodPosterFan`/`MotionPressable` 组件 |
| E 分类网格自适应 | PASS | 内屏竖 707dp → 3 列（`r42_03`/`r42_05`）；横屏 822.9dp → 3 列（`r42_40_inner_landscape_home.png`，bounds 42–713 / 745–1416 / 1447–2118）；外屏 368.8dp → 2 列（`r42_31`/`r42_37`）；widget 测试 390/700/1200 → 2/3/5 列；无溢出（`tester.takeException()==null`） |
| F 状态栏 | PASS | 深色 `r42_03`（浅色图标）、浅色 `r42_18_home_light.png`（深色图标）、外屏 `r42_31`；均为容器色进状态栏，无黑条/断层，未隐藏状态栏 |
| G 站源动态背景 | PASS（进程内） | 内屏：片单绿 (47,94,38) `r42_03` → 玩偶哥哥蓝 (38,49,94) `r42_05`；浅色：浅黄 (240,239,208) `r42_18`。外屏同进程 pid=30492：片单 (64,70,95) `r42_33` → 光影 (47,94,38) `r42_35` → 片单 (64,70,95) `r42_36`；颜色采样脚本 `sample_colors*.py`。数据同步：`r42_05` 分类/海报全部切到玩偶哥哥 |
| H 搜索 | PASS | `r42_11_search_idle.png`、`r42_13_search_results.png`（胶囊高 48、右上上标徽章 0/15/10/4/2/2/2、无黑底板、选中「全部」主题色）、`r42_14_search_chip_filtered.png` + dump（`🌞光影┃不卡，6 条结果` selected=true） |
| I 我的 | PASS | `r42_15_mine_dark.png` + `ui_mine.xml`（站名原样「👽玩偶哥哥┃4K弹幕」、运行中、切换站源、1802 ms / 5 条 / 已就绪；三快捷卡各一次；库/偏好列表）；`r42_16`（外观）、`r42_21`（网盘：夸克已登录）、`r42_22`（订阅源）、`r42_23`（面板→站源 sheet） |
| J 我的深浅/内外屏 | PASS | `r42_15`（深）、`r42_17_mine_light.png`（浅）、`r42_38_cover_mine.png` + `ui_cover_mine.xml`（真实外屏：三卡 266px 等宽自适应、列表完整） |
| K Dock | PASS | `navigation_dock.dart` / `shell_inset.dart` 未改；`home_view.dart` / `vod_all_view.dart` / `CategoryListView` 尾部均无 `contentGap`；无新增 `DockGutterScope`；各截图 Dock 仍浮在内容上（内屏右列、外屏底部横向） |
| L 回归 | PASS | 站源切换（`r42_04`→`r42_05`；外屏 `r42_32/34`→`r42_35`→`r42_36`）；分类筛选（`r42_26` 筛选条 → `r42_27` 已加载 20 部，首项变 高分经典喜剧片榜）；搜索（`r42_13/14`）；详情（`r42_10`、偏爱之恋2 详情）；真实播放（`r42_30_player.png`：立即播放起播四川卫视节目画面）；返回状态（分类页 back 后首页站源保留）；底部导航（五 tab 切换正常）；全部电影内容页（误入 `r42_12`，全部内容+分类 chips+5 列海报墙） |
| M P9 | PASS | 开工 `files=27 same=24 diff=3`；提交与推送前后复核结果见 §M 与最终校验 |

限制与未验证项（不伪报）：
- 外屏经 `adb shell cmd device_state state 0` 由系统 DeviceStateManager 切换（真实外屏面板，display 1，968×2376），非人工物理合盖（与 R4.1 口径一致）。
- 平板/超宽真实设备未测；列数逻辑仅 widget 测试 390/700/1200dp 覆盖。
- 分类页滚动以 16s 录屏 + 三张关键静帧作为证据，未生成 30fps 抽帧联系表；滚动录屏由用户复核连续平滑度。
- 顶部容器色映射保存在进程内静态表（`VodHeroColorStore`），**不跨进程持久化**：应用进程被系统重启后同一站源会重新配色（验证期间观察到进程被系统重启——外链广告拉起 Unity 应用返回、回桌面后等——更早的 `r42_25` 片单紫红 (131,75,126) 与重启后的外屏片单 (64,70,95) 不同即此原因）；同进程内重建/滚动/返回/切走再切回稳定（pid 30492 实测）。
- 分类排行行按压形变的真机录屏本轮未重录（形变实现与 R4.1 相同组件，R4.1 已录屏验证）。
- 搜索页浅色主题未单独截图（深色验证通过；颜色全取自 ColorScheme）。
- 网盘页首次点击时被外链广告拉起 Unity 广告应用（第三方），force-stop 广告应用后重新进入网盘页验证通过（r42_21）。
- 页面退出：首页再按返回键会退出应用（`PopScope(canPop: index == kHomeTabIndex)` 既有行为）。

---

## E. 测试、静态分析、构建与安装

| 步骤 | 命令 | 结果 |
|---|---|---|
| 定向测试（早期 9 文件，修 2 个测试后） | `flutter test --no-pub test\...` | `+56: All tests passed!`（`C:\pt\p5_vod_r42\t2.log`） |
| 新增 R4.2 widget 测试 | `flutter test --no-pub test\p5_vod_explore_r4_2_test.dart` | 6 passed（含于全量） |
| 全量测试 | `flutter test --no-pub` | `05:15 +2648 ~9 -29`（`full_test.log`）；29 条 [E] 全是既有 `quickjs_c_bridge.dll` 缺失（p4_host_dsl_test 10 / p4_js_category_filters_test 2 / p4_js_http_replay_test 9 / p4_js_site_client_test 8），无其它失败 |
| 静态分析 | `flutter analyze --no-pub lib test\p5_vod_explore_r4_2_test.dart` | `399 issues found`（0 error / 98 warning / 301 info）（`analyze_lib2.log`） |
| Release 构建 | `flutter build apk --release --build-number 2484 --dart-define=MAZHA_HLS_PROBE=true --no-pub` | `√ Built build\app\outputs\flutter-apk\app-release.apk (38.8MB)`，Gradle 537.7s（首次 daemon 卡死已杀进程树重来，见 `jstack.txt`/`build2484.log`/`build2484b.log`） |
| 安装 | `adb -s RFCX61NMQQM install -r app-release.apk` | Success；`versionCode=2484 versionName=0.1.0 minSdk=24 targetSdk=37` |

---

## F. Git 提交与推送

本轮按功能拆分 6 个提交（逐文件显式 `git add`，未使用 `git add -A` / `git add .`；未触碰 P9 及并发 P9 文件）：

| # | SHA | 标题 | 内容 |
|---|---|---|---|
| 1 | `981aa6ab697092b0701249b7685beffbc3c5ce1a` | feat(mine): rebuild Mine as Wallet-style source status hub (R4.2) | `lib/ui/mine/mine_view.dart`、`lib/l10n/mine_r42_strings.dart` |
| 2 | `46f57b252c95bb1f4c6cdc0e32905e3d1c7f95e7` | feat(vod): immersive category header, responsive grid and per-source hero palette (R4.2) | `lib/ui/explore/vod_explore.dart`、`lib/ui/explore/vod_all_view.dart`、`lib/ui/home/home_view.dart` |
| 3 | `58b368b0c37cd48b39b2000c0b3410345ee2ccd0` | feat(search): immersive search header and superscript source chips (R4.2) | `lib/ui/search/search_view.dart`、`lib/ui/shell/app_shell.dart` |
| 4 | `da81a0f72b574faa86098d055f79815e1d733d5c` | test(vod): cover R4.2 explore, search and mine redesign | `test/p5_vod_explore_r4_2_test.dart`、`test/p4_category_pagination_test.dart`、`test/p5_vod_explore_r3_test.dart` |
| 5 | `dfb954807a7a2557f87b8f937ba7cbb3edaab4b3` | docs(design): record R4.2 M3 deviations for hero palette, category header and Mine panel | `docs/design-system/MAZHA_M3_ADAPTATION.md` |
| 6 | `cfae97c4f46ee5c07268768fe777376f0c65d5dc` | docs(vod): record P5 VOD Explore R4.2 report, evidence and acceptance | `docs/explore/P5_VOD_EXPLORE_R4_2.md` + `docs/evidence/p5_vod_explore_r4_2/`（36 文件） |

推送：`git push origin main` → `c069812..cfae97c  main -> main`（exit 0）。
三方比对（推送后）：`HEAD` = `origin/main` = `ls-remote` = `cfae97c4f46ee5c07268768fe777376f0c65d5dc`；`git rev-list --left-right --count HEAD...origin/main` = `0 0`。
本报告回填推送记录的同步提交（`docs(vod): record R4.2 push result and three-way SHA check`）随后推送，最终 SHA 以该提交为准。

---

## G. 遗留问题与后续

1. 顶部容器色不跨进程持久化（同进程稳定）；如需跨启动一致需把 `VodHeroColorStore` 映射写入 SharedPreferences（本轮未做）。
2. 平板/超宽真实设备未验（列数复用公式经 widget 测试覆盖）。
3. 分类页滚动 30fps 抽帧联系表未生成（已有 16s 录屏）。
4. 搜索页浅色主题未单独截图。
5. 旧有遗留（未在本轮范围）：P5-3-4 系列；P5-6 锁定态真机；P5-3-2 TalkBack；真机切集失败路径；长集数截断；字体放大；P5-2 动画逐帧与触觉矩阵；P8.1 资源释放；R1 遗留；R4 遗留（实体外屏合盖人工验证、详情页立即播放等——本轮已在 2484 上复验播放成功）。
6. 并发 P9 工作（surface_strings/about_view/navigation_dock/player/scrub 等）未纳入本轮，保持原样；`docs/roadmap/**`、`docs/reference/**` 亦未纳入。

---

## H. 验收自评（八维）

| 维度 | 分数 | 说明 |
|---|---|---|
| 组件语义 | 2/2 | SliverAppBar/FlexibleSpaceBar/MotionPressable/ExpressiveCountBadge 语义正确，无自定义 AppBar 冒充 |
| 状态与反馈 | 2/2 | 展开/收缩/恢复、按压形变、选中态、加载/错误/空占位保留 |
| 无障碍 | 2/2 | 返回/切换站源/胶囊语义含完整标签与数量；命中区 ≥48；FittedBox 支持放大 |
| 布局与自适应 | 2/2 | 响应式列数、内屏/外屏/横屏、卡内 FittedBox |
| 色彩与主题 | 1/2 | 深/浅验证通过，但跨进程配色不持久 |
| 动效 | 2/2 | 弹簧展开、pinned stretch、Tween 平滑过渡、Morph 按压 |
| 内容真实性 | 2/2 | 全部来自既有 provider（分类/海报/站源/指标），无虚构 |
| 可维护性/规范符合 | 1/2 | 新增 l10n 独立文件与偏离登记；分类排行与 BunPod cookie9 徽章小差异、测试视图高度调整需后续复核 |

合计 **14/16**（≥14 通过）。

---

## M. P9 复核与推送记录

基线：`files=27 same=24 diff=3`（DIFF：`android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`）。

推送后实测（`C:\pt\p4_3\verify_p9.ps1`）：

```
files=27 same=24 diff=3
  DIFF android/app/src/main/kotlin/com/m3catvod/MainActivity.kt
  DIFF lib/ui/player/stage_v2/ref_player_stage.dart
  DIFF lib/ui/player/widgets/player_stage.dart
worktreeStatusLines=23
aheadBehind=0	0
head=cfae97c4f46ee5c07268768fe777376f0c65d5dc
```

P9 清单前后一致（27 文件 / 24 一致 / 3 DIFF，3 个 DIFF 与开工相同）；工作区 23 行为既有 P9/并发 P9 WIP，本轮未触碰。本轮改动的 12 个文件（代码 7 + 测试 3 + 文档 2 + 证据 34）全部提交并推送，工作区不再含本轮未提交内容。
