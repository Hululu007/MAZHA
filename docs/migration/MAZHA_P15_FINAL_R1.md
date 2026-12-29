# MAZHA P15-FINAL-R1 — MaterialGlass 视频玻璃审查与 Lumora 三页面差距修复

日期：2026-12-29
任务：在 P15 已完成交付（HEAD `5cccbd7c7507a424d2910502455e44f1a97e3e43`）基础上，完整审查 MaterialGlass 的视频/玻璃层实现与 Lumora Discover / Details / Search 差距；实际修复发现的问题并在 Fold6 真机验收；保留 P9 保护文件与既有 WIP。
实施提交：`95eaabd55fe470def0e6b5b4507b104a62000107`（`fix(p15-final-r1): repair Discover candidates, filters and search radial actions`）
验收 APK：build 2596（versionCode 4596），SHA-256 `22325BDEBCDF23E6BCAFB64749B01D752C68CB950E86FBBFBD65EC2D19D3143A`

## 0. 结论摘要

| 项目 | 状态 | 说明 |
|---|---|---|
| MaterialGlass 视频/玻璃层审查 | PASS | 源码、既有 P5.4 捕获测试与运行路径均已核对；确认 Flutter `VideoPlayer` 纹理可被折射捕获，非原生 SurfaceView；差异与限制见 §1 |
| Lumora 三页面完整审查 | PASS | Discover / Details / Search 结构、状态、交互、动效、玻璃层次、自适应与缺口逐项登记，见 §2 |
| 实际修复 | PASS | 发现年份/类型筛选、TMDB 候选筛选错误修复、Search 结果长按径向菜单、候选回退错误分类修复；见 §3 |
| 自动化测试 | PASS | 新增/定向 3 文件 11 条通过；9 文件回归 67 条通过；Glass/视频捕获 3 文件 24 条通过（`test_summary.txt`） |
| 静态分析 | PASS | 3 个改动文件仅 2 条既有 unused-import warning、0 error；全 `lib` analyze 365 条既有 info/warning，`ERROR_COUNT=0`（`p15fr1_analyze_lib.log`） |
| 构建 | PASS | release arm64 build 2596 成功；APK 19,825,371 bytes（`build_2596.txt`） |
| Fold6 真机（内屏） | PASS | Discover 2024+科幻 筛选结果全部为 2024/TMDB 卡片；Search「dune」真实结果；长按径向菜单；点详情进入统一详情页；真实 B 站视频播放 |
| 30 分钟稳定播放 | PASS（功能/稳定性） | 31 点采样完成，应用全程前台并持续有视频画面；PSS 峰值 694,517 KB、末值 679,622 KB，温度 31.0–31.9°C；合成帧节奏见 §5，未作为解码 FPS/GPU 性能结论 |
| 无障碍 / 自适应补充验收 | PARTIAL | 200% 字号、减少动效下功能、外屏、横屏与静态语义树有真机证据；分屏、半折叠物理几何、TalkBack 朗读/手势为 BLOCKED（见 §6） |
| 整体交付 | PARTIAL | 核心修复、验证与 30 分钟稳定播放已完成；仍存在不属 P15-FINAL-R1 修复范围的差距（详情 TMDB 错误重试、Search 本地年/类型筛选与排序、玻璃合并弹簧未接入等），以及 §6 的 BLOCKED 项，已在 §2/§6/§7 如实登记 |

## 1. MaterialGlass 视频效果与玻璃层审查

### 1.1 参考实现（`..\_refs\MaterialGlass`，MIT）

- Compose + AGSL：`GlassScope` 捕获内容层后由 `RenderEffect` 着色器折射；`GlassShader.kt` 用 8 个 shape 的 SDF 平滑合并、bevel 高度场、法线与 Fresnel；玻璃组最多 8 个 shape。
- `MediaPlayerScene.kt` 使用 `ContentFrame(surfaceType=SURFACE_TYPE_TEXTURE_VIEW)`，把 ExoPlayer 视频作为可采样纹理放进 `GlassScope`；视频内容扩展到状态栏下，HUD 玻璃模糊覆盖。未使用 SurfaceView，因为独立 Surface 层不能被捕获。
- 媒体控制条参数：高 96、侧键 64、主键 128、间距 8；暂停侧键收在播放键后，播放展开；按压 1.12× + 按高度收角；travel 期间 side/merge 等完整弹簧协议。HUD 另设 `blurRadius=1.dp`。

