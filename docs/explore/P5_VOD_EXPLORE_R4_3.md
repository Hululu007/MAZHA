# MAZHA-P5-VOD-EXPLORE-R4.3 交付报告

## 结论摘要

R4.3（BunPod 对齐：可收缩头部 / 海报 Morph / 搜索无黑底 / Mine 重构 / 液态玻璃三档 / 全局转场规范）已全部实施并真机验收：

- 首页：`SliverPersistentHeader` 可收缩顶栏（368 → 56dp，圆角 52 → 36），上滚固定、回滚恢复；真实海报扇组以 Hero 共享元素飞入分类页 / 查看全部页。
- 分类页 & 查看全部页：统一沉浸 `SliverAppBar`（288dp，底部圆角 36）+ 扇组 + 标题 + 自适应海报网格（`SliverGridDelegateWithMaxCrossAxisExtent(148)`）；查看全部是 20→255 部全量海报网格 + 分类胶囊。
- 搜索：页面自绘 `SurfaceLevel.card` 主题底（不再透出 AppShell 近黑 page 色）；来源胶囊重做，数量角标位于按压层外（`Stack(clipBehavior: Clip.none)`，不裁切、不占胶囊内部空间）。
- Mine：大状态面板（真实订阅源数量大数字 / 当前点播源原样站名 / 运行态绿点 / 循环播放抽象动效可随减弱动效与 TickerMode 暂停 / 指标条），**无切换点播源入口**；三张等宽等高快捷卡（外观 / 网盘 / 直播）；列表补「订阅源」行、移除旧「直播」行。
- 外观页：液态玻璃三档可视预览选择器（关闭 / 标准 / 高质量，真实 `BackdropFilter` 样片、选中边框与勾），真实驱动 `AppearanceNotifier.setLiquidGlassMode` 持久化并由 `AppFrame` 的 `LiquidGlassScope/Host` 消费。
- 全局转场：Android `FadeForwardsPageTransitionsBuilder(backgroundColor: 页面色)`，iOS/macOS 走 material_ui 默认 Cupertino；转场规范与偏离登记写入 `MAZHA_M3_ADAPTATION.md`（§2.13 + D-12 … D-16）。
- Dock 原样不动；`shellTailGap(context)` 只留系统手势安全区，未新增避让 / 未新增 `contentGap` 留白。

自动化：`flutter test --no-pub` → **+2658 ~9 -29**（29 条 `[E]` 全为既有 `quickjs_c_bridge.dll` 缺失）；`flutter analyze --no-pub lib test/p5_vod_explore_r4_3_test.dart` → **0 error**（397 issues：97 warning / 300 info，均既有类）。

## A. 基线与 P9 保护

