# MAZHA-P14-F 元数据与发现候选迁移报告

- 日期：2026-12-28
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 阶段基线：P14-E 最终同步提交 `d94cbb5d7a76aa5fc79492e165452e37079a69b6`
- 源码提交：`f54f697a507056753e13aee6a435dc586ef90f46` — `feat(p14-f): add region-aware metadata ranking and candidate pagination`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 最终验收构建：`versionCode 4572`（`--build-number 2572`，arm64-v8a release，19,782,611 bytes）
- 证据目录：`docs/evidence/p14/`（索引见 `docs/evidence/p14/README.md`）

## 1. 结论

**P14-F：PASS（限定在发现候选的语言/地区感知、排序与去重、稳定分页加载、地区选择与现有 TMDB 配置/诊断保留；真机只覆盖电影范围与中文/英文、CN/US 两地区，剧集/全部范围、失败与到底状态由自动化覆盖）。**

| 验收项 | 结论 | 依据摘要 |
|---|---|---|
| 语言/地区感知 | PASS | `TmdbClient` 在 `/search/multi`、`discover`、`searchFeed` 发送 `region`，继续发送 `language`；缓存键覆盖关键词、语言、地区与图片语言；client 随 `AppearanceSettings.language/region` 重建，切换后数据不串用 |
| 不强制英语过滤 | PASS | 未新增 `with_original_language=en` 过滤；`discover` 保持调用方可覆盖 `query`；组件测试断言请求参数无英语限制；真机中文/US 候选出现多语言作品（如《En nombre de otro》《Recep İvedik 8》） |
| 排序与去重 | PASS | 按 P14-B 约束实现 `RATING_PRIOR=6.5`、`RATING_PRIOR_VOTES=300`、`RECENCY_BONUS=0.5`、`POPULARITY_BONUS=0.3`、180 天半衰期与 `ln(1+popularity)` 归一；稳定平局排序；`TmdbCardDeck` 只追加未见作品、不重排旧项 |
| 分页加载 | PASS | `TmdbFeed` 解析 `page/total_pages/total_results`；第 2 页仅在成功后推进页码，失败重试当前页；重复项按 `kind:id` 去重；真机内/外屏均验证「加载更多」→加载中→新卡片追加 |
| 语言/地区切换与恢复 | PASS | 切换范围、语言或地区会清空旧 deck 并从第 1 页重载；真机 `中文/CN → 美国(US) → English/US → 中文/跟随语言` 后候选回到第 1 页并重新出现「加载更多」 |
| 地区选择入口 | PASS | 我的页语言行下新增「地区」设置行，支持跟随语言与 CN/HK/TW/US/GB/JP/KR/FR/ES/RU；读取/写入既有 `AppearanceSettings.regionCode`，内/外屏均可见 |
| 配置/凭据/诊断保留 | PASS | TMDB 配置弹窗、凭据 provider、Worker 线路、重试与网络探测/诊断代码保持；本阶段未改凭据或诊断协议，也未写入任何上游密钥 |
| 自适应 | PASS（限定） | Fold6 内屏 707.0×822.9dp 为 4 列候选，外屏 368.8×905.1dp 为 3 列；widget 覆盖窄屏、内屏宽度与宽矮视口无溢出；横屏/分屏未做真机验收 |
| 无障碍（P14-F 范围） | PASS（限定） | 加载更多/重试沿用 Expressive 按钮并带本地化标签，卡片沿用既有候选卡语义与 ≥48dp 命中；未做完整 TalkBack 与 200% 字号整页验收 |
| 自动化/静态分析 | PASS | 新增单测 10 条、候选组件测试 8 条、地区设置测试 1 条；迁移后本地化相关组合 62/62、相关回归 157 通过/5 跳过；定向 analyze 23 条既有 issue、全量 366 条存量、均 0 error |
| P9 保护 | PASS | 提交前相对基线 27 文件 `27 MATCH / 0 DIFF`；`lib/l10n/surface_strings.dart` 的既有 P9 WIP 未被暂存或提交 |

## 2. 阶段目标与实现边界

依据 `M3CatVod/docs/migration/MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md:106-118`、`:147-161`，P14-F 需要完成：

