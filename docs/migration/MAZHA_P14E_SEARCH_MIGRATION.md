# MAZHA-P14-E 搜索页迁移报告

- 日期：2026-12-28
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 阶段基线：P14-D 最终同步提交 `855e6ee04189a11a1cbbb0276ae5a3ce61bdb021`
- 源码提交：`20f0cc316b2b83727867c198fc12d1d72a812cb6` — `feat(p14-e): add search filters, state restore and accessible results`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 最终验收构建：`versionCode 4571`（`--build-number 2571`，arm64-v8a release，19,772,599 bytes）
- 证据目录：`docs/evidence/p14/`（索引见 `docs/evidence/p14/README.md`）

## 1. 结论

**P14-E：PASS（限定在现有 MAZHA 搜索页的防抖/取消、历史持久化、筛选恢复、状态反馈与窄/宽窗口可用性；实时源类型数据缺失与宽屏拆栏未单列设计见第 8 节）。**

| 验收项 | 结论 | 依据摘要 |
|---|---|---|
| 防抖与取消 | PASS | 输入 400ms 防抖，只查询最后一次输入；`_submit` 在程序性回写 controller 后再次取消计时器；清空输入立即取消；widget 测试用 5 次输入与 300ms 间隔验证只请求 `matrix`，清空后不再请求 |
| 历史持久化 | PASS | 显式提交写入最近搜索（最多 12 条）；真机输入 `abcxyz` 提交后退出再进入、清空输入显示在最近搜索首位；内存测试验证偏好恢复 |
| 过滤状态可恢复 | PASS | `search_scope` 与 `search_active_site` 写入 `SharedPreferences`；改变范围若当前来源无命中则清空来源；搜索页保活在 shell 的 `IndexedStack` 中，详情返回后查询、范围、来源保持；真机打开详情再返回确认 |
| 加载/空/错状态 | PASS | 既有 `ExpressivePageLoading`、分析进度、错误 NullStatus 与重试保留；新增「当前筛选下没有结果」状态、说明与「清除筛选」动作；筛选后为空不会误报全站无结果 |
| 窄/宽窗口可用性 | PASS（限定） | build 2571 在 Fold6 内屏 707.0×822.9dp、外屏 368.8×905.1dp 显示筛选条、可横滚来源条与自适应网格；widget 360×800 与 1024×700 无溢出；横屏/分屏与宽屏拆栏未做真机验收 |
| 无障碍（P14-E 范围） | PASS（限定） | 结果卡片提供 button + 标题/副标题/来源数语义与 `onTap`；来源 chip 提供「名称，N 条结果」语义与 `onTap`；交互区保持 48dp；未做完整 TalkBack 浏览，共享 `ExpressiveChipGroup` 的双层/分裂语义仍待 P14-I |
| 自动化/静态分析 | PASS | P14-E 测试 7/7；相关回归 81/81；定向 analyze 1 条既有 `unnecessary_import` info、0 error；全量 analyze 366 条既有 info/warning、0 error |
| P9 保护 | PASS | 相对 P14-D 基线 27 文件 `27 MATCH / 0 DIFF`；未暂存/提交 P9 或 P10 工作区内容 |

## 2. 阶段目标与实现边界

依据 `M3CatVod/docs/migration/MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md:120-129`（§5.3），P14-E 在 MAZHA 现有 `search_view.dart` 及搜索依赖上实现：

1. 查询防抖与进行中请求取消；
2. 最近搜索历史持久化，以及从详情/播放返回时恢复查询上下文；
3. 结果过滤状态可恢复；
4. 加载、空结果、错误与重试状态；
5. 窄/宽窗口下的可用性。

边界：采用 MAZHA 自有 Flutter 实现与现有搜索聚合协调器，不复制 Lumora 的 Kotlin/XML/资源/适配器；宽屏拆栏若实现须为自有设计，本轮采用单列自适应结果网格与可横滚筛选行的既有页面结构，不新增拆栏。未修改 `lib/ui/player`、`lib/theme`、`pubspec.yaml`、`android/catvod`、`spider` 或任何 P9 文件。

## 3. 实现

### 3.1 搜索范围模型

`lib/ui/search/search_filters.dart`（新增）：

