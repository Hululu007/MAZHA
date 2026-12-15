# MAZHA-P5-VOD-EXPLORE-R3 点播源体系 BunPod Explore 设计语言移植

> 阶段：MAZHA-P5-VOD-EXPLORE-R3（独立阶段，不进入 β）
> 基线：`a16289b`（P5-4-R7 文档提交）；代码提交：`58fa0976eab01ca10cd25cdab369443a85e7d74b`；文档提交：见 `git log`（本文件所在提交）
> 设备：Galaxy Z Fold6（SM-W9025），Android 15 / SDK 35，内屏 1856×2160 px @ 420dpi ≈ 707.0×822.9 dp
> 结论词：PASS / PARTIAL / BLOCKED / NOT TESTED / UI_ONLY / CORE_ONLY

## 0. 结论速览

| 项 | 状态 | 说明 |
|---|---|---|
| A 点播源主页（BunPod Explore 风格） | PASS | 无返回、无搜索栏、无国家切换；沉浸头部展示真实站源数据（站名 / 站源数 / 分类数 / 换源）；Expressive 分类卡片网格（独立配色、异形装饰、按压形变）；真实 home.categories，点击进既有 CategoryListView |
| B 分类点播源列表（海报墙） | PASS | 真实 `Vod.vodPic` 海报 + 无图占位（ExpressiveShapes.cover 边界 + photos 图标，不虚构图片）；5 列密度；备注徽标 + 片名 + 源名；筛选条 / 自动补页 / 详情入口全部保留 |
| C 现有搜索页改造 | PASS | 同一 `SearchView`；沉浸圆角头部 + 56 高胶囊输入框 + 清除按钮旋转/缩放/淡入动画 + AnimatedSwitcher 状态切换；链接输入走真实地址匹配；聚合搜索数据流完全保留 |
| D 现有添加点播源页改造 | PASS | 同一 `SubscriptionView`；圆角 28 面板、胶囊输入框、粘贴/清除、实时匹配提示、全宽「添加并解析」；原有 add → reloadCurrent → parsedConfigProvider → showSubscribeSuccessSheet → 回首页流程未改 |
| E 匹配点播源结果展示 | PASS | 新增纯函数 `matchVodLink` 四态（已有 / 可添加 / 无效 / 无法识别）与 `VodLinkCard`（LinkCard 风格）；只做 URL 精确匹配，无相似度猜测；无新页面 |
| 设计语言统一（M3 Expressive / Morph / 动效 / 深浅色） | PASS（动效为 UI_ONLY：仅 widget 测试与源码，未逐帧录屏） | 颜色/形状/字阶/间距/时长全部走登记 token；偏离 D-8/D-9 已登记；深浅主题真机截图取证 |
| 自动化 | PASS（全量有 29 条既有 JS 缺 DLL 失败，非本阶段） | R3 新测试 11 条全过；相关回归 11 文件 157 条全过；`flutter analyze lib` 0 error；全量 `+2631 ~9 -29` |
| Release 构建 + 真机 | PASS | APK 2481（40,662,352 B）构建 exit 0；SM-W9025 真机安装、主页/分类/搜索/添加源/链接四态/深浅主题截图验收 |
| 提交与推送 | 见 §H | 代码与文档分两次显式提交；`git push` 受本机代理阻断（与 P5-4-R7 相同），推送结果如实记录于 §H |

---

## A. 开工审计（11 项实测，均在改码前完成）