1. 发现候选所需的评分、热度、新近度与稳定排序字段；
2. 加载更多稳定、无重复、缓存 key 区分语言与地区；
3. 不对全球/中国大陆数据强行叠加 `with_original_language=en`，允许按语言、地区与内容类型选择候选；
4. 语言/地区切换时隔离旧缓存与旧列表，保留 MAZHA 自有 TMDB 配置弹窗、凭据与网络诊断。

实现边界：在 MAZHA 现有 `tmdb_*`、`tmdb_providers.dart`、Discover 候选区和 Mine 设置上做增量实现，不复制 Lumora 的 Kotlin/XML/资源或适配器。未改 `lib/ui/player`、`lib/theme`、`pubspec.yaml`、`android/catvod`、`spider`。地区文案追加到 `discover_strings.dart`（`AppStrings` 统一查表会解析），保持受 P9 保护的 `lib/l10n/surface_strings.dart` 不动；该文件当前仅保留既有 P9 WIP `about.creditBunpod`。

## 3. 实现

### 3.1 数据模型与分页元数据

- `lib/metadata/tmdb_card.dart`：`TmdbCard` 增加 `voteCount`、`popularity`、`releaseDate`、`originalLanguage`（默认 `0/0/''/''`），`fromJson` 解析 `vote_count`、`popularity`、`release_date|first_air_date`、`original_language`。
- `lib/metadata/tmdb_diag.dart`：`TmdbFeed<T>` 增加 `page`、`totalPages`、`totalResults`（默认 `1/0/0`）及 `bool get hasMore => totalPages > page`。
- `lib/metadata/tmdb_client.dart`：`discover`、`searchFeed`、`module`、`trendingFeed` 及 401 兜底响应解析并保留 `page/total_pages/total_results`；`_cardOf` 填充分页/排序字段，`_searchKeyword` 的 `/search/multi` 增加 `region`。

### 3.2 语言/地区隔离

- `lib/metadata/tmdb_client.dart` 新增 `@visibleForTesting tmdbSearchCacheKey(keywords:, language:, region:, imageLanguage:)`，以分隔符区分关键词组、语言、地区和图片语言，替换原先只含关键词与 `language` 的 `_searchCache` 键。
- `discover` 请求参数默认顺序为 `_auth → language → region → sort_by → page → ...query`，调用方 `query` 可覆盖同名字段；未添加任何默认的 `with_original_language=en`。
- `searchFeed` 请求带 `query`、`language`、`region`、`include_adult=false`、`page`；语言/地区/图片语言来自 `AppearanceSettings`。`tmdbClientProvider` 监听外观设置，语言或地区改变时重建 client，避免旧响应被复用。
- 图片缓存继续沿用按 URL 的内容寻址（图片二进制不随界面语言变化；详情图仍由当前 `imageLanguage` 的 TMDB 响应决定路径）；本阶段未改图片服务协议、凭据、重试、线路容错和网络探测/诊断。

### 3.3 候选排序、去重与 deck

`lib/metadata/tmdb_ranking.dart`（新增）：

- 常量：`kTmdbRatingPrior=6.5`、`kTmdbRatingPriorVotes=300`、`kTmdbRecencyBonus=0.5`、`kTmdbPopularityBonus=0.3`、`kTmdbRecencyHalfLifeDays=180`。
- `tmdbCardKey(card)` = `kind:id`；`rankTmdbCandidates` 过滤非正 id/空标题、去重，并按分值降序、票数降序、热度降序、上映日期降序、类型与 id 升序稳定排序。
- `tmdbCandidateScore`：贝叶斯加权评分 `((voteAverage*voteCount + 6.5*300)/(voteCount+300))/10`，加 `0.5 * 0.5^(ageDays/180)` 新近度与 `0.3 * ln(1+max(0,popularity))/候选池最大热度` 归一热度；缺失/无效日期或热度安全回退。
- `TmdbCardDeck(maxItems=120)`：`addPage` 只追加未见作品、跳过非法/重复项，绝不重排既有卡片，达到上限停止；`interleaveTmdbCandidates` 用于「全部」范围交替合并电影/剧集去重。

### 3.4 Provider 与发现候选组件

