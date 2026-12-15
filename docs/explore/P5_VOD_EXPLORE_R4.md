# MAZHA-P5-VOD-EXPLORE-R4 — BunPod Explore 首页构图还原与沉浸式改造

- 日期：2026-12-16
- 基线 HEAD：`8359af81b09e57ee086f6383d4acf0cfd7de12e7`（R3 文档提交），origin/main：`9b849eefdaeee12473b0780f89dcfe3e6665b63c`（本地 ahead 4，待网络恢复推送）
- 代码提交：`c1fe0b7ce80ce1940372df9930eff0aedaf183ed`（feat(vod): rebuild Explore home composition (BunPod R4)，10 files，+1276/−338）
- 文档提交：本报告 + `docs/evidence/p5_vod_explore_r4/`（13 张真机截图 + device_acceptance.txt）+ `docs/design-system/MAZHA_M3_ADAPTATION.md`（D-8 更新 / D-10 新增）
- 设备：Samsung Galaxy Z Fold6（SM-W9025），Android 15 / API 35，构建 `app-release.apk` versionCode 2482
- 结论：**PASS**（核心构图 / 状态栏沉浸 / 真实数据 / 深浅色 / 转动屏）；按压动效逐帧 = **UI_ONLY**；真实外屏 = **PARTIAL**（视口模拟替代）；推送 = **PASS**（三方 SHA 一致，见 H）

## A. 基线与 P9 保护