### 1.2 MAZHA 现状

| 层 | 事实 | 结论 |
|---|---|---|
| 视频渲染 | `lib/ui/player/widgets/player_video_surface.dart` 使用 Flutter `VideoPlayer`（TextureLayer），非原生 SurfaceView | 可被 Flutter 画面捕获路径采样；不具备原生 SurfaceView 低延迟路径 |
| 玻璃捕获 | `lib/ui/liquid_glass_capture.dart` 通过 `SceneBuilder.addTexture(textureId, ...)` + `Scene.toImageSync` 把 TextureLayer 栅格化为 `ui.Image`，按 pass 缓存 `_textureImages` 并在 publish 后释放 | 代码层与既有测试 `p5_4_r7_glass_capture_test.dart` 证明真实视频纹理可采样；`MAZHA_GLASS_TRACE=true` 才输出捕获日志，R1 未以该开关重建 |
| HUD | P9 播放器 HUD 沿用既有 `PlayerHudSurface` 架构；`MaterialGlass` 负责 tinted `LiquidGlass`/实色回退；`MaterialGlassMediaControls` 是独立组件，**未替换** P9 生产 HUD | 保住 P9 27 文件与既有交互；并非上游 MediaControls 逐行移植 |
| 按压 | `MaterialGlassMotion`：1.12×、高度收角插值、释放阈值 0.75；`MaterialGlassPressSurface` 最小 48dp 命中区、语义/焦点/减少动效 | 已实现且有组件测试；真机 FAB/径向/搜索栏/详情按钮可用 |
| 合并 | `travelMergeRadius=60` 与 `travelBell` 只保留几何常量/测试；生产 `MaterialGlassButtonGroup` 用选中段 +12dp 宽度缓动，无 SDF 平滑合并或完整挤压弹簧 | **实现完整度缺口**，文档已更正为“预留” |
| 媒体控制条 | 96/64/128/8、圆角 24/48、侧键按 `(collapse-.35)/.65` 收起；使用 `TweenAnimationBuilder`，无上游完整弹簧组 | 组件存在、测试覆盖；非 P9 HUD 替换 |
| 玻璃回退 | 全局 `LiquidGlassScope` 关闭或 `forceFallback` → `SurfaceLevel.block` 实色；reduce motion 直接落终态 | 既有 P15 真机 Theme Center 关闭→实色→恢复高质量证据仍适用；R1 未改该路径 |

### 1.3 视频采样结论

- 有代码证据 + 捕获测试证明真实视频纹理可进入折射捕获：R1 重跑 `p5_4_r7_glass_capture_test.dart`（G1–G6）、`p15_material_glass_test.dart`、`p14_closure_r1_material_glass_test.dart` 共 24 条通过（`p15fr1_glass_capture_regression.log`，TEST_EXIT=0）；R1 真机以真实 B 站 VOD 播放截图 `p15fr1_play_start2.png` 及 30 分钟采样结束时 HUD 截图 `p15fr1_play_hud.png`（真实视频 + 玻璃 HUD，11:14 / -01:08 播放态）验证播放与玻璃 HUD 链路正常。
- 这是 Flutter 画面捕获/纹理重放路径，不是原生 SurfaceView，也不等同 AGSL 实时着色性能；不能把 `dumpsys gfxinfo`（Flutter 返回 0 帧）或 SurfaceFlinger 层提交节奏当作 GPU 渲染耗时。
- 既有 P15 2593 证据 `docs/evidence/p15/p15_final_play.png` 与 `p15_final_player1/2.png` 记录了真实视频上的玻璃 HUD 与连续画面变化；R1 代码未改 P9 HUD 与捕获管线。

## 2. Lumora 对 MAZHA 三页面审查矩阵

### 2.1 Discover

已具备：Hero、scope（全部/电影/剧集）、年份/类型筛选（R1 新增并持久化）、继续观看、来源提示、发现候选（TMDB 分页/多类型/加载/重试）、自定义布局、TMDB 模块、豆瓣模块（电影/综艺等）、平台/公司 facet、人物 rail。玻璃仅用于 FAB、搜索栏等固定悬浮层。