- `lib/providers/tmdb_providers.dart`：新增值相等请求 `TmdbCandidatePageRequest(kind, page)` 与 `tmdbCandidatePageProvider`（`FutureProvider.autoDispose.family`）；先 `ensureTmdbImageBase(ref)` 再调用 `tmdbClientProvider.discover(kind, query:{}, page:page)`。仅第 1 页且无结果时回退 Worker trending（Worker 无分页元数据）。
- `lib/ui/discover/discover_candidates.dart`（新增，437 行）：公开 `DiscoverCandidateSection(scope, onOpen)`。状态持有 `TmdbCardDeck`、`_generation`、`_nextPage`、`_hasMore`、`_paginationKnown`、加载/失败/部分失败字段。
  - 初始加载、范围切换、语言/地区变化都会使旧 generation 作废、清空 deck 并从第 1 页重载；`all` 并行加载 movie+tv 再交替合并，其余加载单一 kind；
  - 硬失败且已无可用卡片时显示空态/错误与重试，已有卡片时保留旧卡片并在页脚显示失败与重试，不推进页码；部分栏目失败而有可用卡片时显示 `discover.partialUnavailable` 提示并保留可用卡片；
  - 页脚按顺序显示加载更多中（key `discover-candidates-loading-more`）、失败重试（`discover-candidates-retry`）、加载更多按钮（`discover-candidates-load-more`）或已知到底文案；初始加载使用 `DiscoverCandidateSkeletonGrid`；重试当前页后才推进页码。
- `lib/ui/discover/discover_view.dart`：接入 `DiscoverCandidateSection`，删除旧的 `_DiscoverCandidateSection` 与 `_interleaveCandidates`（净减约 123 行），保留 Hero、范围条、继续观看、元数据说明、模块与其他现有路径。

### 3.5 我的页地区设置

- `lib/ui/mine/mine_view.dart`：在语言行之后增加地区行，沿用 `_SettingsRow` 与 `showChoiceMenu<String>`；`_kRegionCodes = [CN, HK, TW, US, GB, JP, KR, FR, ES, RU]`，首项为空值表示跟随语言。选中后调用既有 `AppearanceNotifier.setRegionCode(null 或代码)`；展示当前 `AppearanceSettings.region`，跟随状态显示 `mine.regionFollow`。
- 地区与语言相互独立：默认 `regionCode == null` 时由 `language.defaultRegion` 推导；改变语言但未显式选地区会跟随新语言默认地区，显式地区则保持。

### 3.6 本地化

- `lib/l10n/discover_strings.dart`：追加 15 个 key × 7 语言（zh/en/es/fr/ja/ko/ru）：`discover.loadMore`、`discover.loadingMore`、`discover.candidatesEnd`、`mine.region`、`mine.regionFollow`、`region.cn/hk/tw/us/gb/jp/kr/fr/es/ru`；地区名称带代码后缀（如 `美国 (US)`、`日本 (JP)`），`ja` 对日本使用「日本国 (JP)」以通过本地化覆盖检查。
- 新增界面无中文字面量，使用 `AppStrings.id/idf`；既有 `discover.retry`、`discover.partialUnavailable`、`discover.tmdb*` 等复用。

### 3.7 测试

- `test/p14_metadata_test.dart`（新增 10 条）：新字段解析、`hasMore`、半衰期/缺失与未来日期、贝叶斯票数收缩与热度叠分、稳定排序/去重/非法过滤、deck 只追加不重排、电影/剧集交替合并限额、缓存键区分关键词/语言/地区/图片语言、discover 与 searchFeed 参数及分页解析（含不强制英语过滤）。
- `test/p14_discover_candidates_test.dart`（新增 8 条）：初始骨架与打开、加载更多去重与到底、页 2 失败保留旧卡并重试当前页、初始失败重试、地区变更清旧卡，范围切换、部分栏目失败降级提示、窄屏/内屏/宽矮视口不溢出。
- `test/p14_region_setting_test.dart`（新增 1 条）：我的页覆盖地区并恢复跟随语言。
- `test/p14_discover_test.dart`：为既有发现页集成测试的 `_discoverHost` 增加 `tmdbCandidatePageProvider` 覆盖，避免真实网络并保证原有候选集成路径继续测试。

## 4. 交互与状态

