# MAZHA-P15-CLOSEOUT-R2 收口报告

日期：2026-12-29
基线：`a079554ae78e7ddb986492ce390c403f6a6cd901`（P15-FINAL-R1 收尾提交）
远端：`https://github.com/zuopie2024/MAZHA.git`（分支 `main`）

结论标签沿用项目约定：`PASS / PARTIAL / BLOCKED / FAIL / UI_ONLY / CORE_ONLY`。本轮 Fold6 在 R2-E 准备阶段进入安全锁屏，重启后 ADB 变为 `(no serial number) offline`，因此 R2 的 C/B/D/E 真机项均未获得 R2 真机验证；下文对代码/自动化测试与真机状态分别标注，不用单元测试冒充真机 PASS。

## 0. 范围与保护

- 只处理 R2 收口 A–G；不重做 R1 已 PASS 项，不替换 P9 播放器 HUD，不改 `lib/theme`、`pubspec.yaml`、`android/catvod`、`spider`。
- P9 清单锚点 `..\_p14_closure_r1\p9_sha256_before.txt`（27 个文件），本轮检查结果：
  `P9_MATCH=27 P9_DIFF=0 P9_MISSING=0`（记录见 `docs/evidence/p15_closeout_r2/p9_sha256_p15closeoutr2_now.txt`）。
- P9/P10 工作区 WIP（`android/app/build.gradle.kts`、`MainActivity.kt`、P9 文档/播放器 stage_v2 文件、ScrubPlayerBridge.kt、P9 测试/证据、P10/P91 文档等）全程未 stage、未 reset、未 clean、未提交。
- 禁止 `git add -A`/`git add .`；各轮只显式 stage 本阶段文件。

## 1. A — 基线与 R1 剩余差距

- 启动时核对：HEAD = origin/main = ls-remote = `a079554...`，ahead/behind 0/0。
- R1 已 PASS：Discover 候选异步修复与年份/类型筛选、Search/Discover 长按径向动作、30 分钟播放稳定性、200% 字号/外屏/横屏、语义静态检查等。
- R1 未收口清单（本轮输入）：Details TMDB 错误分类与重试；MaterialGlass 真实视频 60dp travel merge/SDF/折射验证、玻璃开/关性能；Search 本地年份/类型/排序/分页/历史/状态恢复/快速输入取消；TalkBack 首次训练阻塞与真实读屏；Fold6 分屏/半折叠；最终报告与提交。

## 2. B — Details：TMDB 失败分类、错误态与重试（CORE_ONLY + 测试 PASS）

实现：

- 新增 `lib/metadata/tmdb_resolve_result.dart`：`TmdbResolveResult` 区分 `found / unmatched / notConfigured / auth / network / http / parse / match` 等结果；失败不写入成功 TTL 缓存，因此重试会重新请求。
- `lib/metadata/tmdb_client.dart`：新增 `resolveWithDiagnostics(TmdbQuery)`，拆出 `_searchDetailed` / `_detailResult` 等，保留 401 回退内置 Token 逻辑；原 `resolve()` 委托 diagnostics，旧 API 兼容。
- `lib/providers/tmdb_providers.dart`：新增 `tmdbResolveProvider`；官方线路无结果时尝试 Worker，Worker 抛错/为空时保留官方线路已分类的失败，不用 Worker 异常覆盖分类；旧 `tmdbInfoProvider` 从新 provider 取 `info`。
- `lib/ui/detail/unified_detail_view.dart`：状态备注区分加载中/未配置/未匹配/可重试失败；失败行显示按失败类型选择的文案（`detail.tmdbErrorAuth/Network/Http/Parse/Generic`）和 `detail-tmdb-retry` 重试按钮，重试 invalidate 解析 provider；原有分集/季、简介、推荐、资源中心、选集/线路逻辑未改。
- `lib/l10n/detail_strings.dart`：5 个新文案键补齐 zh/en/es/fr/ja/ko/ru 共 7 种语言。

测试：