- `enum SearchScope { all, movie, tv, anime, variety, other }`，带 `value` 与七语言 `labelKey`。
- `bool matches(String typeName)`：`all` 不读取类型；`other` 匹配 `typeBucketOf(typeName) == 'unknown'`；其余比较 `typeBucketOf` 的 `movie/tv/anime/variety` 结果，不自定义另一套分类器。
- `static SearchScope fromValue(String?)`：无法识别或缺失时安全回退 `all`。
- 依赖既有 `typeBucketOf`（`lib/catvod/aggregate_search_coordinator.dart`）的同一套类型分桶，与分组逻辑保持一致。

### 3.2 SearchView

`lib/ui/search/search_view.dart`（最小补丁，约 229 行增改）：

- 新增偏好键 `_scopeKey = 'search_scope'`、`_activeSitePrefKey = 'search_active_site'`；`_loadPrefs()` 同时读取历史、范围和上次来源；`_persistFilters()` 写入范围，来源为空时移除来源键。
- `_setScope(SearchScope next, SearchSession session)`：切换范围后若当前来源在新范围内没有命中，则清空 `_activeSiteKey` 并持久化；`_setActiveSite(String?)` 更新并持久化；清空输入与退出搜索保留范围、清空来源并持久化。
- `_scopeFilterBar(BuildContext context, SearchSession session)`：在结果区顶部渲染「筛选」标签与单选 `ExpressiveChipGroup<SearchScope>`（key `search-scope-filter`，`role: filter`）。
- 结果区先计算 `scopedHits`：范围为 `all` 时用全部命中，否则按 `SearchScope.matches(hit.vod.typeName)` 过滤；过滤后的来源计数按各 `sourceKey` 重新统计，`copyWith(resultCount: count)` 只保留有命中的来源；分组与来源过滤都基于 `scopedHits`，不修改原始 `SearchSession`。
- 当前来源不存在于筛选后的来源列表时自动回退到「全部」来源。
- 筛选后无命中且会话完成时显示 `NullStatus`：标题 `search.noFilteredTitle`、说明 `search.noFilteredHint`、动作 `search.clearFilter`；点击后重置范围与来源并持久化。未完成时继续显示分析进度。
- 来源条增加 key `search-source-filter`；卡片 `_HitPoster` 包裹 `Semantics(button: true, excludeSemantics: true, label: 标题 · 副标题 · N 源, onTap: handleTap)`，同时保留原 `GestureDetector` 点击路径；来源 chip 使用 `search.sourceSemantic`（`{name}`、`{count}`）并补上语义 `onTap`。
- 搜索输入框与清空按钮增加 key `search-input`、`search-clear`；显式提交复用 `_search(keyword)`（默认 `remember: true`），防抖仍调用 `_search(text, remember: false)`，避免每次输入都污染最近搜索。
- 防抖取消：`initState` 中程序性写入 `searchIntentProvider` 的文本后 `_debounce?.cancel()`；`_submit` 在设置 controller 文本和选区后再次取消，避免赋值为同一 controller 的事件重新启动计时器。清空输入即清空 keyword，令 `searchSessionProvider` autoDispose 并通知既有协调器取消上一会话；没有改协调器协议。

### 3.3 本地化

`lib/l10n/search_strings.dart`：新增 10 个 key，全部补齐 zh/en/es/fr/ja/ko/ru：`search.filterLabel`、`search.scopeMovie`、`search.scopeTv`、`search.scopeAnime`、`search.scopeVariety`、`search.scopeOther`、`search.noFilteredTitle`、`search.noFilteredHint`、`search.clearFilter`、`search.sourceSemantic`。`search.all`、`search.sourceCount`、`search.clear` 等既有 key 复用。

### 3.4 测试

`test/p14_search_test.dart`（新增，7 条）：

1. `SearchScope 按类型桶匹配并安全回退`：全部/电影/剧集/动漫/综艺/其他与未知值回退；
2. `范围筛选、站源筛选和空筛选可清除`：结果卡片语义、来源 chip 语义、范围与来源计数随筛选更新、筛选空态与「清除筛选」；
3. `范围和站源写入偏好并在新页面恢复`：新宿主恢复范围与来源，来源不在范围内时回退；
4. `400ms 防抖只查询最后一次输入，清空后不再请求`：验证防抖调度与取消；显式提交写历史；历史不因每次输入膨胀；
5. `加载、无结果与错误状态都给出明确的界面反馈`：无结果、错误重试与筛选空态不混淆；
6. `窄屏和宽屏排版都不溢出`：360×800 与 1024×700 逻辑视口；
7. `从搜索打开统一详情并返回后保留输入、范围和站源`：路由 push/pop 后上下文保留。