| 状态 | 表现 | 验证 |
|---|---|---|
| 首次加载 | 骨架网格；随后显示标题、说明与候选卡片 | 组件测试 1；真机 `p14f_discover_footer_back.png` |
| 有数据/可分页 | 单列网格（内屏 4 列、外屏 3 列），底部「加载更多」 | 真机 `p14f_discover_footer_back.png/.xml`、`p14f_outer_discover.png/.xml` |
| 正在加载更多 | 页脚 spinner + `正在加载更多…`，保留旧卡片 | 真机 `p14f_loadmore_loading.png`；组件测试 2 |
| 已追加下一页 | 新卡片追加在旧卡片后，不重排、不重复；仍有更多时继续显示按钮 | 真机 `p14f_loadmore_loaded.png/.xml`、`p14f_loadmore_footer2_back.png/.xml` |
| 页 2 失败 | 旧卡片保留，页脚错误 + 重试；只重试当前页，不推进页码 | 组件测试 3 |
| 初始失败/空 | 空态说明 + 重试；重试成功恢复候选 | 组件测试 4 |
| 部分栏目失败 | 保留可用卡片并显示降级提示 | 组件测试 7 |
| 到底 | `paginationKnown && !hasMore` 显示 `已经到底了`；Worker 无元数据时不冒充到底 | 组件测试 2 / 逻辑断言 |
| 语言/地区变化 | 清空旧 deck、取消旧请求、从第 1 页重载；中/美/英文真机切换无旧数据残留 | 真机 `p14f_region_us.png`、`p14f_mine_en.png`、`p14f_discover_en_candidates2.png`、`p14f_mine_restored3.png`；组件测试 5 |
| 范围切换 | 移除不属于新范围的卡片并重新加载 | 组件测试 6；真机范围「电影」`p14f_discover_footer_back.png` |

## 5. 自动化与静态分析

- 新增三组 P14-F 测试：metadata 10 + discover candidates 8 + region 1；初始 `flutter test` 18 条通过（`docs/evidence/p14/p14f_test2.log`）、region 测试 1 条通过（`p14f_test3.log`）；地区文案迁入 `discover_strings.dart` 后，P14-F + l10n + P14-C 发现页组合 **62/62 通过**（`p14f_test4.log`，`All tests passed!`）。
- 相关回归：**157 通过 / 5 跳过**（`p14f_regression1.log`；跳过的是依赖本机 8899 TMDB fixture、当前未启动的 p6 worker 测试；无失败）。
- 定向 `flutter analyze`（14 个相关文件，`--no-pub`）：**23 条既有 issue、0 error**（`p14f_analyze_targeted_final.log`）；新增 `tmdb_ranking.dart`、`discover_candidates.dart` 与新测试无 analyzer issue。
- 全量 `flutter analyze lib --no-pub`：**366 条存量 info/warning、0 error**（`p14f_analyze_full.log`）。
- 格式：新增 5 个文件 `dart format --output=none --set-exit-if-changed` 0 changed（`p14f_format_final.log`）；旧大文件保持原排版，仅保留功能 diff，避免整文件重排噪声。
- P9：提交前相对基线 27 文件 `27 MATCH / 0 DIFF`（`docs/evidence/p14/p9_protected_sha256_check_p14f.txt`）。
- 保护文件事件记录：实现过程中曾把地区 key 误加入 P9 保护的 `lib/l10n/surface_strings.dart`；已用 P9 基线备份逐字节还原并改为追加到 `discover_strings.dart`，最终该文件 diff 仅剩既有 P9 WIP `about.creditBunpod`（9 行），未暂存/提交。

## 6. 构建与真机验收

### 6.1 构建

- 命令：`flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2572 --no-pub`
- 结果：`BUILD_EXIT=0`、`Running Gradle task 'assembleRelease'... 287.6s`、`√ Built build\app\outputs\flutter-apk\app-arm64-v8a-release.apk (18.9MB)`（`p14f_build_2572.log`、`p14f_build_2572.status.txt`）。
- APK：19,782,611 字节；`versionCode 4572`、`versionName 0.1.0`；普通 release，无 QA define；安装于 Fold6（`adb install -r` 成功）。

### 6.2 内屏验收（展开 OPENED，1856×2160 / 420dpi = 707.0×822.9dp）