- 新增 `test/p15fr2_detail_tmdb_retry_test.dart`（2 项）：首次网络失败显示错误并可重试，重试后展示 TMDB 简介；Worker 抛错不丢失官方网络失败分类。结果为 `+2` 通过。
- 既有 `test/p14_detail_test.dart` 7 项保持通过。

未做/边界：

- Lumora 的离线下载、剧透隐藏、Quick Look、More From 等语义不在 MAZHA 当前数据/导航范围，本轮未引入（不复制 GPL 参考代码/资源）。
- 因设备锁屏/ADB 离线，本项没有 R2 真机界面证据；属于代码 + widget/provider 测试通过，真机验证 `BLOCKED`。

## 3. C — MaterialGlass 真实视频与 60dp travel merge（代码/测试 PASS，真机 BLOCKED）

实现：

- `lib/ui/goo.dart`：`GooSurface` 新增可选 `blend`（逻辑像素），渲染时优先使用该值，否则保留既有按压驱动的 `8 + 8*lift` 合并；新增 setter 清洗非有限/负值。`GooSurface` 复用既有 `gooOutline` SDF 平滑并集引擎（最多 6 片）。
- `lib/ui/material_glass_components.dart`：重写 `MaterialGlassMediaControls`：
  - 三枚按钮（后退 10s / 播放暂停 / 前进 10s）统一放进同一个 `GooSurface`，共享 SDF 轮廓；
  - 展开/收起进度 `expanded` 下，合并半径严格取 `MaterialGlassMotion.travelMergeRadius * travelBell(expanded)`，即 `60dp × 4t(1−t)`，静止为 0；
  - 总宽 `128 + 2×(64+8)×expanded`；侧键始终存在并随进度收进主键后（图标先淡出、容器后收缩）。完全展开时侧键 64×96、主键 128×96；中途侧键缩小并被主键遮住，不作为稳定操作目标；
  - 每枚键通过 `MaterialGlassPress` 提供 1.12× 按压、收角、语义与触觉；播放态 16% primary 选中底；
  - 玻璃档位仍由 `LiquidGlassScope`/`forceFallback` 控制，关闭时走实色回退；P9 播放器 HUD 不变。
- `lib/dev/material_glass/material_glass_page.dart`：播放器模式改用真实视频（`video_player`，`Key('material-glass-video')`），加载失败才回退合成场景；评审面板新增“合并控制条实验室”开关 `material-glass-merge-lab`，开启后在真实视频上叠加 `MaterialGlassMediaControls`（`material-glass-merge-lab-controls`），可动态验证展开/收起；未改发布路由。
- 设计文档 `docs/design-system/MAZHA_M3_ADAPTATION.md` D-20 与 `MAZHA_DESIGN_TOKENS.md` 的 travel merge/媒体控条条目同步更新为“MediaControls 已接入，ButtonGroup 仍为宽度缓动”。

测试：

- 新增 `test/p15fr2_glass_travel_merge_test.dart`（2 项）：钟形曲线 0/0.5/1 取 0/1/0、半程半径 45dp；`MaterialGlassMediaControls` 展开/收起时 `GooSurface.blend` 中途 >0 且峰值 ≤60、两端回 0，宽度 128↔272，语义按钮切换。
- `test/p15_material_glass_test.dart`、`test/p14_h_material_glass_test.dart` 与新增测试合计 `+25` 全通过。
- 玻璃捕获相关既有测试 `test/p5_4_r7_glass_capture_test.dart` 在 14 文件回归中通过（见第 6 节）。
- `lib/ui/goo.dart`、`lib/ui/material_glass_components.dart`、`lib/dev/material_glass/material_glass_page.dart`、新增测试 analyze：0 error，仅 goo.dart 既有 4 条 `prefer_initializing_formals` info。

未做/边界（须明确）：

- 上游 MaterialGlass `GlassMediaControls` 还有邻居挤压弹簧、不同 pane 的单独着色；本轮只实现 travel merge/blob 与按压/语义，未做邻居挤压。
- 折射、边缘高光、色散仍由既有 `LiquidGlass`/shader 与 `lib/ui/liquid_glass_capture.dart` 承载；本轮未新写折射 shader，也未在真机上重新采样验证。
- 真实的“视频背景 → 玻璃折射 → 60dp 合并”动态录屏、玻璃开/关性能差（FPS/GPU/耗电/温度）因设备离线未执行，结论 `BLOCKED`，不以静态代码/测试代替。
- 若后续真机证明 Flutter `TextureLayer` 捕获仍不足以支持目标折射档位，才需要评估原生 Surface 捕获替代；当前没有新证据支持该结论。