## 4. 交互与状态

| 状态 | 表现 | 验证 |
|---|---|---|
| 空闲 | 搜索输入、最近搜索、本源热词；来源和范围标签保持可见 | 真机 `p14e_inner_search_idle.png` |
| 输入中（<400ms） | 不立即发请求；防抖结束后只查最后输入 | 组件测试 4 |
| 搜索中 | 显示既有 `ExpressivePageLoading` / 分析进度；状态行显示已完成/搜索中/各来源问题 | 真机 `p14e_inner_search_results.png`、`p14e_inner_all_results.png` |
| 有结果 | 顶部「筛选」六 chips；来源 chips 带筛选后计数；网格按内容宽度自适应；卡片带语义 | 真机 `p14e_inner_all_results.png`、`p14e_inner_source_ai.png` |
| 非「全部」筛选 | 命中按 `SearchScope` 过滤，来源计数与当前来源同步；无命中时显示筛选空态而非全站无结果 | 真机 `p14e_inner_other_results.png`、`p14e_inner_movie_results.png` |
| 清除筛选 | 恢复全部范围与全部来源，仍保留关键词；按钮点击后面板重新显示结果 | 真机 `p14e_inner_other_results.png`、外屏清理后 `p14e_inner_restored.png` |
| 提交/历史 | 键盘搜索提交后写入最近搜索；退出再进入可恢复 | 真机 `p14e_inner_submit.png`、`p14e_inner_history_final.png` |
| 详情返回 | 查询、范围、来源保持；详情 push/pop 不重建搜索状态 | 真机 `p14e_inner_detail_open.png`、`p14e_inner_back_preserved.png` |
| 错误/无结果 | 既有 `NullStatus` + 重试按钮保留；筛选后空态提供清除动作 | 组件测试 2/5 |

## 5. 自动化与静态分析

- `flutter test test/p14_search_test.dart --no-pub`：7/7 通过（`docs/evidence/p14/p14e_test_final.log`，`00:04 +7: All tests passed!`）。
- 搜索相关回归 81/81 通过（`p14e_regression1.log`；包含 P14-E、搜索本地化、聚合搜索协调/诊断/覆盖/生命周期与 shell keep-alive 等既有测试）。
- 定向 `flutter analyze lib\ui\search\search_view.dart lib\ui\search\search_filters.dart lib\l10n\search_strings.dart --no-pub`：1 条既有 `unnecessary_import` info（`search_view.dart:4:8`，由 `expressive_motion.dart` 已重导出的 `expressive_haptics.dart`），0 error（`p14e_analyze_targeted.log`）。
- 全量 `flutter analyze lib --no-pub`：366 条既有 info/warning，0 error（`p14e_analyze_full.log`）。
- 格式：只对两个新增文件检查/格式化（`dart format --output=none --set-exit-if-changed`，2 files 0 changed）；两个既有文件保持原排版，只保留最小功能 diff，避免把整文件格式化噪声混入提交。
- P9 清单复核：27 MATCH / 0 DIFF（`p9_protected_sha256_check_p14e.txt`）。

## 6. 构建与真机验收

### 6.1 构建

- 命令：`flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2571 --no-pub`
- 结果：`BUILD_EXIT=0`、`Running Gradle task 'assembleRelease'... 278.3s`、`√ Built build\app\outputs\flutter-apk\app-arm64-v8a-release.apk (18.9MB)`（`p14e_build_2571.log`、`p14e_build_2571.status.txt`）。
- APK：19,772,599 字节；`versionCode 4571`、`versionName 0.1.0`；普通 release，无 QA define。

### 6.2 内屏验收（展开 1856×2160 / 420dpi = 707.0×822.9dp）