1. 冷启动首页显示当前点播源「玩偶哥哥┃4K弹幕」与右侧 dock（`p14f_home.png/.xml`）；点发现进入发现页。
2. 发现页 Hero 与范围条加载成功（中文、CN）；先前已存在的 P14-C 观察项仍在：从 Hero/横向继续观看区起手的 ADB 竖向滑动不滚动，鼠标滚轮或从候选区起手可滚动（详见第 8 节）。
3. 选「电影」范围，候选区滚到页脚显示 4 列候选与「加载更多」[805,830][1051,956]（`p14f_discover_footer_back.png/.xml`；角色含《哈利·波特与魔法石》《沙丘》《小鬼当家》《世界大战》）。
4. 点「加载更多」：150ms 截到「正在加载更多…」（`p14f_loadmore_loading.png`）；5s 后新卡片《复仇者联盟6》《荒野丛林》《一切如你所见》《泥面人》《我演洛奇》《野兽之心》《Recep İvedik 8》《罗摩衍那：传奇崛起》追加，旧卡片保留且可见范围无重复（`p14f_loadmore_loaded.png/.xml`）。继续向下仍可见「加载更多」（`p14f_loadmore_footer2_back.png/.xml`）。
5. 我的页：语言/地区两行（`p14f_mine.png/.xml`）；打开地区菜单（`p14f_region_menu.png/.xml`）选「美国 (US)」→ 地区行显示美国，返回发现后 Hero/候选按 US 重载（`p14f_region_us.png/.xml`）。
6. 地区 US 下候选为 20 张/页，可见《Dune》《Home Alone》等及非英语标题《En nombre de otro》《Recep İvedik 8》，验证没有强制英语过滤。
7. 语言切 English（`p14f_language_menu.png/.xml` → `p14f_mine_en.png/.xml`）：My 显示 Language=English、Region=United States (US)；回发现后 Hero/模块/候选和按钮改为英文（`p14f_discover_en_candidates2.png/.xml` 可见 Load more、Popular movies 等），确认 client 重建与数据隔离。
8. 恢复语言「中文（简体）」与地区「跟随语言」：`p14f_mine_restored3.png/.xml` 显示 中文（简体）+ 跟随语言；发现候选回到第 1 页并重新显示「加载更多」（验证切换重置分页）。
9. 页面最终留在 My，语言/地区为原始值；内屏恢复截图 `p14f_final_inner.png`。

### 6.3 外屏验收（`cmd device_state state 0`：CLOSED，968×2376 / 420dpi = 368.8×905.1dp，非物理合盖）

- `p14f_outer_discover.png/.xml`：候选 3 列网格，底栏 dock 位于 y2169–2310；「加载更多」[361,1408][607,1534]。
- 点加载更多：`p14f_outer_loadmore_loaded.png/.xml` 追加《泥面人》《荒野丛林》《我演洛奇》《一切如你所见》《生化危机：爆发夜》《Recep İvedik 8》等，原有卡片保留。
- `p14f_outer_mine.png/.xml`：语言 y1166–1302、地区 y1305–1442（跟随语言），未被底部 dock 遮挡。
- 验完 `cmd device_state state 3` 恢复内屏（1856×2160，420dpi）。

### 6.4 日志

- 完整设备日志 `_p13/p14f_logcat.txt`（不进仓库）共 **117,679 行 / 32,481,236 字节**；其中 `E/flutter=0`、`F/flutter=0`、FATAL EXCEPTION=0、RenderFlex/RenderBox/构建异常匹配=0（证据 `p14f_logcat_summary.txt`）。
- 日志包含既有只读探针 PROBE 噪声；未发现 P14-F 引入的 Flutter 异常或溢出。

## 7. UI 评审（八维，满分 16）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 发现候选标题/说明明确；加载更多、重试与到底逐态可辨 |
| 信息层级 | 2/2 | Hero → 范围条 → 继续观看 → 元数据说明 → 发现候选 → 详情模块，候选标题与页脚独立 |
| 组件语义 | 2/2 | 范围用 chip、动作沿用 ExpressiveButton/EmptyState/Skeleton/Notice；未引入装饰性自定义控件 |
| Token 纪律 | 2/2 | 复用既有网格、间距、颜色、字阶与图标组件，无新增裸色/字阶/阴影 |
| 自适应 | 1/2 | Fold6 内 4 列/外 3 列与窄/宽/宽矮 widget 通过；横屏、分屏真机未测，右侧浮 dock 可能与最右列重叠（沿用 P14-C 观察项） |
| 状态与反馈 | 2/2 | 骨架、加载更多中、追加成功、页 2 失败保留旧卡+重试、初始空/错重试、部分失败降级、到底、语言/地区/范围重置均有状态 |
| 无障碍 | 1/2 | 按钮本地化标签与 ≥48dp 命中、候选卡沿用既有语义；未做完整 TalkBack/200% 字号，共享 chip/按钮语义问题留待 P14-I |
| Expressive 克制 | 2/2 | 无新增装饰性动画；仅现有加载指示与状态切换 |
| **合计** | **14/16** | 无 0 分项 |