- 开工复核：`git rev-parse HEAD` = `8359af8…`；`git rev-parse origin/main` = `9b849ee…`；`git rev-list --left-right --count HEAD...origin/main` = `4 0`；`git status --short` 仅 P9 WIP（10 个 M + 13 个 ??）。
- P9 清单：`C:\pt\p4\p9_manifest_before.txt`（27 条 SHA-256），校验脚本 `C:\pt\p4_3\verify_p9.ps1`。
  - 改码后 / 提交前：files=27 same=24 diff=3（DIFF：`MainActivity.kt`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`，均为原样 P9 WIP）；worktreeStatusLines=33。
  - 本阶段从未暂存、修改、还原或提交任何 P9 文件；未改 `lib/ui/player/**`、`lib/theme/**`、`pubspec.yaml`、`android/catvod`、`spider`。
- R3 两个提交（`58fa097`、`8359af8`）原样保留；更早的 `dca45eb`、`a16289b` 也未丢失。

## B. BunPod 真实组件对标

对标源码：本地克隆 `C:\pt\bunpod\repo\lib\features\explore\widgets\`（逐文件读完，不依赖旧概括）。

| BunPod 组件 | 源码事实 | MAZHA 对应 |
|---|---|---|
| `ExploreInk` | `Stack(clip none)` + 向上 `Positioned(top: -screenHeight, height: screenHeight+1)` 同色铺底 + `Container`（`primaryContainer`，底圆角 52，padding 由调用方给） | `VodExploreHero` 的容器：`primaryContainer`、底圆角 52、上方同色过冲垫层；间距/字号改用 MAZHA token（偏离 D-8） |
| `ExploreHeader` | `padding: fromLTRB(24, paddingOf(context).top + 8, 24, 24)`；`Column(stretch)`：标题区 → 20 → `SizedBox(height:128, ExploreCoverFan)` → 24 → `ExploreSeeAllButton` | 同构：`padding fromLTRB(24, paddingOf(context).top + 10, 24, 24)`；fan 区 150 高（2.625x 等效 96dp 的 1.5 倍展示空间，FittedBox 保证不溢出） |
| `ExploreRegionTitle` | `Semantics(button)`；标签 `titleMedium` + 4 gap + `FittedBox(scaleDown)` 内 `headlineMedium w700 ls -1` 站名 + `expand_more_rounded` 32 | `_VodSourceTitle`：`'当前点播源'` subheadline emphasized + `largeTitle` 站名（ls -1）+ `chevronDown` 30；点按 → `showSourceSheet(context)`；语义 `切换点播源：<name>` |
| `ExploreSeeAllButton` | `ExploreMorphCard(color: onPrimaryContainer@0.12, radius 28→16)` + 56 高 + `'See all'` + `arrow_forward_rounded` 20 | `VodExploreSeeAllButton`：`MotionPressable(28→16)` + 56 高 + 文字「查看全部」+ `chevronForward` 20；onTap → `VodAllView` |
| `ExploreCoverStack` / slots | 96 高、宽 252（>3 张）/172；槽位 `(92,(0,0),0)`、`(72,(-46,2),-0.16)`、`(72,(46,2),+0.16)`、`(58,(-88,6),-0.26)`、`(58,(88,6),+0.26)`；`Stack` 从后往前画 | `VodPosterFan` 同思路重写为海报扇组：槽位 112×158（中央）/ 84×118（±78,10）/ 64×90（±134,18），角度 ±0.14 / ±0.24；从后往前画，中央在最上 |
| `ExploreStackCover` | front 用 `cover`（clover）形状 + surface 描边；非 front 用圆角 20；`FittedBox` 保证比例 | `_FanPoster`：front 用 `ExpressiveShapes.cover` 外边 + 同形内裁切；非 front 圆角 `cornerLg(20)`；描边 3 / 2.25；`VodImage` 保持 2:3 比例的 `BoxFit.cover`，不拉伸 |
| `ExploreCategoryTile` | `ExploreMorphCard(radius 28→48, 分类色 primaryContainer)` + padding 16 + 标题在上 + 12 + `Expanded(ExploreCoverFan)` | `VodExploreCategoryTile`：FNV-1a 派生分类色（D-9）、`MotionPressable(28→48)`、标题在上（`title3 emphasized`、FittedBox scaleDown）、下方 `Expanded(FittedBox(VodPosterFan))` |
| `ExploreBrowse` | `CustomScrollView`：Header sliver + `SliverGrid`（`maxCrossAxisExtent 240, mainAxisExtent 160`） | `_HomeBody`：`CustomScrollView`：Hero sliver + `SliverLayoutBuilder` 分类网格（宽度 ≥1000dp 3 列，否则 2 列；`mainAxisExtent = clamp(cellWidth*0.66, 150, 224)`） |
| `ExploreCoverFanLoader` | `Future.delayed(kThemeAnimationDuration)` 后把 `open` 置 true，弹簧展开 | `VodPosterFan`：`addPostFrameCallback` 后置 `_open=true`，`ExpressiveSpringValue(tier: emphasis)` 驱动位移/旋转/缩放（未用 Timer，减少动效由 profile 处理） |

未照搬项（有意）：BunPod 首页顶栏的搜索框（R4 明确禁止在点播源主页出现搜索栏/返回键）；跨页 Hero 飞行封面（MAZHA 的详情页弹层流程不同，未引入）；BunPod 的 Bloc/Region cubit（MAZHA 用 Riverpod 既有 provider）。

## C. MAZHA 原实现偏差分析（R3 结束时的状态）

1. **统计式头部**：`VodExploreHeader` 展示「点播源」小标 + 站名 + 「换源」按钮 + 「N 个站源 / N 个分类」pill —— 与 BunPod「label + 大号名 + 下拉箭头」结构不同，信息噪音大，且用户明确要求不再使用。
2. **没有顶部海报组合**：R3 主页只有「分类」网格与「推荐」横条（`VodPosterCard` 横滑），没有 `ExploreCoverFan` 式的叠压主视觉。
3. **分类卡片无真实内容**：R3 的 `VodExploreCategoryTile` 只放分类名 + 一个右上角的异形色块（`ExpressiveShapes.of(seed)`）——纯装饰、非真实海报；`categoryProvider` 从未被使用。
4. **没有「查看全部」**：全仓检索无「查看全部影视列表」页面/入口（只有详情页「查看全部集数」等无关文案）。
5. **状态栏断层（「黑边」）**：`app_shell.dart` 首页分支仍包 `SafeArea(bottom:false)`，HomeView 从状态栏下方才开始画；状态栏区域露出 `SurfaceLevel.page` 页面底色，而 R3 头部是 `surfaceContainerHigh`，顶部出现一条色带。系统侧（edge-to-edge / 透明栏）配置本身正常（见 E）。
6. **首页状态结构耦合**：R3 的 `Column[VodExploreHeader, Expanded(config.when(...))]` 让头部常驻、body 切换；R4 需要让 Hero 成为滚动内容的一部分并在加载/错误/空态也保持沉浸式背景，因此需要重构页面状态树。

## D. 首页新构图与组件映射

最终结构（自上而下）：

1. **顶部沉浸大圆角容器（`VodExploreHero`）**：`primaryContainer`，底部圆角 52；从屏幕 y=0 画到内容下方，状态栏内部图标直接叠在其上；内部 padding `fromLTRB(24, MediaQuery.paddingOf(context).top + 10, 24, 24)` —— 安全区只让位内容，不裁背景。
2. **当前站源切换区（`_VodSourceTitle`）**：`当前点播源` 小标 + 站名大标题 + `chevronDown`；整块点按打开既有 `showSourceSheet(context)`（原「切换播放源」sheet，51 个真实站点）；不显示国家名，不新增国家选择器。
3. **顶部海报组合（`VodPosterFan`）**：`home.list` 经 `fanVodPosters()` 过滤掉无 `vodPic` 的项、按 `vodId`/图片地址去重、最多取 5 张；不足 5 张就少画，不重复凑数；**空** → 112×158 的统一 Expressive clover 占位（不伪造海报）；每张（包括后层）都可点，点击 → `openVodDetail`（既有详情流程）。中央主海报最大、clover 异形，两侧依次缩小、倾斜、后置。
4. **「查看全部」Morph 胶囊按钮（`VodExploreSeeAllButton`）**：56 高、`onPrimaryContainer@0.12` 底色、`MotionPressable(28→16)`、文字「查看全部」+ 箭头；点按进入 `VodAllView`（当前站源完整内容列表，见下）。
5. **分类双列网格（`VodExploreCategoryTile`）**：`home.categories` 全部（R3 的 `take(12)` 已移除）；标题在卡片上方（`title3 emphasized` + FittedBox scaleDown），卡内 `Extracted`/`VodPosterFan` 展示该分类真实第一页海报 —— `categoryProvider((siteKey, tid: category.typeId, page: 1))` 的 `CategoryContent.list` 同样经过 `fanVodPosters()`；加载中/失败/空 → 统一占位（不借图、不造假）。点按 → 既有 `CategoryListView(siteKey, typeId, title, filters)`。
6. 去掉 R3 的「推荐」横条（其数据源 `home.list` 已升级为 Hero 海报组）；无分类且无内容时保留原文案；尾部 `shellTailGap(context, contentGap: 24)`。

新增 / 修改文件：

| 文件 | 作用 |
|---|---|
| `lib/ui/explore/vod_poster_fan.dart`（新，295 行） | `fanVodPosters()` 纯函数（过滤空 `vodPic`、去重、max=5）；`VodPosterPlaceholder`（clover + photos 图标）；`VodPosterFan`（真实海报叠压：位移/旋转展开用 `ExpressiveSpringValue(tier: emphasis)`，按压 `ExpressiveSpringValue(tier: light)` 缩放 0.94，`ExpressiveHaptics.press()`，语义标签为 `vod.vodName`）；`_FanPoster`（前层 clover 描边 / 后层圆角 20） |
| `lib/ui/explore/vod_explore.dart`（改，483→约 450 行） | 删除 R3 `VodExploreHeader` / `_VodExploreStat`；新增 `VodExploreHero`、`_VodSourceTitle`、`VodExploreSeeAllButton`；`VodExploreCategoryTile` 改为 `ConsumerWidget`（参数 `siteKey`、`category`、`onTap` 可选），watch `categoryProvider` 取真实分类海报；保留 R3 `VodExplorePalette`、`vodExplorePaletteOf`、`VodLinkCard`、`VodPosterWallCard` |
| `lib/ui/explore/vod_open.dart`（新，43 行） | `openVodDetail(BuildContext, {siteKey, vodId, vodName})`：抓 `appShellBackdropKey` 的 `RenderRepaintBoundary` 帧（`pixelRatio: 0.7`，`debugNeedsPaint` 时跳过）写入 `backdropProvider`，随后 `openUnifiedDetail(...)`；从 home_view 抽出，供首页扇组、分类海报墙、全部内容页共用 |
| `lib/ui/explore/vod_all_view.dart`（新，173 行） | `VodAllView(siteKey, siteName)`：`ConsumerWidget`，watch `homeContentProvider(siteKey)`；`SliverAppBar(floating, transparent, scrolledUnderElevation 0)` 标题「全部内容」；`'$siteName · 共 ${list.length} 部'`；真实分类 `ExpressiveChip` 横条（点按 → 既有 `CategoryListView`）；5 列 `VodPosterWallCard` 海报墙（点按 → `openVodDetail`）；loading/error/empty 用既有 Expressive 状态组件 |
| `lib/ui/home/home_view.dart`（改） | `HomeView.build` 改为 `config.when(...)` 分发：loading/error/siteKey==null → `_HomeStatePage`（`CustomScrollView`：`VodExploreHero(siteName, posters: const [])` + `SliverFillRemaining(Center(child))`）；无订阅 → `SafeArea(bottom:false, child: _NoSubscription(...))`；data → `_HomeBody(siteKey, siteName, home)`。`_HomeBody` 重写为 Hero + `SliverLayoutBuilder` 分类网格 + 空态文案 + tail；`VodPosterCard`、`CategoryListView` 的点击改调 `openVodDetail`，删除私有 `_openDetail`；`_siteName()` 无匹配时返回空串。保留 `CategoryStrip`（首页不再渲染）、`SectionHeader`、`_FilterBar`、`CategoryCard`、`VodPosterCard`、`CategoryListView`、`CategoryHomeView`、`_NoSubscription`、`_remarkLabel`、`_plainName` |
| `lib/ui/shell/app_shell.dart`（改，9 行） | `_LazyTab` 的 child：`i == 0 ? _pages[i] : i == 1 ? MediaQuery.removePadding(removeTop: true, …) : SafeArea(bottom: false, …)`；仅首页不再被 `SafeArea` 下推 |
| `test/p5_vod_explore_r3_test.dart`（改） | 更新到 R4 组件/文案（`VodExploreHero`、传 `siteKey` 的分类卡测试），新增「查看全部：进入当前站源完整内容列表」；共 12 条 |
| `test/p5_vod_explore_r4_test.dart`（新，265 行） | 7 条：`fanVodPosters` 过滤/去重、max/不凑数；无图只显示占位且无 `VodImage`；真实海报数量与点击回调；Hero 从 y=0 起画且安全区只让位内容；无海报不伪造且空 onSeeAll 按钮仍可读；窄视口（368.8×905.1）与宽矮横屏（822.9×707.0）下首页不溢出 |
| `test/app_smoke_test.dart`、`test/p3_shell_keepalive_test.dart`（改） | 适配 R4 首页（旧断言「测试影片」→「查看全部」；`categoryProvider` 空结果 override，避免 20s 超时定时器悬挂） |

调用链：

- 首页：`HomeView` → `subscriptionProvider`（站点表）→ `selectedSiteProvider` → `homeContentProvider(siteKey)` → `home()`（JSSite `_homeWithJsSite` / MacCMS / kernel HOME）→ `HomeContent{categories,list,filters}`
- Hero 海报：`home.list` → `fanVodPosters` → `VodPosterFan` → `VodImage(vod.vodPic)`；点击 → `openVodDetail` → `openUnifiedDetail`（既有详情页）
- 分类卡：`home.categories` → `VodExploreCategoryTile` → `categoryProvider({siteKey, tid, page:1})` → `CatVodRepository.category(...)` → `fanVodPosters(content.list)`；点击 → `CategoryListView`（既有分页/筛选）
- 查看全部：`VodAllView` → `homeContentProvider(siteKey).list` → `VodPosterWallCard`；分类 chip → `CategoryListView`
- 站源切换：Hero 标题 tap → `showSourceSheet(context)`（既有 sheet，不改逻辑）→ 选择后 `selectedSiteProvider` 改变 → `homeContentProvider(newKey)` 重新拉取 → Hero 海报 / 分类网格自动更新

## E. 状态栏黑边根因及修复

**审计范围与事实**

- `lib/main.dart:46-54`：`SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)` + `setSystemUIOverlayStyle(statusBarColor 0x00000000, systemNavigationBarColor 0x00000000, systemNavigationBarDividerColor 0x00000000, systemNavigationBarContrastEnforced: false)` —— Flutter 已请求边到边 + 透明栏。
- `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt:113-115`（P9 WIP，未触碰）：`WindowCompat.setDecorFitsSystemWindows(window, false)`；`window.statusBarColor = Color.TRANSPARENT`；`window.navigationBarColor = Color.TRANSPARENT`。Android 15 / targetSdk 37 下 edge-to-edge 行为已满足。
- `lib/ui/system_overlay.dart` + `lib/app_frame.dart:50-55`：`MazhaSystemOverlayRegion`（`AnnotatedRegion<SystemUiOverlayStyle>`）按主题亮度设置 `statusBarIconBrightness` / `systemNavigationBarIconBrightness`，两条系统栏颜色透明、`systemNavigationBarContrastEnforced: false`；`AppFrame` 只修正极端 `padding.top`（> 屏高 30% → 20）。
- `android/app/src/main/res/values/styles.xml` / `values-night`：仅 `windowBackground`，无独立不透明色带。
- `lib/ui/shell/app_shell.dart:187-203`：`pageBody` 在 `IndexedStack` 里，`i == 1`（发现页）用 `MediaQuery.removePadding(removeTop: true)`，其余（含 i==0 首页）用 `SafeArea(bottom: false)`。**首页因此被整体推到状态栏下方；状态栏区域露出外层 `SurfaceLevel.page` 底色，而 R3 头部用 `surfaceContainerHigh`（R4 为 `primaryContainer`），形成顶部断层色带。**这是根因，不是 Android Window / `statusBarColor` 未透明的问题。

**修复（只改一处分支）**

- `app_shell.dart`：`i == 0 ? _pages[i] : …` —— 首页不再包 `SafeArea`，HomeView 自己从 y=0 绘制；`MediaQuery.paddingOf(context).top` 仍被保留，`VodExploreHero` 用它在内容上方加 innser padding（`topInset + 10`），`VodExploreHero` 的 `Stack(clipBehavior: Clip.none)` + 向上 `Positioned(top: -screenHeight, height: screenHeight + 1)` 同色垫层保证下拉过冲时背景不露底。
- 其余 tab（发现已 removePadding、历史/搜索/我的）保持原样，不改全局 Window 配置、不隐藏状态栏、不动 MainActivity / system_overlay。
- 导航栏/手势区：底部安全区仍由 `BottomInsetScope` / `shellBottomInset` 统一处理，Dock 与内容尾部间距沿用 `shellTailGap`，未引入新的黑边。
- 真机证据：r4_01 / r4_09（深色）、r4_07（浅色）、r4_10（横屏）中，顶部容器颜色从像素 y=0 开始连续（状态栏图标直接叠加），无黑带或色差；内容起点 y=111px = 顶部安全区 + 10dp padding（UI dump 实测），说明安全区只影响内容布局。

## F. 真实站源 / 海报 / 分类数据验证

**数据流（无假数据）**

- 站名：`subscriptionProvider` 当前 `siteKey` 对应 `TvBoxSite.name`（经 `_plainName` 去除 HTML 标签与多余空白）——不硬编码、不显示国家名。
- Hero 海报：`homeContentProvider(siteKey).list` 的真实 `Vod`（含 `vodPic`）；`fanVodPosters` 丢弃空 `vodPic`、按 `vodId`/URL 去重、最多 5 张，不满不重复；全空则唯一 `VodPosterPlaceholder`。
- 分类：`homeContent.categories` 真实列表（不再 `take(12)`）；每张分类卡的海报来自 `categoryProvider((siteKey, tid: category.typeId, page: 1))` 的真实 `CategoryContent.list`（同一过滤/去重逻辑）；加载/异常/空显示占位。
- 查看全部：`homeContentProvider(siteKey).list`（当前站源首页完整列表，设备实测 255 部）+ 分类 chip → 既有 `CategoryListView`（沿用既有分页/筛选）。不新建数据层、不改解析器/播放器/数据库。

**真机实测（2482）**

| 项 | 片单源（默认） | 切换后：👽玩偶哥哥┃4K弹幕 |
|---|---|---|
| 站名语义节点 | `切换点播源：片单┃`（bounds [63,111][409,282]） | `切换点播源：👽玩偶哥哥┃4K弹幕` |
| Hero 5 张真实海报 | 后会友期 / 云初令 / 第二个信号 / 复仇者联盟5 / 天赋 | 妈祖在人间 / 纸老虎 / 叫我冠军队 / 雷吉·丁金斯的兴衰 第二季 / 生不如死2 |
| 分类（网格） | 热门电影 / 热播剧集 / 热播综艺 / 电影筛选 … | 玩偶电影 / 玩偶剧集 / 臻彩视界 / 短漫剧 … |
| 分类卡内海报 | 4 张可见卡各自真实海报扇组（如热门电影：泥面人 / HEMOTH 等） | 玩偶电影：just illusion 等 5 张真实；玩偶剧集 / 臻彩视界有部分统一占位（该源 vodPic 缺失或加载失败，未伪造、未借图）；短漫剧 5 张真实 |
| 层级交互 | 点站名 → 「切换播放源」sheet（共 51 个站点 · 仅当前订阅源） | sheet 中该项标「当前」；可切回片单 |

- 点 Hero 中央主海报 → 详情页：标题「妈祖在人间」、`立即播放`、`换源（1）`、`追剧`、`收藏`、`播出日历`、`选集`、来源「👽玩偶哥哥┃4K弹幕」、多个播放线路（夸父原/夸父智/嘟嘟无限）——真实详情数据。
- 查看全部 → VodAllView：「全部内容」、`👽玩偶哥哥┃4K弹幕 · 共 255 部`、8 个分类 chip（玩偶电影/玩偶剧集/臻彩视界/短漫剧/动漫/综艺/纪录片/音乐）、5 列海报墙（真实海报 + 备注 + 源名）。
- 分类卡 → CategoryListView：标题「玩偶电影」、源信息行 `👽玩偶哥哥┃4K弹幕 · 已加载 70 部`、5 列海报墙（该分类此源未提供 filters，故无筛选条——既有条件渲染逻辑不变）。

## G. 真机截图与交互证据

证据目录：`docs/evidence/p5_vod_explore_r4/`（另含 `device_acceptance.txt` 完整记录）。

| 文件 | 内容 |
|---|---|
| `r4_01_home_dark.png` | 深色首页：橙色 immersive hero（状态栏连续）、当前站源名 + 下拉、真实 5 张海报扇组、查看全部、双列真实海报分类卡 |
| `r4_02_source_sheet.png` | 点站源名 → 既有「切换播放源」sheet（51 站点） |
| `r4_03_home_switched.png` | 切换到「👽玩偶哥哥┃4K弹幕」后的首页：海报组与分类网格全部同步更新 |
| `r4_04_poster_detail.png` | 点中央主海报「妈祖在人间」→ 既有详情页 |
| `r4_05_all_view.png` | 「查看全部」→ VodAllView：全部内容、共 255 部、分类 chip、5 列海报墙 |
| `r4_06_category_list.png` | 点分类卡「玩偶电影」→ 既有 CategoryListView（已加载 70 部） |
| `r4_07_home_light.png` | 浅色首页（app 内「我的 → 外观 → 浅色」）：无背景断层，pastel 分类卡 |
| `r4_08_category_light.png` | 浅色分类海报墙 |
| `r4_09_home_dark_restored.png` | 恢复深色 + 恢复片单源后的首页 |
| `r4_10_home_landscape.png` | 内屏横屏（user_rotation=1，2160×1856）：hero、双列卡、竖排 dock 正常 |
| `r4_11_narrow_viewport.png` | `wm size 968x2376` 窄视口模拟（**非真实外屏**）：双列分类卡、底部横排 dock、无溢出 |
| `r4_12_search_idle.png` | R3 回归：搜索空态 |
| `r4_13_search_link_regression.png` | R3 回归：输入链接 → 「可添加点播源」VodLinkCard |

真机验收 A–L 结论（详见 device_acceptance.txt）：A 状态栏沉浸 PASS；B 站源名正确并可切换 PASS；C 切换后海报组合更新 PASS；D 切换后分类网格更新 PASS；E 顶部海报来自真实 VOD PASS；F 分类卡内真实海报 PASS（无图槽位占位）；G 海报卡点击进详情 PASS（本轮未在详情页点「立即播放」）；H 查看全部进列表 PASS；I 异形/Morph 按压动效 **UI_ONLY**（异形可见；按压动效为瞬态未录屏/逐帧）；J 深浅色无断层 PASS；K 内外屏/横竖屏 **PARTIAL**（内屏横屏 PASS；外屏未物理合盖，仅视口模拟）；L R3 回归 PASS。

八维自评（`MAZHA_UI_REVIEW_CHECKLIST`）：任务清晰 2/2、信息层级 2/2、组件语义 2/2、Token 纪律 2/2、自适应 1.5/2、状态与反馈 1.5/2、无障碍 1.5/2、Expressive 克制 1.5/2 = **14/16**（自评；无 0 分项）。

## H. 测试 / 构建 / Git 提交

**测试**
- `flutter test test/p5_vod_explore_r4_test.dart --no-pub` → **7 passed**（fan 去重/过滤/max、占位、真实海报点击、hero y=0 沉浸、无海报不伪造、窄视口/横屏不溢出）。
- `flutter test test/p5_vod_explore_r3_test.dart --no-pub` → **12 passed**（链接匹配四态、Explore 组件、首页→分类→海报墙、查看全部、搜索、添加源预填/清空）。
- 相关与守卫 14 个文件（p3_2_spring_usage_guard、p3_5_guard_self_test、p3_shell_keepalive、p4_category_filters/pagination/strip_more、p4_5_empty_error、p9_1_badge_and_immersion、p9_page_migration、p11_section_header_gutter、app_smoke、p2e_expressive、p5_vod_explore_r3/r4 等）→ **176 passed**。
- 全量 `flutter test --no-pub` → `+2639 ~9 -29: Some tests failed`（日志 `C:\pt\p5_vod_r4\full_test.log`）：29 条失败**全部**为既有 `quickjs_c_bridge.dll` 缺失（`p4_host_dsl_test` 10、`p4_js_category_filters_test` 2、`p4_js_http_replay_test` 9、`p4_js_site_client_test` 8）。R3 基线 `+2631 ~9 -29`，本轮 +8 = R4 新增 7 + 查看全部 1，无新增失败。
- `flutter analyze --no-pub lib` → **414 issues / 0 error / 104 warning / 310 info**（日志 `C:\pt\p5_vod_r4\analyze_lib_final.log`）。R3 基线 416（0/106/310），减少 2 个 warning（home_view 移除未用 import）。
- `flutter analyze --no-pub test/p5_vod_explore_r4_test.dart test/p5_vod_explore_r3_test.dart` → No issues found。

**构建与安装**
- `flutter build apk --release --build-number 2482 --dart-define=MAZHA_HLS_PROBE=true --no-pub` → exit 0，Gradle 486.7s，APK 38.8MB。
- `build/app/outputs/flutter-apk/app-release.apk`：40,678,120 B，2026-12-16 02:00:28，SHA-256 `3454A67294E3F82508606B439B467C1C71C557DB182CC42E7AD7E9FBD0FBC7B4`；`adb install -r` Success；`versionCode=2482`，`minSdk=24`，`targetSdk=37`。
- 日志目录：`C:\pt\p5_vod_r4\`（build2482.txt、full_test.log、analyze_lib_final.log、analyze_r4test2.log、r4_test_viewport2.log、ui_*.xml 等）。

**Git**
- 代码提交：`c1fe0b7ce80ce1940372df9930eff0aedaf183ed`（`feat(vod): rebuild Explore home composition (BunPod R4)`，10 个文件：lib/ui/explore/vod_explore.dart、vod_poster_fan.dart、vod_all_view.dart、vod_open.dart；lib/ui/home/home_view.dart、lib/ui/shell/app_shell.dart；test/p5_vod_explore_r3_test.dart、p5_vod_explore_r4_test.dart、app_smoke_test.dart、p3_shell_keepalive_test.dart）。
- 文档提交：本报告 + `docs/evidence/p5_vod_explore_r4/`（14 文件）+ `docs/design-system/MAZHA_M3_ADAPTATION.md`（D-8 更新、D-10 新增）。
- 暂存前逐文件列出路径，未用 `git add -A` / `git add .`；未 `--force`、未 reset/clean/rebase。提交后 `git status` 只剩 P9 WIP（10 M + 13 ??）。
- 推送：2026-12-16 `git push origin main` 成功（`9b849ee..2ba87c8  main -> main`，此前的 `dca45eb`、`a16289b`、`58fa097`、`8359af8` 与 R4 的 `c1fe0b7`、`2ba87c8` 共 6 个提交一并推送）。推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `2ba87c88b91c6f647b04b9d12de1d9776de63003`。P9 复核 files=27 same=24 diff=3，工作区仅剩 P9 WIP（23 行）。

## I. 遗留问题

1. **真实外屏验收**：Fold6 外屏（displayId 1，968×2376，顶部 cutout 88px）需要物理合盖操作，本轮用 `wm size 968x2376` 视口模拟（r4_11）与 widget 视口测试替代；真机外屏仍为 NOT TESTED / PARTIAL。
2. **按压 Morph 动效**：`MotionPressable(28→48/28→16)` 与 `ExpressiveSpringValue` 已实现并有 widget 测试，但真机上为瞬态，未录屏/逐帧取证 → UI_ONLY。
3. **详情页「立即播放」**：本轮只验证 Hero 海报 → 详情页，未在 2482 上点播放（既有播放链未改）。
4. **既有悬浮 Dock 与内容重叠**：AppShell 的浮动 Dock 叠在内容之上，右侧分类卡局部被 Dock 遮住（R3 已存在，本轮未改 Dock 布局）；若后续要求首页给 Dock 让位，可加 `DockGutterScope.of(context)`（注意会破坏双列对称，需设计评审）。
5. **站名显示**：真实站名含 HTML 标签时 `_plainName` 会移除标签留下尾部分隔符（如「片单┃」），属数据命名/显示层既有行为，本轮未改。
6. **分类卡海报加载**：部分源分类页 `vodPic` 缺失或加载失败时显示统一占位；可后续用分类详情页缓存/预热减少占位时间。
7. **查看全部范围**：当前「查看全部」展示的是 `homeContentProvider(siteKey).list`（当前站源首页完整列表，实测 255 部）并提供分类 chip 进入既有分类列表；不是跨全部 app 分类的分页聚合列表（沿用既有数据能力，不新建数据层）。
8. **此前遗留未动**：P5-3-4 系列、P5-6 锁定态真机、P5-3-2 TalkBack、真机切集失败路径、长集数截断、字体放大、P5-2 动画逐帧与触觉矩阵、P8.1 资源释放、R1 遗留。