- 基线：`HEAD=origin/main=ls-remote=9bc7792dfd20f5a544a50d76e4d86053e1546291`，`aheadBehind 0 0`，`git status --short` 23 行 P9/并发 WIP。
- P9 清单：27 文件（锚点 `C:\pt\p4\p9_manifest_before.txt`）；提交前 `verify_p9.ps1` → `files=27 same=24 diff=3`（DIFF：`android/app/src/main/kotlin/com/m3catvod/MainActivity.kt`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`，均为基线已有 diff）、`aheadBehind=0 0`、`head=9bc7792…`。
- 本轮未改动、未暂存、未提交任何 P9 / 并发 WIP 文件（`android/app/build.gradle.kts`、`MainActivity.kt`、`docs/p9/P9_1_VISUAL_AUDIT.md`、`lib/l10n/surface_strings.dart`、`about_view.dart`、`navigation_dock.dart`、`ref_player_stage.dart`、`scrub_preview.dart`、`player_stage.dart`、`test/p9_1_scrub_preview_test.dart`、`ScrubPlayerBridge.kt`、`docs/roadmap/**`、`docs/reference/**`、`docs/evidence/p91/**`、`test/p9_1_*.dart` 均未碰）。新增文案放入独立 `lib/l10n/mine_r43_strings.dart`，不动 `surface_strings.dart`。

## B. BunPod 对标要点与 MAZHA 映射

| BunPod 事实 | R4.3 MAZHA 落地 |
|---|---|
| `common/theme/material_themes.dart`：Android FadeForwards / iOS Cupertino | `lib/theme/app_theme.dart`：Android `FadeForwardsPageTransitionsBuilder(backgroundColor: SurfaceLevel.page.colorOf(cs))`；其余平台走 material_ui 默认（iOS/macOS Cupertino） |
| `explore_header` → `MaterialPageRoute` | 首页 / 分类 / 查看全部跳转保持 `MaterialPageRoute`，无自定义花哨转场 |
| `ExploreFlyingCover` Hero + SpringHeroCurve，旋转放 Hero 内 | `VodPosterFan.heroTagPrefix` / `_FanPoster.angle`：`Hero(tag: '<prefix>-<i>', transitionOnUserGestures: true, child: Transform.rotate(angle, …))`（旋转进 Hero，飞行保留倾角）；曲线沿用 Flutter Hero 默认 |
| 分类页 `SliverAppBar` pinned + stretch（expandedHeight 288，圆角 36，fan 标题区） | `CategoryListView` 与 `VodAllView._AllHeader` 统一；背景取 `vodHeroPaletteOf` |
| 封面网格 maxCrossAxisExtent 148、0.54 | `VodPosterWallSliver` / 分类 / 查看全部统一 |
| 搜索胶囊结果 & 来源 chip | 自绘 `SurfaceLevel.card` 根 + 胶囊重做（同一 `_SourceChip` 语义） |
| 三档液态玻璃 | `LiquidGlassMode{none, standard, ultra}` 已存在；新增 `LiquidGlassPicker` 三张真实样片卡；真实消费方 `AppFrame` 未改 |

偏离登记（`docs/design-system/MAZHA_M3_ADAPTATION.md` §3）：
- **D-12** Android 页面转场改 FadeForwards（对标 BunPod）；背景色 `backgroundColor` 显式传 `SurfaceLevel.page` 防黑缝；Hero 仍用默认曲线（未引入 SpringHeroCurve 自定义曲线）。
- **D-13** 首页顶栏由 `VodExploreHero` 卡片改为可收缩 `SliverPersistentHeader`（368→56dp，圆角 52→36，t 阈值 0.7/0.6），紧凑栏提供「切换点播源」与「全部」入口；首页扇组作为 Hero 共享源（`vod-hero-<colorKey>-<i>`）。
- **D-14** 查看全部与分类页同构：沉浸 `SliverAppBar`（288dp / 圆角 36 / 居中标题 / 扇组背景）+ 海报网格；查看全部标题「查看全部」+ 站名副行 + 分类胶囊。
- **D-15** Mine 重构：订阅源大状态面板（无站源切换入口，切换收口到首页顶栏）、三快捷卡（外观 / 网盘 / 直播）、循环播放动效遵循 reduceMotion 与 TickerMode/生命周期暂停。
- **D-16** 搜索页自绘 `SurfaceLevel.card` 底色（修复深色下近黑底板观感）；来源胶囊徽章移至按压层外（`Stack(clipBehavior: Clip.none)` + `PositionedDirectional(top:-6, end:-6)`），不占用标签空间；保留无障碍语义。
- 新增 §2.13「全局页面转场规范」7 条 (Android FadeForwards+页面色 / iOS 默认 / MaterialPageRoute / Hero 规则与旋转内含 / 首帧预取 / 沉浸头与网格 / reduceMotion 生效)。

## C. 实施要点（代码事实）

### C1 首页可收缩顶栏与 Hero（`lib/ui/explore/vod_explore.dart`、`lib/ui/home/home_view.dart`）
- `kVodExploreHeaderExpanded = 368`、`kVodExploreHeaderCompact = 56`；`VodExploreHeaderSliver({siteKey, siteName, posters, onChangeSource, onOpenPoster, onSeeAll})` → `SliverPersistentHeader(pinned: true, delegate: _VodExploreHeaderDelegate(topInset: MediaQuery.padding.top, target: vodHeroPaletteOf(cs, colorKey), heroTagPrefix: 'vod-hero-$colorKey', …))`。
- 颜色 `TweenAnimationBuilder<VodExplorePalette>`（`_VodHeroPaletteTween`，`AppMotionCurves.morph`）；`extent = (maxExtent - shrinkOffset).clamp(min, max)`、`t = (shrinkOffset/delta).clamp(0,1)`；底圆角 `52 - 16t`。展开层 `IgnorePointer(t > 0.7)` + `Opacity(1 - t/0.7)` + `translate(0, -20t)`：76 高 `_VodSourceTitle`（Semantics "切换点播源：$siteName"）/ 150 高 `VodPosterFan`（Hero）/ `VodExploreSeeAllButton`。紧凑层 `top: topInset, height: 56`，`IgnorePointer(t < 0.6)`、`Opacity((t-0.6)/0.4)`：站名 + chevronDown（同语义）+「全部」+ chevronForward（Semantics "查看全部"）。外层 `MazhaSystemOverlayRegion(surface: palette.container)`、`ClipRRect`、`Stack(clipBehavior: Clip.hardEdge)`。
- `VodPosterFan.heroTagPrefix`：每个扇位 `Hero(tag: '<prefix>-<i>', transitionOnUserGestures: true, child: Transform.rotate(angle, poster))`；`animate: false` 到达页首帧直接展开。
- 首页 `_HomeBodyState` 传 `posters: fanVodPosters(widget.home.list)`、`onSeeAll → MaterialPageRoute(VodAllView(siteKey, siteName))`；`_HomeStatePage`（加载/错误态）传 `posters: const <Vod>[]`。
- 分类磁贴点击前先 `ProviderScope.containerOf(context, listen:false).read(categoryProvider((siteKey, tid, page: 1)))`，把 `fanVodPosters(asData?.value.list ?? const [])` 作为 `CategoryListView(initialVods: …)` 首帧海报，Hero 目标 tag `vod-cat-$siteKey-$typeId-$i` 与来源一致。

### C2 分类页 / 查看全部（`lib/ui/home/home_view.dart`、`lib/ui/explore/vod_all_view.dart`）
- `CategoryListView`：新增 `initialVods`（initState `_items.addAll` 后仍 `_loadNext()` 合并去重）；`SliverAppBar(pinned: true, stretch: true, expandedHeight: 288, 背景 palette.container, 前景 onContainer, clipBehavior antiAlias, 底圆角 36, leadingWidth 64, leading _CategoryBackButton 48×48)`；`FlexibleSpaceBar(centerTitle: true, expandedTitleScale: 1.5, stretchModes [zoomBackground], title FittedBox(标题, title2 emphasized))`；背景 `SafeArea(bottom:false, Padding(24,56,24,76), Center(FittedBox(VodPosterFan(animate:false, heroTagPrefix: 'vod-cat-$siteKey-$typeId'))))`；主体由 `VodExploreRankTile` 列表改为 `VodPosterWallSliver(vods: _items, siteName, padding: fromLTRB(16,8,16, shellTailGap(context)), onTap: openVodDetail)`。
- `VodPosterWallSliver({vods, siteName, onTap, showSource=false, padding=EdgeInsets.zero})` → `SliverGrid(SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 148, mainAxisSpacing: 16, crossAxisSpacing: 12, childAspectRatio: 0.54))` → `VodPosterWallCard`。
- `VodAllView` 重写（~338 行）：`Scaffold(backgroundColor: SurfaceLevel.page.colorOf(cs))` + `CustomScrollView`：`_AllHeader`（与分类同构的 288dp 沉浸头；标题 `查看全部` + 站名副行；扇组 `heroTagPrefix: 'vod-hero-$colorKey'`，与首页 Hero 对应；错误/加载态同样有头）；分类胶囊行 `ExpressiveChip(role: action)`；计数行「站名 · 共 N 部」；空态 `ExpressiveEmptyState`；否则 `VodPosterWallSliver`。
- 分类胶囊点击在 `_openCategory` 中预取 `categoryProvider` 拿首批 poster 作为 `initialVods` 进入 `CategoryListView`（与首页磁贴同一路径）。

### C3 搜索（`lib/ui/search/search_view.dart`）
- build 根：`Material(color: SurfaceLevel.card.colorOf(cs))` → `MazhaSystemOverlayRegion(surface: cs.surfaceContainerHigh)` → 头部容器（surfaceContainerHigh 底、底圆角 44）+ 结果区。深色下页面底色 from near-black (`surface`) 变为 `surfaceContainer`，消除「黑底板」观感。
- 结果区芯片行：`SizedBox(height: 52)` + 横向 `ListView(clipBehavior: Clip.none, padding: h16)`，每枚 `_SourceChip` 外包 `Padding(right: 14)`。
- `_SourceChip`：外层 `Semantics(button, selected, label: '$label，$badge 条结果', excludeSemantics)` → `Stack(clipBehavior: Clip.none, [MotionPressable(color: selected ? primary : surfaceContainerHighest, child: ConstrainedBox(maxWidth: 148, Padding(h14, v8, Text(居中, caption1, w600/w500, ellipsis)))), PositionedDirectional(top: -6, end: -6, ExcludeSemantics(ExpressiveCountBadge(count: badge, tone: selected ? inverse : accent)))]`；徽章位于按压层之外 → 不被圆角裁剪、不占标签宽度。
- 空框热词 chips 底色改 `surfaceContainerHighest`（与页面 `SurfaceLevel.card` 区分）；所有 `shellTailGap(context, contentGap: 24)` 改为 `shellTailGap(context)`（结果网格 / 热词 / 链接结果三处）。

### C4 Mine（`lib/ui/mine/mine_view.dart`、`lib/l10n/mine_r43_strings.dart`、`lib/ui/icons/app_glyphs.dart`）
- `MineView` build：`sites = parsed?.siteCount ?? timing?.siteCount ?? 0`、`urls = subscriptionListProvider.urls.length`、`ready = sites > 0`、`statusLabel = mine.running / mine.pendingReady`、站名原样不裁剪（空→"未选择站源"）、`cost` 取 `elapsedMs`/`timing.millis`/`—`。
- `_SubscriptionPanel`（Stateful，`SingleTickerProviderStateMixin, WidgetsBindingObserver`）：`AnimationController(duration: 6s)` 循环；`didChangeDependencies → _syncLoop()` 读 `ExpressiveSpringProfile.reduceMotionOf(context)` 与 `TickerMode.valuesOf(context).enabled`，任一不满足则 `stop`；`didChangeAppLifecycleState` 非 resumed 停、resumed 恢复；dispose 移除 observer 与控制器。布局：`primaryContainer` 圆角 28 面板 + 右上装饰圆；状态行（`AnimatedContainer` 10×10 圆点，ready 时 `#4ADE80` + 光晕）、大数字 `count`（64/w800/-2.4）+ 小字「订阅源」、`currentLabel` + 站名 FittedBox 原样、右侧 88×88 `_LoopPlayPainter`（旋转弧 + 轨道点 + 播放三角）；指标条 `fg@.08` 内含 `parsed 耗时 / N 条 订阅地址 / 内核状态`，`textScaler ≥ 1.6` 时折两行。**面板无 onTap、无切换按钮、无 chevronDown**（`source_sheet.dart` 不再 import）。语义无 "切换站源"。
- `_QuickEntries`：`IntrinsicHeight(Row(crossAxisAlignment: stretch, [Expanded(_QuickCard(palette, 外观, ThemeCenterView)), 12, Expanded(_QuickCard(resources, 网盘, PanAccountsView→reload)), 12, Expanded(_QuickCard(liveTv, 直播, LiveView))]))`；`_QuickCard`：`MotionPressable(restRadius cornerXl → cornerMd, color secondaryContainer)` + `SizedBox(width: double.infinity)`（修复 MotionPressable 内 `Align(widthFactor: 1)` 导致卡片宽度收缩到内容宽的问题）+ `ConstrainedBox(minHeight: 100)` + `Column(center)[40×40 squircle icon, 8, FittedBox(label)]`。
- 列表：库 → `DataHubEntry` + `_Row(AppGlyphs.link, label: '订阅源', trailing: '$urls', onTap → SubscriptionView)`（替代原「影视资源来源」快捷卡 + 原「直播」列表行；LiveEntry 已从 Mine 移除）；偏好保留语言 / 播放设置 / 站源运行时诊断 / 影视资料来源 / TMDB 探针 / 关于。
- `lib/l10n/mine_r43_strings.dart`：`mine.subscriptions`（订阅源 / Subscriptions / … 7 语）、`mine.live`（直播 / Live / … 7 语）；`mineR43String(AppStrings s, String key)`。
- `AppGlyphs.liveTv`：新增直播语义自绘 glyph（圆角屏 + 天线 + 播放三角）；外观→`palette`、网盘→`resources`。

### C5 液态玻璃三档（`lib/ui/theme/liquid_glass_picker.dart`、`theme_center_view.dart`）
- `LiquidGlassPicker({selected, onChanged})`：Row 三等分 `_GlassModeCard(mode, selected, onTap: () => onChanged(mode))`；key `Key('liquid-glass-tier-${mode.name}')`；`Semantics(button, selected, label: mode.label, excludeSemantics)`；`AnimatedContainer`（`ExpressiveTokens.durationMedium` / `AppMotionCurves.morph`）选中边框 primary 2px + primaryContainer 底 + 右上角勾；未选中 surfaceContainerHighest@.65 + outlineVariant@.5。
- 样片 `_GlassSample`：渐变背景 + 硬边圆点；none → 平涂无模糊；standard / ultra → `BackdropFilter(key: Key('liquid-glass-blur-${mode.name}'), ImageFilter.blur(sigma 8 / 20))`，ultra 叠加顶部高光条与更强渐变/描边。`sigma = none 0 / standard 8 / ultra 20`，shellAlpha `.24 / .32`。
- `ThemeCenterView` 的液态玻璃 `_Section` child 由 `CapsuleSegmented<LiquidGlassMode>` 换成 `LiquidGlassPicker(selected: settings.liquidGlassMode, onChanged: notifier.setLiquidGlassMode)`；真实 `AppAppearanceNotifier.setLiquidGlassMode` 走既有 `_save` 写 `appearance_settings`（键 `liquidGlass`），`AppFrame` → `LiquidGlassScope(enabled: glassEnabled && !transitioning, quality: glassUltra ? ultra : standard)` + `LiquidGlassHost(enabled: …)` 消费（`dialog/foot_bar/navigation_dock/popup/scaffold/switch/liquid_glass_capture/theme_preview` 既有消费方无需改）。

### C6 页面转场（`lib/theme/app_theme.dart`）
- `_pageTransitionsThemeOf(cs)`：`final page = SurfaceLevel.page.colorOf(cs); PageTransitionsTheme(builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: page)})`；`buildAppTheme` 的 `pageTransitionsTheme` 用它；iOS/macOS 走 material_ui 默认 Cupertino，其余平台默认回退。移除 `animations` `SharedAxisPageTransitionsBuilder` 依赖导入。

## D. 验收 A–N 明细（证据 `docs/evidence/p5_vod_explore_r4_3/`）

> 设备：Samsung Galaxy Z Fold6 SM-W9025，Android 15/API35，420dpi；内屏 1856×2160 = 707.0×822.9dp（`device_state=3`）；外屏 968×2376 = 368.8×905.1dp（`cmd device_state state 0` 系统折叠态切换，非人工物理合盖）；横屏 2160×1856（`cmd window user-rotation lock 1` → ROTATION_90，后 lock 0 恢复）。
> 最终 APK：build-number 2485，40,734,160 B，SHA-256 `135CB694F508B6115CBDBAA97074218704A4D44A751EAD576D0A4B4112B57BB3`；首轮 2485 为 40,734,040 B / `078BB68C…F859`（r43_01–r43_18 采自首轮，差异仅 Mine 快捷卡宽度约束；r43_19 起为最终版）。

| 项 | 结论 | 证据 |
|---|---|---|
| A 首页展开（368dp 头部 + 真实扇组 + 查看全部） | PASS | `r43_01_home_expanded_dark.png` |
| B 首页上滚收缩并固定（56dp 紧凑栏 + 标题 + 全部） | PASS | `r43_02_home_collapsed_fixed.png`、`r43_02_home_scroll.mp4` |
| C 首页回滚恢复展开 | PASS | `r43_03_home_restored.png` |
| D 首页→分类 Hero 转场（首帧真实海报） | PASS | `r43_14_home_to_category_wanou.mp4`、`r43_13_category_wanou_expanded.png`、`r43_04_home_to_category.mp4` |
| E 分类页滚动收缩 / 恢复 | PASS | `r43_14_category_wanou_collapsed.png`、`r43_15_category_wanou_restored.png`、`r43_10_category_guochan_expanded.png` |
| F 查看全部（头部 + 分类胶囊 + 网格 + 上滚固定） | PASS | `r43_35_all_view_from_home.png`、`r43_07_all_view_expanded.png`、`r43_08_all_view_collapsed.png`、`r43_08_all_view_scroll.mp4`、`r43_10_all_to_category.mp4`、`r43_35_home_to_all.mp4` |
| G 网格自适应（内屏 5 列 / 外屏 3 列 / 横屏 3 列首页） | PASS | `r43_13…`、`r43_32_outer_category.png`、`r43_33_outer_category_collapsed.png`、`r43_34_inner_landscape_home.png` |
| H 搜索页无黑底板 | PASS | `r43_16_search_idle.png` |
| I 搜索来源胶囊 + 上标徽章在外侧 | PASS | `r43_17_search_results.png`、`r43_18_search_results_done.png` |
| J Mine 大状态面板（真实订阅源 5、当前源、绿点、动效、指标；无切换入口） | PASS | `r43_19_mine_dark.png`、`r43_19_mine_loop.mp4`、`r43_26_mine_light.png`、`r43_28_mine_dark_restored.png` |
| K 液态玻璃三档选择器真实生效与持久化 | PASS | `r43_21_theme_center_glass_ultra.png`、`r43_22_glass_off.png`、`r43_23_glass_standard.png`、`r43_24_glass_ultra.png`、`r43_21_glass_switch.mp4` |
| L 三快捷卡 + 入口（外观/网盘/直播） | PASS | `r43_20_theme_center_top.png`、`r43_30_pan_accounts.png`、`r43_29_live_view.png`、`r43_25_theme_center_light.png`、`r43_27_home_light.png` |
| M Dock 原样，无新增避让 / 额外底部留白 | PASS | 外屏 `r43_31_outer_home.png`（底部横向 dock）；守卫测试；源码 shellTailGap 仅 `shellTailGap(context)` |
| N P9 保护（27 清单 same=24 diff=3；工作区 23 行 P9 原样） | PASS | `device_acceptance.txt`、提交前后 verify_p9 |

限制（详见 `docs/evidence/p5_vod_explore_r4_3/device_acceptance.txt` 末尾 7 条）：
1. 外屏为 DeviceStateManager 切换（非人工合盖）。
2. 「光影 | 不卡」源分类第一页仅 5 部且第二页请求 >60s 未返回（页脚停留加载更多）；分类滚动验收改用「玩偶哥哥」源（70 部）。`_fillViewportIfNeeded` 与 R4.2 相同，widget 测试覆盖短列表自动补页；属站源侧行为。
3. 录屏未抽帧分析，静态截图 + mp4 人工复核。
4. 横屏仅真机验收首页（分类 3 列）。
5. Mine 快捷卡宽度修复（`SizedBox(width: double.infinity)`）为真机自查后补做，测试加「卡片表面宽 > 90、高 ≥ 100」断言。
6. 液态玻璃样片使用真实 `BackdropFilter`（sigma 8/20）；界面真实折射质量仍由 `AppFrame` 的 `LiquidGlassScope.quality` 全局消费。
7. 站源颜色映射仍为进程内静态表（`VodHeroColorStore`），不跨进程持久化（同 R4.2）。

## E. 测试、静态分析、构建与安装

- 定向：`flutter test --no-pub test/p5_vod_explore_r3_test.dart test/p5_vod_explore_r4_test.dart test/p5_vod_explore_r4_1_test.dart test/p5_vod_explore_r4_2_test.dart test/p5_vod_explore_r4_3_test.dart` → 全绿（r4_3 新增 10 条）。
- 全量：`flutter test --no-pub` → **+2658 ~9 -29**（29 [E]：p4_host_dsl 10、p4_js_category_filters 2、p4_js_http_replay 9、p4_js_site_client 8 —— 既有 `quickjs_c_bridge.dll` 缺失，无其它失败）；日志 `C:\pt\p5_vod_r43_fulltest2.log`。
- 静态：`flutter analyze --no-pub lib test/p5_vod_explore_r4_3_test.dart` → 0 error / 97 warning / 300 info（397 issues）。
- 构建：`flutter build apk --release --build-number 2485 --dart-define=MAZHA_HLS_PROBE=true --no-pub`（两次：首轮 40,734,040 B `078BB68C…`，最终 40,734,160 B `135CB694…`）；`adb install -r` 成功；versionCode 2485 / versionName 0.1.0 / minSdk 24 / targetSdk 37。
- 测试新增 `test/p5_vod_explore_r4_3_test.dart`（10 条）覆盖：首页顶栏收缩/固定/恢复与紧凑栏语义；分类顶栏；Hero 配对与 initialVods 首帧；VodAllView 头部/网格/分类 chips（含 Hero tag、`查看全部`、`共 N 部`、`VodPosterWallCard`）；分类页自适应列数（390/800/1200dp → 3/5/8 列且首行同列）；搜索页根 `Material(SurfaceLevel.card)` 配色、胶囊徽章在胶囊外侧（徽章 rect 在胶囊 rect 之外 / right 超出）、无黑底；Mine 真实订阅源数量（SharedPreferences `subscription_urls` + `subscriptionListProvider.load()` → 显示 `3`）、无 "切换站源" 按钮 / 无该语义、内容无 `showSourceSheet` 调用、三快捷卡等尺寸 + 表面宽度撑满（`DecoratedBox` 宽 > 90、高 ≥ 100）、点第三卡 `直播` 进入 `LiveView`（测试结束卸载避免 30s Timer）；液态玻璃三档 picker 渲染（none 无 `BackdropFilter`，standard sigma 8，ultra sigma 20 + 高光）、`setLiquidGlassMode` 持久化与容器重载读回、AppFrame 消费 `glassEnabled/glassUltra`；Dock 守卫（R4.3 五文件不含 `DockGutterScope/NavigationDock/shellBottomInset`，且 `shellTailGap` 调用行不带 `contentGap`）；`buildAppTheme` Android → `FadeForwardsPageTransitionsBuilder`。

## F. Git 提交与推送

分功能显式提交（逐文件 `git add --`，未用 `-A`/`.`；不碰 P9）：
1. `09f34f6` feat(explore): R4.3 首页可收缩顶栏、海报网格与 Hero 共享封面（vod_explore.dart / vod_poster_fan.dart / vod_all_view.dart / home_view.dart）
2. `1926f1b` feat(search): R4.3 搜索页主题底色与来源胶囊上标修复（search_view.dart）
3. `d3741bc` feat(mine): R4.3 订阅源大状态面板、三快捷卡与直播入口（mine_view.dart / mine_r43_strings.dart / app_glyphs.dart）
4. `10979da` feat(theme): R4.3 液态玻璃三档预览选择器与 Android FadeForwards 转场（theme_center_view.dart / liquid_glass_picker.dart / app_theme.dart）
5. `a299df2` test(vod): R4.3 首页/分类/搜索/Mine/玻璃三档测试与既有断言适配（5 个 test 文件）
6. `b3f9062` docs(design+evidence): R4.3 转场规范 D-12..D-16、交付报告与真机验收证据（`MAZHA_M3_ADAPTATION.md` + 本报告 + `docs/evidence/p5_vod_explore_r4_3/` 38 文件 + `device_acceptance.txt`）
7. 推送回填提交（本段更新，见 git log）

推送：`git push origin main`（远端 https://github.com/zuopie2024/MAZHA.git）；首次连接 SSL 握手失败、重试 1 次成功；三方核对 `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `b3f90627bea516119a64a421fb063dd36257d990`（推送时）；`git log --oneline origin/main..HEAD` 为空；`verify_p9.ps1` 复核 `files=27 same=24 diff=3`、`worktreeStatusLines=23`（仅 P9/并发 WIP）、`aheadBehind 0 0`。

## G. 遗留问题

- 真实站源「光影 | 不卡」分类第二页长时间无响应（页脚加载更多）—— 站源侧，需要时可按站源记录排查（未改翻页逻辑）。
- Hero 转场使用 Flutter Hero 默认曲线（BunPod `SpringHeroCurve` 未引入；偏离 D-12 已登记）。
- 横屏下分类/搜索/外观整页待真机补充验收（当前只有首页横屏 + widget 测试）。
- 既有：quickjs_c_bridge.dll 缺失 29 条测试失败；P5-3-4 等既有遗留不变。

## H. 验收自评（八维，满分 16）

| 维度 | 分 | 说明 |
|---|---|---|
| 信息层级 / 视觉 | 2 | 首页沉浸头→网格、分类/查看全部同构、Mine 大面板层级清晰，对标 BunPod |
| 组件语义 | 2 | MotionPressable / ExpressiveChip / SliverAppBar / Hero 语义正确，无 Material 默认替代 |
| 状态与反馈 | 2 | 收缩/固定/恢复、加载/空/错误态、选中边框+勾、徽章外侧不裁切 |
| 动效 | 2 | 收缩顶栏 Tween、Hero 共享、玻璃档位切换 AnimatedContainer、循环动效；reduceMotion/TickerMode 暂停 |
| 无障碍 | 2 | ≥48 命中区、Semantics 标签（切换点播源 / 查看全部 / 返回 / 分类 / 结果数）、textScaler 折行、对比度 |
| 自适应 | 2 | 390/800/1200dp 与真机内/外/横屏列数不同、网格 maxExtent 148 |
| 一致性 | 2 | 统一 token / 圆角 / 时长 / 曲线；偏离已登记 D-12…D-16 |
| 可验证性 | 2 | 10 条新增 widget 测试 + 全量 2658 过 + 真机 38 份证据 + 录屏 |
| 合计 | **16/16** | |

## M. P9 复核与推送记录

- 提交前 `verify_p9.ps1`：files=27 same=24 diff=3（3 个 DIFF 为基线已有 P9 WIP），worktreeStatusLines=41（= 23 基线 P9 WIP + 18 R4.3 文件），aheadBehind=0 0。
- 所有提交均逐文件 `git add --` 且不含 P9 文件；`surface_strings.dart` 等 10 个 M 与 13 个 ?? 仍为原样未暂存。
- 推送后复核见文末「推送回填」（或 `git log --oneline -3`）。