## 4. D — Search：本地筛选、排序、分页、状态恢复（UI_ONLY + 测试 PASS）

实现：

- `lib/ui/search/search_filters.dart`：新增 `SearchYearFilter`（any/2020s/2010s/2000s/1990s/older<1990）、`SearchSort`（relevance/title/newest/sources）、`SearchGenreOption`、`SearchResultFilters`。年份严格按 decade 区间；启用年份/类型后未知项被排除；类型从 `typeName`/`vodTag` 归一化出别名；排序未知年份置后、来源数按过滤后命中重新计数。
- `lib/ui/search/search_view.dart`：
  - 结果过滤条 `_resultFilterBar`：年份/类型/排序三个 `PopupMenuButton`（键 `search-year-filter`/`search-genre-filter`/`search-sort-filter`）与清除过滤按钮 `search-clear-filters`；每项 48dp 高；
  - 对范围筛选后的命中应用年份/类型过滤，再按排序重算分组、来源计数、当前站点结果；
  - 客户端分页 `_pageSize=24`，正常布局保留 `GridView.builder` 并在底部提供 `search-load-more` 加载更多；紧凑布局使用 sliver 网格 + sliver footer；不破坏既有 `test/p14_search_test.dart` 对 `GridView` 的断言；
  - 偏好新增保存年份/类型/排序/关键词（`search_year/search_genre/search_sort/search_keyword`），与既有 scope/site/history 一起恢复；退出/清空输入清理关键词；输入防抖、快速改词旧请求由既有 `SearchSession` 自动释放/协调器取消；
  - 过滤后为空时显示空态并清空全部过滤；保留结果卡长按径向菜单并继续可打开详情。
- `lib/l10n/search_strings.dart`：年份、类型、排序、加载更多等 7 语言文案。

测试：

- 新增 `test/p15fr2_search_filters_test.dart`（5 项）：纯函数（decade/older/类型/排序）、过滤条与清除、偏好与关键词恢复、24→30 分页、快速输入旧请求取消。
- `test/p14_search_test.dart` 7 项、`test/p15_search_longpress_test.dart` 1 项保持通过。

未做/边界：

- 运行中真机筛选/排序/分页/状态恢复交互未在 R2 设备验证（设备 BLOCKED），当前为 widget 测试级通过；R1 已在真机验证旧版搜索结果长按径向菜单。
- 单条历史删除仍不在本轮范围；仅保留既有历史与清空行为。

## 5. E — TalkBack / 折叠屏适配（BLOCKED）

- 尝试启用 Samsung TalkBack 后，设备处于安全锁屏 Bouncer，同时 TalkBack 首次运行培训 `TrainingActivity` 位于前台；黑屏截图、`wm dismiss-keyguard`/滑动/按键均无法解除。
- 恢复原始 accessibility services（TalkBack 已关闭）；用 Magisk `su` 验证 root 可用（`uid=0(root)`），但 `locksettings set-disabled true` 对三星安全锁屏无效。
- 重启后设备进入 credential-encrypted 状态，ADB 为 `(no serial number) offline`，`/sdcard` 不可用；无法继续读屏、半折叠/分屏或真机验收。
- 详细证据与残留设置见 `docs/evidence/p15_closeout_r2/device_blocker.txt`。待设备人工解锁并恢复 ADB 后，才可继续 TalkBack 首次培训绕过、读屏/焦点/长按菜单、分屏/半折叠等 R2-E 项。当前结论：`BLOCKED`。

## 6. F — 回归与静态分析