| # | 审计项 | 实测结论 |
|---|---|---|
| 1 | 分支 / HEAD / 工作区 / 远端 | 分支 `main`，HEAD `a16289b64b607ef3003101eb044c739a28c2cda7`，`origin/main` = `9b849eefdaeee12473b0780f89dcfe3e6665b63c`（P5-4-R7 两次本地提交未推送，代理阻断）；工作区含 P9 WIP（10 M + 17 ??）原样保留 |
| 2 | P9 保护范围 | 清单 `C:\pt\p4\p9_manifest_before.txt` 27 条；`verify_p9.ps1` 基线：`files=27 same=24 diff=3`（`MainActivity.kt`、`ref_player_stage.dart`、`player_stage.dart`，均为既有 P9 WIP）；P9 文件本轮零改动零暂存 |
| 3 | 现有点播源主页真实入口 | `lib/ui/shell/app_shell.dart`：`_Tab('点播源', …)` 对应 tab index 0 → 页面 `HomeView`；`_tabs` 5 项 = 点播源 / 发现 / 记录 / 搜索 / 我的；长按底部「点播源」触发 `showSourceSheet`（换源抽屉）；`ShellAppBar` 本身无返回键 |
| 4 | 原国家切换入口实际代码与业务职责 | **全仓不存在「国家 / 地区 ↔ 点播源」切换入口或映射**。`grep` 仅命中 TMDB 地区（`appearanceProvider.region`、`provider_detail_view.dart`、`discover_view.dart`、`unified_detail_view.dart` 国家显示）与 CatVod 分类筛选 `FilterGroup(key:'area', name:'地区')`（`home_view.dart` 内筛选条）。因此没有任何可删除/可改写的国家切换代码，也不存在"原入口承担筛选/切换以外职责"的情况；主页头部改为展示当前站源真实数据（见 §D-A），不下沉任何伪造映射 |
| 5 | 国家 / 地区与站源对应数据关系 | 无此映射数据；`HomeContent.filters` 的「地区」是站源自身分类筛选（如 全部/华语/欧美/韩国/日本），属于 `CategoryListView` 的既有筛选参数，不是国家切换 |
| 6 | 分类数据与分类详情调用链 | `homeContentProvider(siteKey)` → `CatVodRepository.home(siteKey)` → `HomeContent{categories, list, filters}`（`VodCategory{typeId, typeName}`、`FilterGroup/FilterValue`）；点击分类 → `CategoryListView(siteKey, typeId, title, filters: home.filters[typeId])` → `catVodRepositoryProvider.category(siteKey, tid, page, filters)` → `CategoryContent{page, pageCount, list}`；`mergePageUnique` 去重；`_fillViewportIfNeeded` 填满视口 |
| 7 | 海报数据来源与现有图片资源 | `Vod.vodPic`（真实源返回 URL）/`Vod.vodRemarks`；`lib/ui/widgets/vod_image.dart` 的 `VodImage` 走 `CachedNetworkImage`（占位渐变骨架、失败回退 `_PosterPlaceholder` photos 图标）；无 `vodPic` 时显示占位，R3 海报墙卡片使用独立 `_VodPosterPlaceholder`（ExpressiveShapes.cover 边界的 `shape` + photos 图标），不虚构任何 URL |
| 8 | 现有搜索页面 / 入口 / 导航 | `SearchView`（tab index 3）：`_controller` 输入 400ms 防抖 → `searchSessionProvider(keyword)`（聚合多源）→ `groupAggregateHits` → `_HitPoster` 网格；`searchIntentProvider` 处理外部意图（清空/填词/搜索）；空关键词 `_HotWords`（历史 `search_history` 最多 12 条 + `homeContentProvider` 真实片名热词）；`_openUnified` → `UnifiedDetailView`；`ExpressiveCountBadge` 多源计数 |
| 9 | 现有添加点播源页面 | `SubscriptionView`（`openSubscriptionPage(context)` push 现有页）：`_submit = subscriptionListProvider.notifier.add(input) → activeSourceProvider.notifier.reloadCurrent() → parsedConfigProvider.future → showSubscribeSuccessSheet(...) → confirmed 后 shellProvider.select(0) + maybePop`；已有源列表 `_SubscriptionTile`（当前使用徽标 / 健康态 / 编辑改绑 / 删除）、`_SingleFileImportDialog` 单文件站源导入 |
| 10 | 现有匹配结果生成与展示逻辑 | 原先**不存在**任何"匹配点播源结果"页面、状态或文案。R3 新增纯函数 `matchVodLink(raw, existingUrls:)`（`lib/ui/explore/vod_link_match.dart`），`existingUrls` 来自真实数据 `subscriptionListProvider.urls` + `singleFileSourcesProvider` 各项 `url`；只做精确相等比对，不做 URL 字符串相似度；四态见 §D-E |
| 11 | BunPod 对应组件 / 动画 / 依赖 | 参考源码 `C:\pt\bunpod\repo\lib\features\explore\`（ExplorePage / ExploreBrowse / ExploreHeader / ExploreCategoryTile / ExploreMorphCard / ExploreSearchField / ExploreSearchView / ExploreSearchResults / ExploreLinkCard / ExploreRegionTitle 等）与 `...\add_link\`（AddLinkPage / AddLinkField / AddLinkButton / AddLinkError / AddLinkCubit）；动画 `MaterialSpringMotion.expressiveSpatialFast()` 的按压缩放语义；MAZHA 只借语义与视觉语言，复用自有 `MotionPressable` / `ExpressiveSpringProfile` / `ExpressiveShape` / `ExpressiveTokens`，未引入 BunPod 依赖、未移植播客 RSS 业务 |

约束遵循：未新增平行搜索业务、未建第二套添加源流程、未建独立匹配结果页、未改点播源数据库（订阅存储键与模型原样）、未动解析器与播放器（`lib/ui/player/**`、`pubspec.yaml` 零改动）、无假数据、无新建国家切换控件。

---

## B. 实际改动文件

### 代码（提交 1）
| 文件 | 变更 | 说明 |
|---|---|---|
| `lib/ui/explore/vod_link_match.dart` | 新增（148 行） | `VodLinkMatchKind{existing, addable, invalid, unrecognized}`、`VodLinkMatch`、`looksLikeVodLinkInput()`、`matchVodLink()`（JSON 配置 / http(s) URL / 非法 scheme / 缺前缀 / 非链接文本） |
| `lib/ui/explore/vod_explore.dart` | 新增（483 行） | `VodExplorePalette` + `vodExplorePaletteOf()`（FNV-1a 哈希 → HSL 亮暗配色）、`VodExploreHeader`、`_VodExploreStat`、`VodExploreCategoryTile`、`VodLinkCard`、`VodPosterWallCard`、`_VodPosterPlaceholder` |
| `lib/ui/home/home_view.dart` | +99 / −40 | `HomeView.build` 用 `VodExploreHeader` 替换 `ShellAppBar`（`siteCount = playableSites(config.value).length`、`categoryCount = homeAsync?.asData?.value.categories.length ?? 0`、`onChangeSource: () => showSourceSheet(context)`）；`_HomeBodyState` 重写为「分类 SectionHeader + 分类 SliverGrid（`VodExploreCategoryTile`）+ 推荐横向 strip」；`CategoryListView` 增源信息行 `'$siteName · 已加载 ${_items.length} 部'`、海报墙 `SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 140, mainAxisSpacing: 14, crossAxisSpacing: 12, childAspectRatio: 0.54)` → `VodPosterWallCard`；原 `CategoryStrip` / `CategoryCard` / `VodPosterCard` / `_FilterBar` 保留 |
| `lib/ui/search/search_view.dart` | +227 / −29 | 沉浸头部（`surfaceContainerHigh`，底部圆角 44）、`FocusNode _focus` 与 `_searching`、`_exitSearch()` / `_clearInput()` / `_bodyKey()`、链接分支返回 `_LinkResult`（`VodLinkCard`）、链接输入不写搜索历史、`AnimatedSwitcher` 切换 body、`_SearchInput` 改 56 高 pill + 清除按钮旋转/缩放/淡入动画；`ExpressiveIconButton`（`退出搜索` 48dp、`清空` 48dp）；聚合搜索数据流未改 |
| `lib/ui/subscription/subscription_view.dart` | +258 / −36 | `openSubscriptionPage(context, {String? initialInput})`；`SubscriptionView({this.initialInput})`；状态 `_focus`、输入 listener、`_pasteAndSubmit()`、`_clearInput()`；圆角 28 添加面板、56 高胶囊输入框、空→「粘贴」/非空→「清空输入」切换、实时 `_LinkMatchHint`、全宽「添加并解析」、消息行图标；`_submit` 原流程未改；`ExpressiveIconButton`（`清空输入` 48dp）；`ExpressiveSpringProfile.reduceMotionOf(context)` 驱动减少动效 |
| `test/p5_vod_explore_r3_test.dart` | 新增（347 行，11 条） | 见 §F |

### 文档与证据（提交 2）
| 文件 | 说明 |
|---|---|
| `docs/explore/P5_VOD_EXPLORE_R3.md` | 本报告（A–I） |
| `docs/evidence/p5_vod_explore_r3/device_acceptance.txt` | 真机验收文字记录（设备、APK 构建号、步骤、UI 语义文本、命中区、测试结果） |
| `docs/evidence/p5_vod_explore_r3/r3_01..13*.png` | 13 张 1856×2160 真机截图（清单与 SHA-256 见 device_acceptance.txt） |
| `docs/design-system/MAZHA_M3_ADAPTATION.md` | §3 偏离登记表新增 D-8、D-9 两行 |

未改动：`pubspec.yaml`、`lib/ui/player/**`、`lib/theme/**`、`android/**`、P9 相关全部文件。

---

## C. 调用链与数据流

```
【点播源主页 = 现有 HomeView（tab 0）】
subscriptionProvider (+ selectedSiteProvider)
  └─ homeContentProvider(siteKey) → CatVodRepository.home(siteKey) → HomeContent
       ├─ VodExploreHeader(siteName=_plainName(_siteName()), siteCount=playableSites(config).length,
       │                   categoryCount=home.categories.length, onChangeSource: showSourceSheet(context))
       │      └─ 换源 → showSourceSheet → activeSourceProvider.switchTo/select → parsedConfigProvider
       │              → subscriptionProvider → homeContentProvider 重取（原链路）
       ├─ 分类 SliverGrid(真实 home.categories) → VodExploreCategoryTile
       │      └─ onTap → Navigator.push(MaterialPageRoute) → CategoryListView(siteKey, typeId, title,
       │                 filters: home.filters[typeId] ?? const [])
       │             └─ CategoryListView → catVodRepositoryProvider.category(page, filters)
       │                    → mergePageUnique → SliverGrid → VodPosterWallCard(vod, siteName)
       │                           └─ onTap → _openDetail → openUnifiedDetail（原链路）
       └─ 推荐 strip → VodPosterCard(vod, siteKey) → _openDetail（原样）

【搜索页 = 现有 SearchView（tab 3）】
_SearchInput(56dp pill, FocusNode, TextEditingController)
  ├─ 输入 → _onInputChanged（clear → 空；否则 400ms 防抖 → _search，remember:false）
  ├─ _search(trimmed, {remember})：若 remember 且 !looksLikeVodLinkInput → _remember；setState _keyword
  ├─ _submit(keyword)：press 触觉 → 取消防抖 → 填 controller → _search(remember:true)
  └─ _buildBody：
       ├─ noSites → NullStatus（原）
       ├─ keyword 空 → _HotWords（原）
       ├─ looksLikeVodLinkInput(keyword) →
       │     existingUrls = subscriptionListProvider.urls + singleFileSourcesProvider[].url
       │     matchVodLink(keyword, existingUrls) → _LinkResult → VodLinkCard
       │       addable    → onAction: openSubscriptionPage(context, initialInput: keyword.trim())
       │       existing   → onAction: openSubscriptionPage(context)
       │       invalid / unrecognized → 无动作（仅文本说明）
       └─ 其他 → searchSessionProvider(keyword) 聚合搜索（原链路不动：
             ranked 源 chip / groupAggregateHits / _HitPoster / _SearchProgress /
             NullStatus(noResult) / _openUnified → UnifiedDetailView）

【添加源页 = 现有 SubscriptionView】
openSubscriptionPage(context, initialInput) → MaterialPageRoute(SubscriptionView(initialInput))
  initState：initialInput 非空写入 _controller + addListener(_onInputChanged)
  输入变化 → setState → 实时 matchVodLink(_controller.text, existingUrls: state.urls + singleFiles[].url)
           → _LinkMatchHint（标题 · 消息；invalid/unrecognized 用 error 色警号）
  空输入 → 「粘贴」按钮 → _pasteAndSubmit：Clipboard.getData(kTextPlain)
              空 → _message='剪贴板里没有文字，先把订阅地址复制一下'
              非空 → selection 触觉 → 写入 text → await _submit()
  非空输入 → 「清空输入」按钮 → _clearInput：press 触觉 → clear + _message=null
  主按钮「添加并解析」→ _submit()（原流程完整不变）：
      add(input) → activeSourceProvider.reloadCurrent() → parsedConfigProvider.future
        null → '没有解析到内容'
        成功 → showSubscribeSuccessSheet(...) → confirmed（我知道了）→ shellProvider.select(0) + maybePop
        catch → '解析失败：$error'
```

---

## D. 五板块实现要点（BunPod 对照）

| 板块 | BunPod 参考 | MAZHA 落点（真实业务） | 关键参数 |
|---|---|---|---|
| A 点播源主页 | `ExplorePage` + `ExploreBrowse` + `ExploreHeader` + `ExploreCategoryTile` + `ExploreMorphCard` | `HomeView`：`VodExploreHeader`（新）+ 分类 `SliverGrid`（新 `VodExploreCategoryTile`）+ 推荐 strip（原） | 头部 `surfaceContainerHigh`，底部圆角 42，padding LTRB(20,12,20,18)；`换源` tonal/small + swap 图标；统计 pill `N 个站源` / `N 个分类`；分类网格 `SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220, mainAxisExtent: 104, mainAxisSpacing: 12, crossAxisSpacing: 12)`；卡片 `MotionPressable(restRadius: cornerXxl=28, pressedRadius: 48)`，`palette.container`，右上 `ExpressiveShapes.of(seed)` 异形裁剪装饰 `accent@0.28`；标签 `title3 emphasized` 两行 |
| B 海报墙 | `ExploreCategoryPage` 的网格 + `ExploreChartTile` 卡片语义 | 同一 `CategoryListView`（既有）：标题 / 筛选条（`_FilterBar`）/ `SliverGrid` / 自动补页 / 底部 fill | 网格 `maxCrossAxisExtent: 140`、`mainAxisSpacing 14`、`crossAxisSpacing 12`、`childAspectRatio 0.54`；`VodPosterWallCard`：外层 `MotionPressable(cornerMd → pressedRadius 24)`，内 `Stack` 海报（`ClipRRect cornerLg`，`VodImage(url: vod.vodPic)`，空 → `_VodPosterPlaceholder`：`ExpressiveShapes.cover` 边界 + `photos` 图标），左下 `ExpressiveBadge(remarks)`；下方片名 2 行 + 源名 caption2（`showSource` 默认 true） |
| C 搜索页 | `ExploreAppBar`（搜索框）+ `ExploreSearchField`（56 高胶囊 + 清除按钮旋转/缩放动画）+ `ExploreSearchView` / `ExploreSearchResults` | 同一 `SearchView`：容器头部（`surfaceContainerHigh`，底圆角 44）；非激活显示「搜索」`pageTitle`；激活显示 48dp 返回 + `_SearchInput`；`_buildBody` + `AnimatedSwitcher`；结果区所有既有组件原样 | `AnimatedRotation`（−0.25 turn）/`AnimatedScale`（0.6）/`AnimatedOpacity`，时长 `ExpressiveTokens.durationInstant`，`ExpressiveSpringProfile.reduceMotionOf(context)` 为真时 `Duration.zero`；`AnimatedSwitcher` 时长 `durationFast`；空/无结果/失败/加载/错误状态沿用既有 `_SearchProgress`、NullStatus、ExpressivePageLoading、重试按钮；结果卡片 `_HitPoster` 与源 chips `_SourceChip` 未改 |
| D 添加源 | `AddLinkPage` + `AddLinkField`（粘贴/清除切换）+ `AddLinkButton` + `AddLinkError`（AnimatedSize） | 同一 `SubscriptionView` 的「添加点播源」区块：圆角 28 `surfaceContainerHigh` 面板；56 高胶囊输入框；空↔非空 `AnimatedSwitcher`（`ScaleTransition` + `RotationTransition`）在「粘贴」与「清空输入」间切换；`_LinkMatchHint` 实时匹配；全宽 `ExpressiveButton`（loading:_busy）；消息行 `GlyphIcon(warning/checkCircle)`；`initialInput` 预填（从搜索链接结果带入）；已保存源列表 / 单文件站源 / 改绑 / 删除 / 重新解析全保留 | 校验 / 解析 / 持久化 / 成功 sheet 沿用原 `_submit`；不移植播客 RSS；未改动 `SubscriptionStore` 存储模型与键 |
| E 匹配结果 | `ExploreLinkCard`（Morph 卡片、按压反馈、动作入口） | 新 `VodLinkCard`：`MotionPressable(restRadius 28 → pressedRadius 16)`，`tertiaryContainer`（`isError` 时 `errorContainer`，当前调用不传）；左 48dp squircle 图标容器；标题 `headline` + 正文 `body` + 右动作文字 + chevron；`Semantics(button)` 标签 `'$title，$message'`。四态：`existing`（已有点播源 / 动作「管理」）、`addable`（可添加点播源 / 动作「添加」）、`invalid`（无效地址）、`unrecognized`（无法识别的地址） | `looksLikeVodLinkInput`：空 → false；起手 `{` / 含 `://` / `www.` 起手 / `_hostLike` 正则 `^(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}(?:[/?#]\S*)?$` → true。`matchVodLink`：空 → unrecognized；`{` 起手 → jsonDecode（Map → addable；非 Map / FormatException → invalid）；`http(s)://` → `Uri.tryParse` 无 host → invalid；`existingUrls` 精确命中 → existing；否则 addable（`来自 ${uri.host} 的订阅地址，添加后解析站点`）；其他 `://` → invalid（只支持 http:// 或 https:// 地址）；`_hostLike`/`www.` 但无 scheme → unrecognized（缺少 http:// 或 https:// 前缀）；其他 → unrecognized（既不是订阅地址，也不是片名搜索） |

五板块统一的设计语言：Material 3 Expressive 表面与圆角、Morph 卡片（MotionPressable 28→48 / 28→16 / 16→24，`ExpressiveSpringProfile` 弹簧）、异形装饰（`ExpressiveShapes` + `ClipPath`）、沉浸式顶部容器（点播源 42 / 搜索 44 底部圆角）、按压形态变化、合理分类配色（逐 typeId 派生）、深浅主题、状态动画与页面过渡（AnimatedSwitcher）；但没有把五板块做成同一布局（探索用网格、分类用海报墙、搜索用头部+结果网格、添加源用表单面板）。

---

## E. 设计语言、主题、无障碍与偏离登记

- Token 使用：`ColorScheme` 角色（`surfaceContainerHigh/Highest`、`primary/secondaryContainer/tertiaryContainer/errorContainer` 与对应 on 色）；`ExpressiveTokens`（`cornerXxl=28`、`cornerMd/Lg`、`minTapTarget=48`、`durationInstant/durationFast`、`space*`、`icon*`）；字阶 `AppTextStyle.{pageTitle, headline, title3, body, footnote, caption1, caption2}`；圆角经 `AppRadius.all` / `ExpressiveShape.squircle/squircleOnly/clip`；无裸色值新增（D-9 的 HSL 派生仅用 `ColorScheme.brightness` 决定亮/暗两套参数，在浅色/深色真机截图中验证）。
- 减少动效：`ExpressiveSpringProfile.reduceMotionOf(context)`（而非直接 `MediaQuery.disableAnimationsOf`，守住 `p3_2_spring_usage_guard_test`），为真时清除按钮动画与 body 切换均为 `Duration.zero`。
- 无障碍：交互控件 ≥48×48dp（搜索返回 / 搜索清空 / 订阅清空 / 粘贴 均为 126×126 px = 48×48 dp，换源按钮 71×48 dp；见 device_acceptance §11）；`Semantics` 标签：分类卡 `'分类 $label'`、链接卡 `'$title，$message'`、`VodPosterWallCard` 片名；`Semantics(button)` 由 `MotionPressable` 统一提供；触觉经 `ExpressiveHaptics`。
- 深浅主题验证：应用内「我的 → 工具 · 外观 → 外观模式」切浅色 → 主页/分类/搜索三张浅色截图（`r3_10..12`），切回深色（`r3_13`：深色·鲜明 选中）。
- 偏离登记（`docs/design-system/MAZHA_M3_ADAPTATION.md` §3）：
  - **D-8** 点播源 / 搜索沉浸式头部 —— 底部大圆角（42 / 44）`surfaceContainerHigh` 容器（BunPod ExploreAppBar 底角 44 语义）；理由：Explore 设计语言移植的「沉浸式顶部容器」识别；复核条件：上游给出官方顶部容器形状规范或统一 token 时改为 token 并复核。
  - **D-9** 分类卡片配色 —— 每分类以 `typeId` FNV-1a 哈希得 hue，按当前主题亮度用 HSL 派生 container / onContainer / accent（亮暗两套参数，不写死色值）；理由：多分类并列辨识度 + 深浅色一致，且数据只取真实 `home.categories`；复核条件：上游提供分类调色板或对比度审计不达标时复核。
- 结论词：视觉/交互实现 PASS；动效（按压形变、旋转/缩放、AnimatedSwitcher）仅由 widget 测试与源码静态验证，真机只取证静态状态，未逐帧录屏 → 动效项 **UI_ONLY**，不冒充逐帧验收。

---

## F. 测试与静态分析

### F.1 新增测试 `test/p5_vod_explore_r3_test.dart`（11 条，全过）
| 行 | 名称 | 覆盖 |
|---|---|---|
| 50 | `looksLikeVodLinkInput 只对地址/配置输入生效` | 空白 / 纯文本 / 配置 JSON / http URL / 带 www / host-like / 非 http scheme |
| 59 | `已有 / 可添加 / 无效 / 无法识别 四态` | existing（精确命中、忽略首尾空白）/ addable / 无效 JSON / 非 Map JSON / 缺主机名 / 非 http(s) scheme / 缺前缀 / 非链接文本；并断言不把不同 URL 误判为已有 |
| 98 | `TVBox JSON 配置识别为可添加` | `{ "sites": [] }` → addable 且 actionLabel「添加」 |
| 105 | `分类配色按 typeId 稳定，深浅主题分开取色` | 同 key 同色、异 key 不同色、亮/暗 `brightness` 分别取色 |
| 123 | `VodExploreHeader 展示真实站源统计并可换源` | 站名 / 站源数 / 分类数 / 换源回调 / 无返回键 / 无搜索框 |
| 149 | `VodExploreCategoryTile 渲染分类名并响应点击` | 分类名、语义标签、点击回调 |
| 170 | `VodLinkCard 展示匹配结果并触发动作` | 标题/消息/动作文字/点击回调 |
| 194 | `VodPosterWallCard 展示片名/备注/源名，无海报不虚构图片` | 片名/备注徽标/源名；`vodPic` 为空时不渲染 `Image`/`VodImage`，显示占位图标 |
| 220 | `点播源主页：Explore 头部 + 分类卡片 → 分类海报墙` | 用真实结构 stub `homeContentProvider` + `subscriptionProvider`：主页显示 VodExploreHeader、无搜索框、点分类卡进入 `CategoryListView`（海报墙）并加载真实列表（片名可见） |
| 265 | `搜索页：输入链接走真实地址匹配 LinkCard，不发起聚合搜索` | 输入 URL 显示「可添加点播源」LinkCard，`searchSessionProvider` 未被查询（stub 抛错可检出）；`subscriptionListProvider` 提供已有 URL 时显示「已有点播源」 |
| 296 | `订阅源页：预填地址显示匹配提示；清空后回到粘贴按钮` | `SubscriptionView(initialInput: …)` 预填 + 匹配提示；点「清空输入」→ 出现「粘贴」并隐藏匹配提示 |

### F.2 回归与全量
| 运行 | 结果 |
|---|---|
| 相关 11 个测试文件（`p5_vod_explore_r3_test`、`p3_2_spring_usage_guard_test`、`p3_5_guard_self_test`、`p11_section_header_gutter_test`、`p4_5_empty_error_test`、`p4_category_strip_more_test`、`p4_category_pagination_test`、`p4_category_filters_test`、`p9_1_badge_and_immersion_test`、`p9_page_migration_test`、`app_smoke_test`） | **+157 All tests passed** |
| 全量 `flutter test --no-pub` | `03:34 +2631 ~9 -29: Some tests failed.` —— 29 条失败全部为既有 flutter_js 测试缺少本机 `quickjs_c_bridge.dll`（`p4_host_dsl_test`、`p4_js_category_filters_test`、`p4_js_http_replay_test`、`p4_js_site_client_test` 等），与本阶段改动无关；与上一基线（P5-4-R7：`+2620 ~9 -29`）失败集合一致 |
| `flutter analyze --no-pub lib` | **416 issues：0 error / 106 warning / 310 info**（`C:\pt\p5_vod_r3\analyze_lib3.log`）；定向 5 文件仅 5 条既有 home_view 警告/信息，无 error |
| 守卫 | `p3_2_spring_usage_guard_test`（减少动效只经 `ExpressiveSpringProfile`）、`p3_5_guard_self_test`、`p9_1_badge_and_immersion_test`（`home_view.dart` 保留 `ExpressiveBadge(`、`search_view.dart` 保留 `ExpressiveCountBadge`）全部通过 |

---

## G. Release 构建与真机验收

- 构建命令：`flutter build apk --release --build-number 2481 --dart-define=MAZHA_HLS_PROBE=true --no-pub`（先以 2480 验证并发现 3 处小圆形玻璃钮 <48dp，改为 `ExpressiveIconButton` 后重建 2481 并全量重拍证据）
- 2481 结果：exit=0，Gradle 632.0 s，APK `build/app/outputs/flutter-apk/app-release.apk` 40,662,352 B（2026-12-16 00:19:18），versionName 0.1.0 / versionCode 2481 / minSdk 24 / targetSdk 37；`adb install -r` Success。
- 设备：SM-W9025（Galaxy Z Fold6），Android 15 / SDK 35，内屏 1856×2160 px @420dpi（≈707×823 dp），展开竖屏，窗口 `cur=1856x2160`；adb 路径 `D:\dev\android-sdk\platform-tools\adb.exe`，序列号 `RFCX61NMQQM`。
- 真机步骤与截图（13 张，全部 1856×2160；详见 `docs/evidence/p5_vod_explore_r3/device_acceptance.txt`）：
  1. `r3_01_home_dark.png` — 主页：VodExploreHeader「点播源 / 片单┃ / 换源」+「51 个站源」「7 个分类」+ 7 张独立配色分类卡 + 推荐横排；无返回键、无搜索栏、无国家切换。
  2. `r3_02_category_poster_wall.png` — 点「热门电影」→ 海报墙：标题下「片单┃ <修复所有> · 已加载 20 部」、筛选条（排序/热度/最新/评分/地区/全部/华语/欧美/韩国/日本）、5 列真实海报 + 备注徽标 + 片名 + 源名。
  3. `r3_03_search_idle.png` — 搜索空态（沉浸头 + 56 高 pill 输入框 + 最近搜索 + 本源热词）。
  4. `r3_04_search_link_addable.png` — 输入 `https://example.com/tvbox.json` → 「可添加点播源 / 来自 example.com 的订阅地址，添加后解析站点 / 添加」+ 说明「匹配只比对已保存的订阅源 / 单文件站源 URL，不按字符串相似度猜测。」
  5. `r3_05_addsource_prefill.png` — 点卡片 → 现有订阅源页预填（圆角 28 面板、56 高胶囊输入、清空按钮、实时匹配提示「可添加点播源 · …」、全宽「添加并解析」；已保存源列表保留）。
  6. `r3_06_addsource_empty_paste.png` — 清空后回到「粘贴」按钮（Add Link 风格切换）。
  7. `r3_07_search_link_existing.png` — 输入 `http://127.0.0.1:8899/config.json` → 「已有点播源 / 这个地址已经在订阅源或单文件站源里 / 管理」。
  8. `r3_08_search_link_invalid.png` — 输入 `ftp://example.com` → 「无效地址 / 只支持 http:// 或 https:// 地址」，无动作按钮。
  9. `r3_09_search_results_dark.png` — 退出后点热词「云初令」→ 聚合搜索结果（源 chips、状态行「已完成 4/33 · 29 搜索中 · 2 源有结果 · 2 无结果 · 还在搜索…」、结果网格）正常。
  10. `r3_10_home_light.png` / `r3_11_category_light.png` / `r3_12_search_results_light.png` — 应用内切浅色后的主页（pastel 分类卡）/ 海报墙 / 搜索结果。
  11. `r3_13_theme_dark_restored.png` — 切回「深色·鲜明」确认恢复。
- 命中区实测（uiautomator dump）：`退出搜索` 126×126 px、`清空` 126×126 px、`清空输入` 126×126 px、`粘贴` 126×126 px（均 = 48×48 dp）；`换源` 186×126 px（71×48 dp）。
- 不在真机执行的操作（如实）：未点击「添加并解析」执行真实订阅解析，以免改动设备已有 5 条订阅与数据；预填与清空已实测，`_submit` 原流程未改。
- 证据目录：`docs/evidence/p5_vod_explore_r3/`（13 PNG + `device_acceptance.txt`；每张 SHA-256 记录在 device_acceptance.txt，文件写入后已重新计算并覆盖为 2481 版本）。

---

## H. Git 提交、P9 保护与三方 SHA

- 代码提交（提交 1）：`58fa0976eab01ca10cd25cdab369443a85e7d74b` — `feat(vod): port BunPod Explore design to vod source, search and add-source flows`
  显式暂存：`lib/ui/explore/vod_explore.dart`、`lib/ui/explore/vod_link_match.dart`、`lib/ui/home/home_view.dart`、`lib/ui/search/search_view.dart`、`lib/ui/subscription/subscription_view.dart`、`test/p5_vod_explore_r3_test.dart`
- 文档/证据提交（提交 2）：见 `git log`（本文件、`docs/evidence/p5_vod_explore_r3/*`、`docs/design-system/MAZHA_M3_ADAPTATION.md`）
- 未暂存（P9 WIP，原样保留）：10 个修改文件 + 17 个未跟踪文件（`MainActivity.kt`、`ref_player_stage.dart`、`player_stage.dart`、`scrub_preview.dart`、`navigation_dock.dart`、`about_view.dart`、`surface_strings.dart`、`build.gradle.kts`、`docs/p9/P9_1_VISUAL_AUDIT.md`、`test/p9_1_scrub_preview_test.dart`、`ScrubPlayerBridge.kt`、`docs/evidence/p91/*`、`docs/reference/*`、`docs/roadmap/*`、`test/p9_1_dock_long_press_test.dart`、`test/p9_1_scrub_bubble_render_test.dart`、`test/p9_1_scrub_player_test.dart`）
- P9 清单复核（提交前后）：`C:\pt\p4_3\verify_p9.ps1` → `files=27 same=24 diff=3`（`MainActivity.kt` / `ref_player_stage.dart` / `player_stage.dart` 为既有 P9 WIP 本身，无新增 P9 变化）
- `git push origin main`：见交付回复（本机代理 `127.0.0.1:7890` 下 github.com SSL/TLS 握手失败，若仍失败则记录 BLOCKED，待网络恢复后连同 P5-4-R7 两次本地提交一并推送）
- 三方 SHA：待推送成功后 `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` 记录于此（见交付回复）

---

## I. 遗留、限制与下一阶段

1. **原「国家切换入口」在 MAZHA 代码中不存在**：全仓审计只有 TMDB 地区（`appearanceProvider.region` 等）和 CatVod 分类筛选「地区」（`FilterGroup`），无任何国家/地区↔点播源映射数据。故 R3 未删除/替换任何国家入口，主页头部展示的是当前站源真实数据（站源名 / 总站源数 / 分类数 / 换源）。这是审计事实，不是遗漏；如后续产品要求新增"国家/地区"维度，应另行作为新需求立项，不得用假映射填充。
2. **海报墙数据完整性**：只使用源真实返回的 `Vod.vodPic` / `vodRemarks`；无图时显示 Expressive 占位。未做图片 CDN 缓存策略改动（沿用 `VodImage` 既有 memCacheWidth 480 / fadeInDuration 160ms）。
3. **动效验收**：按压形变、清除按钮旋转缩放、`AnimatedSwitcher` 状态切换只有 widget 测试 + 源码断言；真机只取静态截图，未逐帧录屏 → 动效项标 UI_ONLY，未做逐帧真机验证。
4. **添加源真实提交未在真机执行**：`addable → 订阅页预填` 已实测；`_submit` 的 add → reloadCurrent → parsedConfigProvider → 成功 sheet → 回首页流程沿用原实现（逻辑未改，现有测试覆盖），但本次未用真机点击提交解析真实 URL（避免改动设备已有订阅）。
5. **README/文案**：订阅页说明文案保留原文「支持三种输入：TVBox 配置地址、直接粘配置 JSON、或者一个列着配置链接的网页（自动挑第一个能解析的）」；未改其它页面。
6. **既有问题（与本阶段无关）**：29 条 flutter_js 测试因缺少本机 `quickjs_c_bridge.dll` 失败；`flutter analyze lib` 既有 106 warning / 310 info（含 home_view 的 5 条既有信息/警告）；均维持基线水平。
7. **P5-4-R7 遗留推送**：本地两次提交 `dca45eb`（代码）与 `a16289b`（文档/证据）未推送到 `origin/main`（上次 push 因本机代理网络阻断失败），本轮若有推送机会将一并推送并做三方 SHA 复核。
8. **更早阶段遗留**（未在本阶段处理）：P5-3-4 遗留；P5-3-4-β/γ/δ；P5-6 锁定态真机；P5-3-2 TalkBack；真机切集失败路径；长集数截断；字体放大；P5-2 动画逐帧与触觉矩阵；P8.1 资源释放；R1 遗留。
9. **下一阶段**：本阶段完成后停止，不进入 β；由用户确认后再开新阶段。

---

## 附：验收 15 项对照

| # | 验收项 | 状态 | 证据 |
|---|---|---|---|
| 1 | 点播源主页无返回按钮、无搜索栏 | PASS | r3_01（无返回、无搜索框）、UI dump |
| 2 | 原国家切换入口按真实业务改为站源数据展示 | PASS（审计：原入口不存在；改为真实站源头） | §A.4–5、r3_01 头部「片单┃ / 51 个站源 / 7 个分类 / 换源」 |
| 3 | 分类卡片（真实分类、Expressive 卡片）与导航正常 | PASS | r3_01、r3_02、widget 测试「点播源主页：…→ 分类海报墙」 |
| 4 | 分类详情海报墙 | PASS | r3_02 / r3_11（5 列、筛选条、真实海报） |
| 5 | 海报与真实源对应、无假海报 | PASS | `VodPosterWallCard` 只用 `vod.vodPic`；空图占位；测试断言无图不渲染 Image |
| 6 | 搜索页 Expressive 改造 + 状态（输入/清除/无结果/加载/错误） | PASS（动效逐帧 UI_ONLY） | r3_03/04/07/08/09；widget 测试；`AnimatedSwitcher` |
| 7 | 添加源 Add Link 风格（输入/粘贴/清除/提交/错误与成功） | PASS（真实提交未真机执行，见 §I.4） | r3_05/06；`_submit` 原流程；`_LinkMatchHint` |
| 8 | 匹配结果 LinkCard 风格 + 四态区分 | PASS | r3_04/07/08 + 单测四态；`matchVodLink` |
| 9 | 源管理（换源/已保存源/单文件源）与播放链路正常 | PASS | 换源按钮 → showSourceSheet；已保存源列表 r3_05；分类/海报点击 → 原 `_openDetail`/`openUnifiedDetail` |
| 10 | 深浅色主题正常 | PASS | r3_01..09 深色，r3_10..12 浅色，r3_13 恢复深色 |
| 11 | `flutter analyze` 与相关测试通过 | PASS（全量 29 条既有 JS 缺 DLL，非本阶段） | §F.2、日志 `C:\pt\p5_vod_r3\analyze_lib3.log`、`full_test3.log` |
| 12 | Release 构建成功 | PASS | APK 2481，40,662,352 B，exit 0，`build2481.txt` |
| 13 | 真机安装操作截图取证 | PASS | 13 张 r3_*.png + device_acceptance.txt |
| 14 | 独立提交、Git 状态核对 | PASS（本地提交完成；push 见 §H） | §H、`git status` |
| 15 | 无平行搜索/添加/匹配体系、不改数据库/解析器/播放器、不造假数据 | PASS | §A、§B、§C、§D |