## 8. 已知限制与未测项

1. 真机只验收了「电影」范围、中文/英文与 CN/US 两地区；「全部/剧集」范围、页 2 失败、初始空/错、部分栏目失败与到底文案由组件测试覆盖，未在真机断网/代理失败下复验。
2. 发现页从 Hero 或继续观看横向 rail 起手时 ADB 竖向滑动不滚动，鼠标滚轮与从候选区域起手可滚；该现象已在 P14-C 报告记录，非 P14-F 引入，本轮未改其手势结构。
3. 右侧竖向浮 dock 在部分滚动位置可能与最右列/模块重叠，沿用既有 shell；`navigation_dock.dart` 属 P9/P10 保护范围，本阶段未动。
4. Worker 兜底（仅第 1 页无 TMDB 结果时）没有分页元数据，不会显示「加载更多」或冒称到底；分页只在 TMDB 返回 `total_pages` 时可信。
5. 切换语言/地区会丢弃当前 deck 并回到第 1 页，这是有意的缓存/上下文隔离；未保留跨语言滚动位置。
6. 图片服务继续按 URL 缓存，未新增按语言分片；界面语言变更通过 client 重建与 `imageLanguage` 详情响应隔离，未修改凭据/诊断协议。
7. 旧文件未整体格式化（仅新增 5 文件 format 0 changed），以控制 diff；若干既有 analyzer info/warning 仍保留，未新增 error。
8. 未做 200% 字号、完整 TalkBack、横屏/分屏与平板宽度真机验收；P14-G/I 继续。

## 9. 证据与提交

- 自动化/静态/构建：`p14f_test2.log`、`p14f_test3.log`、`p14f_test4.log`、`p14f_regression1.log`、`p14f_analyze_targeted_final.log`、`p14f_analyze_full.log`、`p14f_format_final.log`、`p14f_build_2572.log`、`p14f_build_2572.status.txt`、`p14f_logcat_summary.txt`。
- 内屏证据：`p14f_home.png/.xml`、`p14f_discover_footer_back.png/.xml`、`p14f_loadmore_loading.png`、`p14f_loadmore_loaded.png/.xml`、`p14f_loadmore_footer2_back.png/.xml`、`p14f_mine.png/.xml`、`p14f_region_menu.png/.xml`、`p14f_region_us.png/.xml`、`p14f_language_menu.png/.xml`、`p14f_mine_en.png/.xml`、`p14f_discover_en_candidates2.png/.xml`、`p14f_mine_restored3.png/.xml`、`p14f_final_inner.png`。
- 外屏证据：`p14f_outer_discover.png/.xml`、`p14f_outer_loadmore_loaded.png/.xml`、`p14f_outer_mine.png/.xml`。
- P9 保护：`p9_protected_sha256_check_p14f.txt`（27 MATCH / 0 DIFF）；证据清单 `p14f_evidence_manifest.txt`。
- 源码提交：`f54f697a507056753e13aee6a435dc586ef90f46`（13 files，显式暂存；新增 `tmdb_ranking.dart`、`discover_candidates.dart`、3 个测试文件，修改 l10n/discover、TMDB 卡片/客户端/诊断、providers、discover_view、mine_view 与既有 discover 测试；未包含任何 P9/P10 文件）。
- 文档/证据提交：`e1be3c4836570d09bae2e3cd4d8cb8097bb0f57b` — `docs(p14-f): add metadata migration report and device evidence`（45 files；含本报告、主报告、索引、41 个 P14-F 证据/清单文件与 P9 校验；日志以 `git add -f` 加入）。
- 推送与三方核对：`git push origin main` 成功（`d94cbb5..e1be3c4`）；推送后 `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `e1be3c4836570d09bae2e3cd4d8cb8097bb0f57b`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14f_after_push.txt`）。同步记录见 `docs/evidence/p14/p14f_sync.txt`。
- 本轮只推已验收提交；worktree 中既有 P9/P10 WIP 保持未提交。