缺口与修复：

| 缺口 | 处理 |
|---|---|
| 发现候选在真机显示通用「TMDB 请求异常」，筛选请求失败 | 根因：`tmdbCandidatePageProvider` 为 `FutureProvider.autoDispose.family`，`DiscoverCandidateSection._fetch` 跨真实网络异步等 `ensureTmdbImageBase(ref)` 后 `ref.read(...future)`，provider 被自动释放后 `ref.watch(tmdbClientProvider)` 抛异常，被 catch 成 generic unknown。改为非 autoDispose；filtered 空结果不再误用 unfiltered trending 回退（R1 提交） |
| 缺少年份/类型筛选 | 新增 `TmdbDiscoverYear`/`TmdbDiscoverGenre` 纯映射（含 TMDB movie/tv genre id）、筛选条（`ExpressiveChipGroup`）、请求 query 构建、缓存与 `shared_preferences` 持久化；7 语言 l10n；测试覆盖 query 映射与 UI 选择 |
| 长按径向仅候选/模块卡 | Discover 内联搜索结果候选网格也接入 `_showCandidateActions`；Search 结果卡新增径向菜单（见 §2.3） |
| 剩余差异 | 年份列表固定为 2026–2021 + 更早（2026 是当前年），类型仅动作/喜剧/剧情/科幻/动画五组；无“重置全部”；不属于本轮核心缺口，登记为后续需求 |

### 2.2 Details

已具备（源码 `lib/ui/detail/unified_detail_view.dart`）：英雄图/信息、标题块、来源匹配加载与失败重试、TMDB 匹配加载/未配置/未匹配提示、收藏/提醒/日历等动作组、4 行折叠简介展开、演职员、来源/线路切换、剧集分段/选集网格/排序/50 集分组、资源中心折叠、类型 chips、季列表、推荐（有数据时）、平台/剧照/详细信息、预告片卡片、人物对话框；宽屏双栏与自适应。

审查发现（未改代码）：

- TMDB 详情请求异常未与“未匹配”区分，也无重试按钮（`info.hasError` 落入 `detail.tmdbUnmatched` 提示）；属状态完整性缺口。
- 无离线下载、剧集剧透隐藏、Quick Look、More From 区块（Lumora 参考中的增强能力）；MAZHA 现有下载/离线能力不在 P15 范围，作为范围差异保留。
- 折叠屏分屏/铰链与文案截断真机证据见 §6。

### 2.3 Search

已具备：最近搜索、本原热词、来源选择（active site）、Scope（全部/电影/剧集/动漫/综艺/其他）、聚合结果分组、TVBox 来源与 TMDB 远程来源统一卡片、空/错/重试、标题+年份排序；玻璃输入框。

R1 修复：结果卡长按打开与 Discover 共用的 `showMaterialGlassRadialMenu`，菜单项随卡片条件提供「查看详情」「搜索同名（标题与当前关键词不同才显示）」「重新搜索」；修正 SliverGrid builder context 的 RenderObject 不是 RenderBox 的锚点崩溃（统一安全 RenderBox 判定 + 屏幕中心回退）；widget 测试覆盖。

未实现差距（登记）：本地年份/类型筛选、排序 UI、分页/加载更多、单条历史删除；搜索状态目前把全部分组放在同一 GridView，分组标题+排序在本地完成；Lumora 的本地筛选/排序更丰富。未在本轮增加，避免扩大改动面与重新验收成本。

## 3. 实施与测试

### 3.1 本轮改动（提交 `95eaabd`）

