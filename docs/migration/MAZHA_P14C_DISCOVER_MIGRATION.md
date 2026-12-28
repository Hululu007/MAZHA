# MAZHA P14-C：Discover 首页迁移报告

- 日期：2026-12-28
- 状态：**PASS**（自动化与 Fold6 内/外屏真机验收；未测项见 §7）
- 基线：P14-B `4855666bd69f76eb2e28126d4aa940fb28b74cf3`
- 源码提交：`9eeb25203c156d305a8a876d4662d21f47af4ebd` — `feat(p14-c): migrate Discover filtering, inline search and candidates`
- 采用边界：延续 P14-B 审计结论，全部为 MAZHA 独立 Flutter 实现，不复制 Lumora 的 Kotlin/Java、XML、drawable、图标、字符串、截图、测试或构建配置，不引入其 Media3/Room/OkHttp/Retrofit/ZXing/QuickJS/Jsoup/libtorrent4j 等依赖，不复制其 TMDB 凭据。

## 1. 阶段目标与结果

P14-C 以既有 `lib/ui/discover/`、`lib/ui/home/`、`lib/metadata/` 为入口，补齐 Discover 的「筛选可见、搜索就地、候选来源可解释、空态不假装有内容」：

1. **范围筛选**：新增 `全部 / 电影 / 剧集` 三态筛选（`DiscoverScope`），只使用窗口约束布局，不按设备型号、displayId 或刷新率分支。
2. **就地搜索**：在 Discover 内展开 TMDB 搜索栏，保留范围筛选；支持清除、关闭、键盘搜索提交与 450ms 防抖。
3. **候选网格**：新增「发现候选」自适应网格，按当前范围汇总 movie/tv feed，交替去重并限制 12 张卡片；卡片点击复用既有 `_openWork` 进入统一详情。
4. **完整状态**：待输入提示、加载骨架、空结果、错误说明 + 原地重试、部分 feed 失败提示、未配置凭据提示。
5. **数据层**：新增 `TmdbClient.searchFeed` 与 `tmdbSearchFeedProvider`；`searchFeed` 支持 multi/movie/tv 端点、空 query 防护、401 自定义凭据回退内置凭据与统一错误分类。
6. **设计系统**：复用 `ExpressiveChipGroup`、`ExpressiveIconButton`、`MotionPressable`、`ExpressiveEmptyState`、`ExpressiveSkeleton`、`TmdbPicture`、`RatingBadgeRow` 及 `ExpressiveTokens`；未新增依赖。

## 2. 实现

### 2.1 TMDB 搜索数据层

`lib/metadata/tmdb_client.dart` 新增：

```dart
Future<TmdbFeed<TmdbCard>> searchFeed({
  required String query,
  String kind = 'all',
  int page = 1,
})
```

- 空 query 不发请求，返回 `TmdbFailureKind.match` 与「请输入搜索关键词」。
- 未配置凭据返回 `notConfigured`；`kind=all` 走 `/search/multi`，仅保留 `media_type` 为 movie/tv 的条目；`movie`/`tv` 走 `/search/movie`、`/search/tv`。
- 参数包含 `query`、`language`、`include_adult=false`、`page` 与凭据；响应 `results` 缺失或非数组时返回 `parse`。
- 401 时经 `_searchFeedWithFallback` 使用内置凭据重试一次，成功后 `usedFallback=true` 并设置 `fallbackSignal`；不暴露新凭据。
- HTTP/超时/网络异常沿用既有失败分类与中文提示；空结果返回 `match`。

### 2.2 Provider

`lib/providers/tmdb_providers.dart` 新增：

```dart
final tmdbSearchFeedProvider = FutureProvider.autoDispose.family<
    TmdbFeed<TmdbCard>, ({String query, String kind})>(...);
```

provider 先 `await ensureTmdbImageBase(ref)`，再调用 `tmdbClientProvider.searchFeed`。

### 2.3 Discover UI

新增 `lib/ui/discover/discover_explorer.dart`：

- `DiscoverScope`、`DiscoverScopeBar`：`ExpressiveChipGroup<DiscoverScope>` 单选 filter；`ExpressiveIconButton` 负责搜索/关闭，具备工具提示与语义标签，命中区由组件保证 ≥48dp。
- `DiscoverSearchBar`：`TextField` + 前缀搜索图标 + 文本非空时的清除按钮；`TextInputAction.search`。
- `DiscoverCandidateGrid`：`LayoutBuilder` + `Wrap`，按可用宽度 2–6 列，卡片 2:3 海报、标题最多两行、年份与 TMDB 评分使用 `Wrap` 避免窄宽溢出；语义标签由完整的「标题 · 类型 · 年份 · TMDB 分数」组成，内层视觉使用 `ExcludeSemantics`。
- `DiscoverCandidateSkeletonGrid`、`DiscoverNotice`：骨架与 info/warning 提示行。