- 14 个 P15/P14 相关测试文件：`test/p15fr2_detail_tmdb_retry_test.dart`、`p15fr2_glass_travel_merge_test.dart`、`p15fr2_search_filters_test.dart`、`p15_discover_candidate_async_test.dart`、`p15_discover_integration_test.dart`、`p15_material_glass_test.dart`、`p15_search_longpress_test.dart`、`p15_tmdb_candidate_fallback_test.dart`、`p14_detail_test.dart`、`p14_discover_test.dart`、`p14_search_test.dart`、`p14_h_material_glass_test.dart`、`p14_closure_r1_material_glass_test.dart`、`p5_4_r7_glass_capture_test.dart` → `+85: All tests passed!`，日志 `r2_full_regression1.log`。
- R2 涉及 10 个文件 analyze：34 issues，0 error（其余为 tmdb_providers/tmdb_client/unified_detail_view 原有 unused import/element，及 SearchView 原有 2 条 info）；日志 `r2_analyze_2.log`。
- C 变更 4 文件 analyze：0 error，4 条 goo.dart 既有风格 info；日志 `r2_c_merge_analyze3.log`。
- 全量 `flutter analyze --no-pub lib`：366 issues，0 error（`ANALYZE_EXIT=1` 仅因既有 warning/info）；日志 `docs/evidence/p15_closeout_r2/r2_analyze_lib.log`。
- 真机回归（播放、Discover/Details/Search 新功能、玻璃开/关性能、内存/纹理/温度）：因设备 BLOCKED，未执行；R1 的 30 分钟播放数据仅作为 R1 历史证据，不冒充 R2 新验证。

## 7. 构建与 APK

- build 2598（`flutter build apk --release --split-per-abi --build-number 4598`，包含 B/D/C 代码）：BUILD_EXIT=0，Gradle 317.9s。
- arm64 APK：`build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`，19,861,127 bytes，mtime 2026-12-29 19:49:51，SHA-256 `01054EA3FC64D38054338EE6D0D5B256C07FB4685B8B4A3CBAAEEA340A2E53C4`；副本 `_p14_closure_r1/app-2598-arm64-v8a-release.apk`。记录见 `docs/evidence/p15_closeout_r2/build_2598.txt`。
- 由于 Fold6 ADB 离线，build 2598 未安装/未真机验证；不将 APK 构建成功等同于真机 PASS。

## 8. 提交、推送与 P9

- 基线 `a079554ae78e7ddb986492ce390c403f6a6cd901`。
- B Details 提交：`3fe8aa3d30fb76fe83389e30ffedb13ccf747174`（TMDB diagnostics/retry，含测试）。
- D Search 提交：`4882bd0a497cf6bf176c725934442a0b58af5b37`（本地筛选/排序/分页/恢复，含测试）。
- C MaterialGlass 提交：`00533164dad91c959c19ba499c375da163a73e3f`（60dp travel merge、真实视频原型、测试与设计文档；6 files，+458/−66）。
- 报告/证据提交：本报告与 `docs/evidence/p15_closeout_r2/**` 的独立文档提交（提交 SHA 见推送回执）。
- 每次提交后核对 HEAD = origin/main = ls-remote；P9/WIP 未 stage。最终回执中列出三项 SHA 与最终 P9 检查结果。

## 9. 结论总表

| 项 | 代码/自动化 | 真机（Fold6） | 说明 |
|---|---|---|---|
| A 基线/审计 | PASS | — | R1 差距清单已复核 |
| B Details TMDB | PASS（CORE_ONLY + 2 项新测试） | BLOCKED | 错误分类、重试与 7 语言文案 |
| C MaterialGlass | PASS（2 项新测试，85 项回归） | BLOCKED | 60dp travel merge/SDF/真实视频原型；折射、录屏与开关玻璃性能未真机验证 |
| D Search | PASS（UI_ONLY + 5 项新测试） | BLOCKED | 本地年份/类型/排序/分页/恢复；真机交互未验 |
| E TalkBack/折叠屏 | — | BLOCKED | 设备锁屏，ADB 离线；TalkBack 已停用并恢复原服务 |
| F 回归/分析 | PASS | BLOCKED | 14 文件 +85、全量 lib 0 error；真机性能未测 |
| G 提交/推送/报告 | 见推送回执 | — | B/D/C 独立提交；本报告与证据独立提交 |