- `lib/metadata/tmdb_discover_filter.dart`（新）：年份/类型枚举、`labelKey`、movie/tv genre id 映射。
- `lib/providers/tmdb_providers.dart`：TMDB feed worker 回退 try/catch；`TmdbCandidatePageRequest` 增加 year/genre/query；候选 provider 非 autoDispose；仅无筛选时空结果回退 trending；real failure 保留。
- `lib/ui/discover/discover_candidates.dart`：接受 year/genre、变化时重置、请求/失效带筛选。
- `lib/ui/discover/discover_explorer.dart`：`DiscoverFilterBar`（两个带标签横向 `ExpressiveChipGroup`），keys `discover-filter-bar`/`discover-year-filter`/`discover-genre-filter`。
- `lib/ui/discover/discover_view.dart`：筛选状态、SharedPreferences 持久化（失败不阻塞）、传入候选区、内联搜索结果长按。
- `lib/ui/search/search_view.dart`：`_showHitActions` 径向菜单、安全锚点、结果卡长按/语义；重新搜索 invalidate。
- `lib/l10n/discover_strings.dart`：筛选 9 个 key × 7 语言。
- 测试：`test/p15_discover_candidate_async_test.dart`（新，延迟 300ms 的 discover 复现 autoDispose 崩溃并验证筛选卡片）、`test/p15_search_longpress_test.dart`（新）、`test/p15_tmdb_candidate_fallback_test.dart`（新）、`test/p15_discover_integration_test.dart`（扩展）。

### 3.2 验证结果

| 项 | 结果 | 证据 |
|---|---|---|
| 定向 3 文件（async/fallback/integration） | +11 All tests passed! | `p15fix_tests2.log` |
| 9 文件 P15/页面回归 | +67 All tests passed! | `p15finalr1_regression1.log` |
| Glass/视频捕获 3 文件回归 | +24 All tests passed!（含 TextureLayer G1–G6、P15 组件、P14-CLOSURE-R1 生产 HUD） | `p15fr1_glass_capture_regression.log`，TEST_EXIT=0 |
| analyze 3 改动文件 | 0 error，2 条既有 unused-import warning | `p15fix_analyze2.log` |
| release 构建 | build 2596，BUILD_EXIT=0，Gradle 279.3s | `build_2596.txt` |
| Fold6 安装 | versionCode=4596 | `build_2596.txt` |

## 4. 真机验收（Fold6，内屏 1856×2160 px = 707.0×822.9 dp，420dpi）

| 场景 | 状态 | 证据 / 结论 |
|---|---|---|
| Discover 筛选条 | PASS | `p15_2596_filters.png`：年份选 2024、类型选 科幻，蓝色选中态 |
| 筛选后候选加载 | PASS | `p15_2596_filtered_clean.png`：TMDB 候选卡全部年份 2024（含 科幻类型电影），无「请求异常」；定位根因修复前复现见 `docs/evidence/p15/p15_2595_*` 历史截图 |
| 未筛选候选回退 | PASS | 过滤为空时走已有 trending 回退；R1 真机未筛选候选加载正常（前序 2595/2596 截图） |
| Search「dune」真实结果 | PASS | `p15_2596_search_results.png`：真实来源分组与封面，无崩溃 |
| Search 结果长按径向 | PASS | `p15_2596_search_longpress.png`：3 项径向菜单；`p15_2596_search_radial_detail.png`：点信息项进入统一详情 |
| 真实视频播放 | PASS | `p15fr1_play_start2.png`：B 站 VOD 全屏真实视频（沙丘解说合集）；播放时长日志见 §5 |

## 5. 30 分钟连续播放稳定性与性能

采样方法：build 2596 上播放 B 站 VOD（真实视频、30 分钟），脚本每 60 秒记录一次（共 31 点）：`dumpsys SurfaceFlinger --latency`（120Hz 层节奏/呈现延迟）、`dumpsys meminfo com.m3catvod`（TOTAL PSS）、`dumpsys battery`（电量/温度）、`dumpsys activity activities`（top activity）、`dumpsys power`（wakefulness）；采样期间不注入其他触摸。CSV：`p15fr1_stability.csv`，元数据 `p15fr1_stability_meta.txt`。

采样于 2026-12-29 18:07:56 开始、18:37:57 收尾（CSV 采样点 18:37:56；起点 18:07:56），31 个点全部成功。31 个点 `topResumedActivity` 均为 `com.m3catvod/.MainActivity`、`mWakefulness=Awake`；结束截图 `p15fr1_stability_end.png` 仍有真实视频画面变化，采样后点击画面得到的 `p15fr1_play_hud.png` 显示玻璃 HUD 与暂停图标（仍处播放态，11:14 / -01:08）。该片为 B 站系列解说合集，可能自动切集/循环；未对切集次数埋点，不报告具体切集次数。