1. 首页 dock「搜索」→ 空闲页：输入框、最近搜索与本源热词正常；`p14e_inner_search_idle.png/.xml`。
2. 输入 `dune`：键盘打开，400ms 后进入搜索中；状态行显示「已完成 13/32 · 19 搜索中 · 4 源有结果...」，随后显示筛选行（全部/电影/剧集/动漫/综艺/其他）、来源行与 5 列网格；`p14e_inner_search_results.png/.xml`、`p14e_inner_all_results.png/.xml`。
3. 最终状态行「6 源有结果 · 17 无结果 · 2 超时 · 1 失败 · 2 原因未知 · 4 需授权」；来源徽标与筛选后计数一致。
4. 点「电影」→「当前筛选下没有结果」空态和「清除筛选」按钮；原因：实时聚合命中缺少可识别的电影 `typeName`，归入「其他」；这不是筛选逻辑错误（`p14e_inner_movie_results.png/.xml`）。
5. 清除筛选后点「其他」→全部 20 条结果（`p14e_inner_other_results.png/.xml`）；点来源 AI剧 → 来源 selected=true、徽标 6 条、网格只剩该来源结果（`p14e_inner_source_ai.png/.xml`）。
6. 清空后点热词「寒夜怪谈」：范围保持「其他」、来源重置为全部；实时结果同样因缺少 `typeName` 而归入其他；随后改用 `abcxyz` 显式提交，`p14e_inner_submit.png`。
7. 退出再进入搜索 → 清空输入后最近搜索第一项为 `abcxyz`；确认显式提交历史持久化（`p14e_inner_history_final.png/.xml`）。防抖查询 `dune` 不写入历史，避免噪声。
8. 重新搜索「寒夜怪谈」并选 AI剧 来源（5 条可见结果），打开《怪谈设计师2》详情（`p14e_inner_detail_open.png/.xml`），系统返回后查询、范围和来源均保持（`p14e_inner_back_preserved.png/.xml`）。

### 6.3 外屏验收（`cmd device_state state 0`，968×2376 / 420dpi = 368.8×905.1dp，非物理合盖）

- 切换外屏后同样保留搜索状态；`p14e_outer_results.png/.xml` 可见 6 个范围 chips、来源横条和 3 列网格；系统重新弹出输入法。此前选中的 AI剧 chip 在横向列表视口外（bounds 为 0,0），但过滤结果仍为该来源的 5 条；需横滑来源行才能看到选中 chip。结果正确，但存在「选中项未自动滚入视口」的观察项。
- 隐藏键盘后 `p14e_outer_all.png/.xml` 可见完整 6 个范围 chips 和来源行；点哔哔合集来源 → selected=true、20 条结果 3 列网格（`p14e_outer_source.png/.xml`）；点「电影」→筛选空态（`p14e_outer_empty.png/.xml`）；清除筛选后恢复（`p14e_outer_cleared.png`）；随后 `cmd device_state state 3` 恢复内屏，查询保留（`p14e_inner_restored.png/.xml`）。

### 6.4 日志

- `p14e_logcat.txt` 共 1870 行；`E/flutter` 11 行均为 Flutter engine 的 `Reported frame time is older than the last one; clamping.`（发生在 22:15–22:20 的滚动/输入法/切屏前后）；应用框架错误 0、RenderFlex overflow 0、FATAL/Unhandled 0。仅见既有自动探针 PROBE 367 行，与 P14-E UI 逻辑无关。

## 7. UI 评审（八维，满分 16）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 搜索输入 → 筛选/来源 → 结果网格的路径单一；空态给出下一步 |
| 信息层级 | 2/2 | 输入框 → 范围筛选 → 来源/计数 → 状态 → 网格；不把来源混进范围 chips |
| 组件语义 | 2/2 | 范围用 filter chip、来源用选择 chip、清除用 ExpressiveButton/IconButton；结果卡为 button 语义 |
| Token 纪律 | 2/2 | 全部使用现有颜色、字阶、间距与组件；无新增裸色/字体/阴影 |
| 自适应 | 1/2 | Fold6 内/外屏与 360/1024 逻辑视口通过；未实现宽屏拆栏，外屏选中来源 chip 不自动滚入视口，横屏/分屏真机未测 |
| 状态与反馈 | 2/2 | 空闲/搜索中/有结果/筛选空/全站空/错误重试/清除筛选/历史/详情返回均有明确反馈 |
| 无障碍 | 1/2 | 48dp 命中、卡片与来源 chip 语义及 `onTap` 具备；未做完整 TalkBack；共享 `ExpressiveChipGroup` 重复/分裂语义待 P14-I |
| Expressive 克制 | 2/2 | 不新增装饰性动效；沿用既有搜索页视觉语言 |
| **合计** | **14/16** | 无 0 分项 |