`lib/ui/discover/discover_view.dart`：

- 状态新增 `_scope`、`_searchOpen`、`_searchQuery`、`_searchPending`、450ms `_searchDebounce`、`_scrollController`。
- 普通态顺序：Hero → **DiscoverScopeBar** → ContinueWatching → 资料说明 → 发现候选 → 自定义布局 → fallback note → 按范围过滤的 TMDB 模块 → 仅 all 的 facets/people。
- 搜索态：顶部搜索栏 → DiscoverScopeBar → 状态体；隐藏 Hero、继续观看、候选与下面模块。切换范围会对当前 query 重新查询。
- 候选区监听 `tmdbFeedProvider('movie')` / `('tv')`；`all` 交替合并去重并取前 12；某个 feed 部分失败时保留已有卡片并显示 `discover.partialUnavailable`。
- 刷新会失效 trending、facets、movie/tv feed 及当前搜索 provider。
- 点击网格/搜索结果卡片继续复用原 `_openWork`（聚合搜索 → `UnifiedDetailView`）。

### 2.4 本地化

`lib/l10n/discover_strings.dart` 新增 16 个 key，覆盖 zh / en / es / fr / ja / ko / ru 七种语言：范围标签与三项、搜索提示/清除/关闭/空闲/搜索中/结果标题/空结果、候选标题与副说明、仅资料提示、部分不可用提示。键名：

`discover.scopeLabel`、`discover.scopeAll`、`discover.scopeMovie`、`discover.scopeTv`、`discover.search`、`discover.searchClose`、`discover.searchHint`、`discover.searchClear`、`discover.searchIdle`、`discover.searching`、`discover.searchResultsTitle`、`discover.searchEmpty`、`discover.candidatesTitle`、`discover.candidatesSubtitle`、`discover.metadataOnly`、`discover.partialUnavailable`。

### 2.5 变更文件（源码提交）

| 文件 | 变更 |
|---|---|
| `lib/metadata/tmdb_client.dart` | `searchFeed`、`_searchFeedWithFallback`、错误与 401 回退 |
| `lib/providers/tmdb_providers.dart` | `tmdbSearchFeedProvider` |
| `lib/ui/discover/discover_explorer.dart` | 新增范围条、搜索栏、候选网格、骨架、提示 |
| `lib/ui/discover/discover_view.dart` | 范围筛选、就地搜索、候选区、刷新与状态集成 |
| `lib/l10n/discover_strings.dart` | 16 个七语言文案 |
| `test/p14_discover_test.dart` | 新增 16 条数据/组件/集成测试 |

未改动任何 P9 保护文件或播放器文件。

## 3. Fold 双屏验收中发现并修复的两个问题

本阶段真机验收实际发现并修复了两处自适应布局问题，未用设备型号作为分支依据：

1. **外屏底部 dock 遮挡范围条**（build 2567）：外屏 368.8dp 宽时，位于页面底部的范围条与底部导航 dock 水平重叠；UI 树显示范围条 y≈2059–2324 与 dock y≈2169–2310 重叠。修复：将 `DiscoverScopeBar` 从页面底部移到 Hero 之后、ContinueWatchingRail 之前（`discover_view.dart` `_sections` 顺序调整）；新增集成测试验证 968×2376 视口下范围条位于继续观看之前且在屏幕内。
2. **内屏竖向 dock 遮挡页面搜索按钮**（build 2568）：范围条上移后，内屏右侧竖向 dock 覆盖位于行尾的页面搜索图标。修复：在 `DiscoverScopeBar` 把 `ExpressiveIconButton` 放在 row 首（左侧），范围 chip 组在其右侧；更新组件测试断言搜索按钮中心在「全部」chip 左侧。

最终 build 2569 的实测边界：

- 内屏：页面搜索 `[42,1360][168,1486]`；`发现范围` 语义区 `[179,1360][1825,1486]`；右侧 dock 自身 `[1628,1666][1801,1852]`，不再重叠。
- 外屏：页面搜索 `[42,1494][168,1620]`；范围语义区 `[179,1494][937,1620]`；底部 dock 按钮 y≈2169–2310，不再重叠。

## 4. 自动化与构建