| 指标 | 实测 |
|---|---|
| 采样点数 / 间隔 | 31 点 / 60 秒（30 分钟跨度） |
| 电池 | 99% → 99%（USB 供电，仅作条件记录，不用于续航结论） |
| 温度 | 31.0–31.9°C，平均 31.43°C |
| 内存 TOTAL PSS | 首 661,104 KB、平均 675,431 KB、峰值 694,517 KB、末 679,622 KB；末减首 +18,518 KB |
| SurfaceFlinger 每点帧数 | 126–127 帧，平均 126.65 |
| 每点估算合成帧率 | 29.9–40.5 fps，平均 36.45 fps |
| 呈现延迟（每点均值） | 12.51–13.69 ms，平均 13.20 ms；单点最大 23.51 ms |
| 帧间隔（每点均值） | 24.66–33.39 ms，平均 27.71 ms；单点最大间隔 83.32 ms |
| >33 ms 间隔计数 | 每点 41–93 次，平均 62.42 |

结论：30 分钟连续真实 VOD 播放期间无应用崩溃、无退出前台、无温度上升（31.9→31.0°C），UDP/网络与播放画面持续更新（PASS，功能/稳定性）。PSS 在约第 14–20 个采样点后回到约 680 MB 平台并维持到结束，不据此宣称“无泄漏”也不臆测增长原因。帧节奏数字为 SurfaceFlinger 合成层观测：视频内容包含偏静态菜单/解说画面，因此合成帧率低于 120 Hz，且它不是视频解码 FPS、GPU 着色耗时或上游 AGSL 等效数据；只作为“长时播放未出现明显合成恶化”的旁证。原始数据与脚本见 `p15fr1_stability.csv`、`p15fr1_stability_summary.txt`、`p15fr1_stability.ps1`。

## 6. 无障碍与适应性检查

| 项目 | 状态 | 真机结果 / 证据 |
|---|---|---|
| 200% 字号 | PASS | 系统 `font_scale=2.0` 重启应用，主页与 Discover 可读、筛选/底部 dock/FAB 可操作，无崩溃或可见溢出报错；证据 `p15fr1_font200_home.png`、`p15fr1_font200_discover.png`（通知横幅遮挡时）与干净的 `p15fr1_font200_discover2.png`。测试后恢复 `font_scale=1.0`。 |
| 减少动效 | PASS（功能）/ PARTIAL（视觉时序） | 三个系统动画缩放均置 0 后启动、进 Discover、点 FAB，`p15fr1_reduce_motion_discover.png`、`p15fr1_reduce_motion_fab.png` 显示三菜单项可用；静态截图不能证明“瞬间出现”，组件级 reduce-motion 吸附由 widget 测试覆盖。测试后恢复 1。 |
| 外屏 | PASS | `cmd device_state state 0` 切换真实外屏面板（968×2376 px = 368.8×905.1 dp，ROTATION_0，非物理合盖）；`p15fr1_outer_home.png`、`p15fr1_outer_discover.png`、`p15fr1_outer_search.png`，dock 节点 bounds 见 `p15fr1_outer_home.xml` / `p15fr1_layout_notes.txt`。外屏 Discover 截图时 hero 仍在加载，筛选条、候选/继续观看、FAB 与 Search 玻璃输入均可见。 |
| 横屏 | PASS | `user_rotation=1`、`accelerometer_rotation=0`；截图 2160×1856 (`p15fr1_landscape_home.png`、`p15fr1_landscape_discover.png`)；主页与 Discover 正常渲染，无崩溃/溢出报错；恢复 `user_rotation=0`、`accelerometer_rotation=1`。 |
| 语义树（静态） | PASS | Search `dune` 结果页 uiautomator：59 nodes、36 clickable、15 long-clickable；15 张结果卡均为 `Button` 且带标题+来源 `content-desc` 与 `long-clickable=true`，搜索框为 EditText（值 dune），筛选/来源/底栏按钮有 content-desc 与 selected 状态（`p15fr1_a11y.xml`、`p15fr1_a11y_summary.txt`）。说明：dart dump 的 content-desc 含字面引号，严格 XML 解析失败，统计用正则完成。 |
| 半折叠 / 铰链 | BLOCKED（真机几何） | `cmd device_state state 2` 返回成功且 `print-state=2`，但 `wm size` 仍 1856×2160，`p15fr1_halfopen.png` 仍是普通全宽 Search 布局；未产生物理半折/铰链分栏几何，因此不宣称半折叠通过。已恢复 state 3。 |
| 分屏 | BLOCKED | `am start --windowingMode 3 -n com.m3catvod/.MainActivity` 虽写入 `mWindowingMode=3`，但 `mBounds=Rect(0,0-1856,2160)` 全屏；随后以 windowingMode 4 启 Settings 仍为全屏（`p15fr1_split.png`、`p15fr1_split2.png`）。未获得真实两应用并排证据，不伪造分屏通过。 |
| TalkBack 实机朗读/手势 | BLOCKED | 把 `com.samsung.android.accessibility.talkback/com.samsung.android.marvin.talkback.TalkBackService` 加入 enabled_accessibility_services 后，`dumpsys accessibility` 显示 TalkBack 服务启用；启动应用时系统弹出 TalkBack 首次培训 TrainingActivity 并回到锁屏（Bouncer，截屏受限为黑屏），未在 MAZHA 内完成朗读/手势验证。已移除 TalkBack 并恢复原服务串（Android 保留 carlink/smartmirroring 两项），详见 `p15fr1_talkback_notes.txt`。 |