## 8. 已知限制与未测项

1. 真机搜索数据多数没有可识别的 `typeName`，因此内屏 电影/剧集/动漫/综艺 这些非空筛选结果为 NOT TESTED；真机正向筛选是「其他」（unknown）与来源过滤。分类筛选在 widget 测试中用带类型的夹具覆盖。
2. 上游允许宽屏拆栏采用 MAZHA 自有设计；本轮保持单列自适应网格 + 可横滚筛选行，未新增宽屏拆栏。Fold6 内屏 707dp 与外屏 368.8dp 已测；横屏、分屏、平板级宽度与 200% 字号整页浏览未做真机验收。
3. 外屏切换后选中的来源 chip 可能在横向列表视口外，需要横滑；过滤结果正确，自动滚入视口留待 P14-G/P14-I 评估。
4. 共享 `ExpressiveChipGroup` 存在来源/范围 chip 的重复或分裂 Semantics（uiautomator 中选中态位于无 desc 的父节点，带标签的 button 节点 selected=false）；这是既有组件层问题，本阶段没有改组件库，列入 P14-I。
5. 宽屏结果的右侧竖向 dock 仍浮在网格上方，沿用现有 shell 行为；本轮不动 `navigation_dock.dart`（P9/P10 保护范围），在 P14-G/I 可评估结果区避让。
6. 只有显式提交（键盘搜索动作/搜索动作）才写入最近搜索；防抖搜索不写历史是有意设计，避免连续输入产生历史噪声。
7. 当前搜索使用既有聚合协调器，32 个来源的实时搜索可能跨多秒完成；状态行持续显示进度，筛选基于已完成返回的命中逐步更新。这是既有聚合行为，不是 P14-E 引入。
8. 日志中的 11 条 engine `Reported frame time ... clamping` 是滚动/输入法/切屏造成的帧时间戳告警，不是 Dart 异常；未发现 Flutter 框架错误、RenderFlex 溢出或 FATAL。

## 9. 证据与提交

- 自动化/构建/日志：`p14e_test_final.log`、`p14e_regression1.log`、`p14e_analyze_targeted.log`、`p14e_analyze_full.log`、`p14e_build_2571.log`、`p14e_build_2571.status.txt`、`p14e_logcat.txt`。
- 内屏证据：`p14e_inner_search_idle.png/.xml`、`p14e_inner_search_loading.png`、`p14e_inner_search_results.png/.xml`、`p14e_inner_all_results.png/.xml`、`p14e_inner_movie_results.png/.xml`、`p14e_inner_other_results.png/.xml`、`p14e_inner_source_ai.png/.xml`、`p14e_inner_hot_results.png/.xml`、`p14e_inner_submit.png`、`p14e_inner_history_final.png/.xml`、`p14e_inner_detail_open.png/.xml`、`p14e_inner_back_preserved.png/.xml`。
- 外屏与恢复证据：`p14e_outer_results.png/.xml`、`p14e_outer_all.png/.xml`、`p14e_outer_source.png/.xml`、`p14e_outer_empty.png/.xml`、`p14e_outer_cleared.png`、`p14e_inner_restored.png/.xml`。
- P9 保护：`p9_protected_sha256_check_p14e.txt`（27 MATCH / 0 DIFF）。
- 源码提交：`20f0cc316b2b83727867c198fc12d1d72a812cb6`（4 files，显式暂存；新增 `search_filters.dart`、`p14_search_test.dart`，修改 `search_view.dart`、`search_strings.dart`；不含 P9/P10）。
- 文档/证据提交：`a4747d69d41e547df3a0f48499a1b37b220cbf5f` — `docs(p14-e): add search migration report and device evidence`（44 files；含本报告、主报告、索引、40 个 P14-E 证据与 P9 校验记录；日志以 `git add -f` 加入）。
- 推送与三方核对：`git push origin main` 成功（`855e6ee..a4747d6`）；推送后 `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `a4747d69d41e547df3a0f48499a1b37b220cbf5f`；推送后 P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14e_after_push.txt`）。同步记录见 `docs/evidence/p14/p14e_sync.txt`。
- 本轮只推已验收提交；worktree 中既有 P9/P10 WIP 保持未提交。