| 检查 | 结果 | 证据 |
|---|---|---|
| Dart 格式 | 6 文件 `Formatted 6 files (0 changed)`，exit 0 | `docs/evidence/p14/p14c_final_format.log` |
| 定向测试 | `test/p14_discover_test.dart`：`00:03 +16: All tests passed!`（8 数据层 / 4 组件 / 4 集成） | `docs/evidence/p14/p14c_discover_tests.log` |
| 相关回归 | discover + module l10n + site/spider interaction + 两个 P6 TMDB 测试：`00:04 +43: All tests passed!` | `docs/evidence/p14/p14c_final_regression.log` |
| 定向分析 | `flutter analyze lib/ui/discover/discover_explorer.dart test/p14_discover_test.dart --no-pub` → `No issues found!` | `docs/evidence/p14/p14c_analyze_targeted.log` |
| 全量分析 | `flutter analyze lib --no-pub` → 366 issues（存量 info/warning），0 error | `docs/evidence/p14/p14c_final_analyze_full.log` |
| Release 构建 | arm64 release，`18.8MB`，19,761,911 bytes，versionCode 4569，Gradle 302.1s，`BUILD_EXIT=0` | `docs/evidence/p14/p14c_build_2569.log` |
| P9 保护 | 27 个文件 SHA-256：27 MATCH / 0 DIFF | `docs/evidence/p14/p9_protected_sha256_check_p14c.txt` |

构建命令：`flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2569 --no-pub`（普通 release，无 QA define）。

测试覆盖：`TmdbClient.searchFeed` 请求端点/查询参数/movie·tv·multi 过滤/空结果/缺 results/401 回退/500 错误；范围条单选与搜索按钮语义和点击区；搜索框输入、清除与提交；候选网格宽度换列、语义与点击；窄屏范围条顺序与可见性；DiscoverView 搜索切换、450ms 防抖、范围重查、空态、错误重试与未配置凭据。

## 5. 真机验收