设备设置已恢复：`font_scale=1.0`、动画缩放 `1/1/1`、`user_rotation=0`、`accelerometer_rotation=1`、`screen_off_timeout=30000`、`stay_on_while_plugged_in=0`、`device_state=3`。评测结束时设备停留在锁屏、应用已 force-stop；TalkBack 测试未在应用内完成。所有限制详见 `p15fr1_layout_notes.txt`。

## 7. 限制、未覆盖与范围差异

- MaterialGlass `MaterialGlassButtonGroup` 无 SDF 合并/挤压弹簧；`MaterialGlassMediaControls` 为简化独立组件且未接入 P9 HUD；travel merge 目前只是常量/测试（文档已更正）。
- 视频折射为 Flutter TextureLayer 捕获路径，不是原生 SurfaceView；未提供原生 AGSL 实时着色等价的 GPU 帧时间数据。
- 玻璃捕获日志需要 `--dart-define=MAZHA_GLASS_TRACE=true` 重建才能采集，本轮 release 未开启；以既有测试 + 代码路径 + 真机画面为依据。
- Details：TMDB 请求错误无独立重试/分类（与未匹配合并）；无离线下载、剧透隐藏、Quick Look、More From。
- Search：本地年份/类型筛选、排序 UI、分页、单条历史删除未实现。
- 既有 P15 报告限制仍适用：`MediaControls` 不替换 P9 HUD；候选区此前 TMDB 异常已在 R1 修复；搜索页结果长按已在 R1 接入。
- 性能指标来自 SurfaceFlinger 层提交节奏/呈现延迟，不是视频解码 FPS 或 GPU 着色耗时；B 站菜单/静态画面会使 compositor 帧数低于刷新率，解读见 §5。
- 30 分钟采样为单次真机运行、单设备（Fold6，USB 供电）；没有长时热循环、低端机、冷启动/弱网矩阵。片源可能自动切集/循环，未记录切集次数。
- 200% 字号与减少动效仅做真机功能与截图检查，没有逐控件像素级对比；外屏切换是 DeviceStateManager 软件折叠态切换，不等于物理合盖；分屏、半折叠物理铰链几何、TalkBack 朗读/手势均未获得真机验证（见 §6 的 BLOCKED）。
- 设备 `screen_off_timeout`、`stay_on_while_plugged_in`、动画缩放、旋转在采样/无障碍测试后已恢复；TalkBack 服务已移除，但 Samsung 系统未保留 reminder 服务项（见 `p15fr1_talkback_notes.txt`）。

## 8. P9 保护与仓库收口

- P9 27 文件 SHA-256 复核：`P9_MATCH=27 P9_DIFF=0 P9_MISSING=0`（`p9_sha256_p15fr1_now.txt`）。
- P9/P10 既有 WIP（10 个 tracked modified + 20 个 untracked）未暂存、未恢复、未清理；本轮只显式暂存 R1 自有文件。
- 提交：实现提交 `95eaabd` 已推送；最终报告/证据提交见 Git 历史；收口时复核 HEAD = origin/main = `git ls-remote`，并再次确认 P9 27 文件与既有 WIP 未被暂存。