设备：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`），420dpi / 2.625。

- 内屏：1856×2160 px = 707.0×822.9 dp，展开态 `cmd device_state state 3`。
- 外屏：968×2376 px = 368.8×905.1 dp；通过 `cmd device_state state 0` 切系统折叠态，属于 DeviceStateManager 切换，非物理合盖。
- 安装：`adb install -r` build 2569 → Success；`am force-stop` 后冷启动 `com.m3catvod/.MainActivity`，当前焦点为 MainActivity。

**内屏验收（build 2569）**

1. 发现页首屏：Hero、左侧搜索按钮、全部/电影/剧集范围条、继续观看依次显示；无 dock 遮挡。证据：`p14c_2569_inner_top.png` / `.xml`、`p14c_2569_inner_search_open.png`。
2. 点左侧搜索按钮后搜索栏聚焦、键盘弹出，左侧关闭 X 可点；输入 `dune`（全部范围）返回 12 条电影+剧集结果，如「沙丘 · 电影 · 2021 · TMDB 7.8」「沙丘：预言 · 剧集 · 2024 · TMDB 7.2」。证据：`p14c_2569_inner_search_dune.png` / `.xml`。
3. 关闭搜索后鼠标滚轮两次下滚，看到「发现候选」4 列网格，标题、海报、年份与 TMDB 评分正常，电影与剧集混合。证据：`p14c_2569_inner_candidates.png` / `.xml`。
4. （build 2567 已验证）范围条「电影」选中后父节点 `selected=true`；切「剧集」重查；清除后输入不存在词显示「没有找到匹配的影视资料」且无重试按钮；关闭搜索保留范围状态。

**外屏验收（build 2569）**

1. 滚到顶部后首屏显示 Hero、左侧搜索、全部/电影/剧集、继续观看；范围条与底部 dock 不重叠。证据：`p14c_2569_outer_top.png` / `.xml`。
2. 点左侧搜索 → 输入 `dune` → 12 条结果；点左侧 X 关闭后回到首屏。证据：`p14c_2569_outer_search.png` / `.xml`。
3. 验收后恢复内屏 state 3，`wm size` 回到 1856×2160。

**日志**

`adb logcat -d -v time -s flutter:I M3CatVod:I` 采集 1165 行（`p14c_2569_logcat.txt`）：`FLUTTER_ERROR_LINES=0`、`FATAL_OR_UNHANDLED=0`，自动后台探针继续运行（Guard player 跳过 44 次、探针记录 349 条）。日志中自动站点探针的一处站点空指针属于既有探针结果，不是 Flutter UI 异常。

## 6. UI 评审（八维 14/16，无 0 分项）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 用户可直接筛选全部/电影/剧集、就地搜索、点击候选进入详情；「仅展示 TMDB 影视资料」说明下一步 |
| 信息层级 | 2/2 | 普通态 Hero → 范围条 → 继续观看 → 资料说明 → 候选 → 模块；搜索态收敛为搜索栏/范围/结果，隐藏无关内容 |
| 组件语义 | 2/2 | 单选过滤使用 `ExpressiveChipGroup`；搜索/关闭为带 label 的 `ExpressiveIconButton`；可点卡片使用 `MotionPressable` 并提供合并语义；状态使用 `ExpressiveEmptyState` / `ExpressiveSkeleton` |
| Token 纪律 | 2/2 | 色/形状/字阶/间距/动效来自 `ExpressiveTokens`、`AppCorner`、`AppTextStyle`、`ColorScheme`；列数只看可用宽度，不读取机型/displayId/刷新率 |
| 自适应 | 1/2 | 内屏与外屏真机均通过；候选网格组件测试覆盖窄/宽宽度换列；未做横屏、分屏中间宽度与矮高度真机验证 |
| 状态与反馈 | 2/2 | 输入中/加载骨架、空闲提示、空结果、错误+重试、部分 feed 失败提示均可见；搜索失败可原地 `invalidate` 重试 |
| 无障碍 | 1/2 | 控件语义标签、卡片合并朗读、≥48dp 命中由组件约束；未做 200% 字号全量、对比度实测与完整读屏流程 |
| Expressive 克制 | 2/2 | 未新增装饰动画；保留既有 Hero 与轻量过渡；候选只使用必要信息层级 |
| **合计** | **14/16** | 观察项与未测项见 §7 |

## 7. 限制、观察项与 NOT TESTED

1. **NOT TESTED — 横屏/分屏/矮高度**：真机仅验收 Fold6 展开内屏与外屏两个窗口；未对横屏、分屏中间宽度、`<480dp` 高度做真机验收。组件测试覆盖 320dp/1000dp 宽候选网格换列与 968×2376 视口；模拟视口不等同于真机。
2. **NOT TESTED — 无障碍全量**：未做 200% 字号全量、对比度实测、完整读屏往返与减少动效偏好真机验收；图标按钮与卡片语义已在组件/XML 中确认。
3. **NOT TESTED — 刷新率/帧率**：未采集，不声称动效刷新率或掉帧。
4. **NOT TESTED — 真实真机网络错误/部分失败**：失败重试、部分 feed 失败、未配置凭据由 widget 测试及本地 HttpServer 夹具覆盖；真机未主动断网或注入 4xx/5xx。
5. **搜索分页**：UI 只消费 `searchFeed` 的第一页；接口保留 `page` 参数但尚无加载更多。候选区每个 feed 也取第一页后合并限制 12 张。
6. **既有浮动 dock 观察项**：验收过程中曾观察到右侧浮动 dock 与 Discover 叠加时，ADB 触摸注入有时落到下层内容（该 dock 属 P9/P10 既有 WIP，本阶段未改）；P14-C 页面内搜索/范围/结果控件均可点。未判定根因，留待既有 shell/dock 工作处理。
7. **顶部手势观察项**：在 build 2567/2568 的 ADB `input swipe` 测试中，从 Hero 或横向继续观看 rail 起始的竖向滑动多次未见页面滚动；从候选网格区域起始的 `input touchscreen swipe` 与全页鼠标滚轮可滚动。2569 未重新定位该差异；不将其归因于本阶段新增代码。
8. **上游对照**：本阶段没有复用 Lumora 源码、资源或依赖；只借用 P14-B 审计中的产品语义（筛选可见、搜索就地、候选可解释、空态不假装有内容）。

## 8. 证据索引

主证据位于 `docs/evidence/p14/`，索引见 [`docs/evidence/p14/README.md`](../evidence/p14/README.md)：

- 内屏：`p14c_2569_inner_top.png` / `.xml`、`p14c_2569_inner_search_open.png`、`p14c_2569_inner_search_dune.png` / `.xml`、`p14c_2569_inner_candidates.png` / `.xml`
- 外屏：`p14c_2569_outer_top.png` / `.xml`、`p14c_2569_outer_search.png` / `.xml`
- 修复前对照：`p14c_before_outer_scope_overlap.png` / `.xml`、`p14c_before_inner_search_under_dock.png`
- 日志：`p14c_build_2569.log`、`p14c_2569_logcat.txt`、`p14c_final_format.log`、`p14c_final_regression.log`、`p14c_final_analyze_full.log`、`p14c_analyze_targeted.log`、`p14c_discover_tests.log`
- P9：`p9_protected_sha256_check_p14c.txt`
- 同步：`p14c_sync.txt`（推送后记录）

## 9. 源码与文档提交

- 源码提交：`9eeb25203c156d305a8a876d4662d21f47af4ebd` — `feat(p14-c): migrate Discover filtering, inline search and candidates`（6 个文件，未包含 P9/P10 WIP）。
- 文档/证据提交：`847a95c4359801df3afdb9bdccc3da4a3f584222` — `docs(p14-c): add Discover migration report and device evidence`（25 个文档/证据文件；日志以 `git add -f` 加入）。
- 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `847a95c4359801df3afdb9bdccc3da4a3f584222`（仓库 `https://github.com/zuopie2024/MAZHA.git`，分支 `main`）。
- P9 推送后复核：27 MATCH / 0 DIFF；详细记录见 `docs/evidence/p14/p14c_sync.txt`，主报告 §10 已同步。
