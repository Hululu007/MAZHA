# MAZHA-P14-D 统一详情页迁移报告

- 日期：2026-12-28
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 阶段基线：P14-C 最终同步提交 `9c06f4cd79e66e6d019968cb5bea1590059f7d04`
- 源码提交：`5e782ec7ae969c52ec3571045df3af165cd3a5c6` — `feat(p14-d): separate detail source and line switching from primary actions`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 最终验收构建：`versionCode 4570`（`--build-number 2570`，arm64-v8a release，19,764,207 bytes）
- 证据目录：`docs/evidence/p14/`（索引见 `docs/evidence/p14/README.md`）

## 1. 结论

**P14-D：PASS（限定在统一详情页的片源/线路切换、首屏动作层级与既有详情动作保留；真机未凑齐的组合与分屏/横屏低高度见第 6 节）。**

| 验收项 | 结论 | 依据摘要 |
|---|---|---|
| 首屏信息优先级 | PASS | build 2570 内/外屏详情均保持 Hero、标题/元数据/评分、主操作、剧情、选集、演职员等既有顺序，见 `p14d_detail_loaded.png`、`p14d_outer_detail.png` |
| 片源与线路独立切换区 | PASS | 新增 `DetailVersionBar`；只在来源 >1 或线路 >1 时出现；来源 166、线路 1 时只显示「换源（166）」，单源多线路时只显示线路 chips，单源单线路由 widget 测试覆盖 |
| 切换不与播放争抢密度 | PASS | 主操作行由 5 段收为 4 段（播放/搜索片源、追剧、收藏、播出日历）；换源移出 `primaryActions` 与 `episodeActions`。真机切换来源后主按钮由「搜索片源」变为「播放」，选集数随之更新 |
| 既有动作与生命周期 | PASS | 播放/续播入口、追剧（watchlist）、收藏、播出日历、查看集数与全屏选集未改语义；「查看集数」仍打开「全部集数」sheet，见 `p14d_episode_sheet.png` |
| 线路切换状态 | PASS | 真机点「相关」后父节点 `selected=true`、B站 `false`，选集数 40；组件测试覆盖回调与 selected 语义 |
| 无空切换条 | PASS | `DetailVersionBar` 在 `sourceCount<=1 && groups.length<=1` 时返回 `SizedBox.shrink()`；widget 测试直接断言标题、换源 chip、LineChips 均不存在 |
| 窗口自适应 | PASS（限定） | Fold6 内屏 707.0×822.9dp 与外屏 368.8×905.1dp（`cmd device_state state 0`，非物理合盖）无溢出；320dp 宽度 + 200% 字号 widget 用例通过；分屏/横屏/低高度真机未覆盖 |
| 无障碍 | PASS（P14-D 范围） | 新换源 chip 带 48dp 命中与明确语义（当前站源、来源数）；线路 chips 沿用已选语义；共享 `ExpressiveChip` 双层 Semantics 重复朗读为既有组件问题，列入 P14-I |
| 自动化/静态分析 | PASS | P14-D 测试 7/7；详情相关回归 57/57；相邻测试 21/21；定向 analyze 24 条存量、0 error；全量 analyze 366 条存量 info/warning、0 error |
| P9 保护 | PASS | 相对基线 27 文件 `27 MATCH / 0 DIFF`；未暂存/提交 P9 或 P10 工作区内容 |

## 2. 阶段目标与上游边界

依据 `MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md` §5.4，P14-D 对应 Lumora 统一详情（`MainActivityLists.kt:1164 showContentDetail`）的产品语义：背景/标题/元数据/剧情/演职员/发行日期、播放/已看/收藏/稍后看/隐藏/下载、季/集、版本切换和同类推荐。转换到 MAZHA 的约束与目标：

1. 继续使用 MAZHA 统一详情入口，不复制 Lumora 的 Kotlin/XML/资源/适配器。
2. 不使用上游 `smallestScreenWidthDp < 540` 的全局设备分支；自适应只由窗口约束、内容宽度、折叠/铰链状态决定（`DetailLayoutSpec` 既有实现保持不变）。
3. 版本与来源切换不挤占首屏播放动作，也不为没有可切换项的内容保留空条。
4. 季/集、继续观看、收藏/稍后看与播放动作就近保持，且真实状态明确；没有后端语义的动作不以空按钮占位。

采用的「版本」映射是 MAZHA 既有的两层真实结构：**站源（`_hits`）+ 线路（`EpisodeGroup`）**。没有引入虚构的清晰度/配音版本字段。

## 3. 实现

### 3.1 新组件

`lib/ui/detail/detail_version_bar.dart`（新增）：

- `DetailVersionBar({sourceCount, currentSourceName, onPickSource, groups, selectedLineIndex, onSelectLine})`。
- `sourceCount <= 1 && groups.length <= 1` 时收缩不占位。
- 标题「片源与线路」由 `detail.sourcesAndLines` 提供，`Semantics(header: true)`。
- 来源选择在 `sourceCount > 1` 时显示为 `ExpressiveChip`（`detail-source-picker` key，`detail.switchSourceCount` 文案，role assist）；语义标签为 `detail.switchSiteSemantic`，包含当前站源名与总数。
- 线路在 `groups.length > 1` 时继续复用既有 `LineChips`；单线路不显示。
- 颜色、间距与最小命中来自主题与 `ExpressiveTokens`；行内不硬编码设备尺寸、刷新率或机型。

### 3.2 统一详情改动

`lib/ui/detail/unified_detail_view.dart`（最小补丁）：

- `primaryActions` 移除原换源 action（`swap_horiz`），保留播放/搜索片源、追剧、收藏、播出日历；`episodeActions` 保留季切换（多季）与查看集数；原行内站源 action 移除。
- 在 `pageChildrenBody` 中，`episodeHeader` 之下的 `lineChips` 替换为 `versionBar`；标题区与选集区职责清晰。
- `_openSourcePicker()` 仍复用原换源面板（`showExpressiveSheet` + `ListTile`）；切源后的数据加载与 `_selected` 逻辑不变。
- 未改 `playSourceEpisode`、播放器、P9 文件、主题、`pubspec.yaml` 或依赖。

`lib/l10n/detail_strings.dart`：新增 7 语言 `detail.sourcesAndLines`、`detail.switchSiteSemantic`（zh/en/es/fr/ja/ko/ru），全部带 `{current}`/`{n}` 占位符；现有 `detail.switchSourceCount` 复用。

## 4. 交互与状态

| 状态 | 表现 | 验证 |
|---|---|---|
| 单站源 + 单线路 | 不显示「片源与线路」标题、来源按钮与 LineChips | `p14_detail_test.dart` 用例 1、6 |
| 多站源 + 单线路 | 只显示「换源（n）」；不显示线路 chips | 真机沙丘初始态（166 源、0/1 线路），`p14d_detail_loaded` |
| 单站源 + 多线路 | 只显示线路 chips；没有来源按钮 | 真机《寒夜怪谈》（夸父原1/夸父智1/嘟嘟无限2），`p14d_single_top` |
| 多站源 + 多线路 | 来源 chip 与线路 chips 同时显示，集中在「片源与线路」区内 | 真机沙丘切换来源后出现「B站/相关」，`p14d_source_switched`、`p14d_line_switched` |
| 切源/切线路 | 回调交回 UnifiedDetailView；切线路重置选集展开并检查网盘提示；切源后面板关闭并重载剧集 | 组件测试 2、7；真机切源后显示「播放」与 1 集，切线路后 40 集 |

## 5. 自动化与静态分析

- `flutter test test/p14_detail_test.dart --no-pub`：7/7 通过（`docs/evidence/p14/p14d_detail_tests.log`，`00:02 +7: All tests passed!`）。覆盖：0/1 条隐藏、多源多线路展示与语义、单源多线路、多源单线路、320dp×200% 字号、UnifiedDetailView 单源单线无空条、切换来源后当前项更新。
- 详情回归：57/57 通过（`p14d_regression.log`；`detail_view_l10n_test`、`detail_section_order_test`、`detail_scroll_tap_test`、`p11_narrow_detail_test`、`p11_text_scale_test`、`p10_resume_button_test`、`p11_detail_max_width_test`、`cloud_line_chips_test`、`detail_episode_media_test`、`p15_detail_cross_zone_test` 与 P14-D 测试）。
- 相邻回归：`p2e_expressive_test` + `p5_source_line_summary_test` 21/21 通过（`p14d_adjacent_tests.log`）。
- 定向 `flutter analyze`：24 个 issue，均为既有 info/warning，0 error（`p14d_analyze.log`）；全量 `flutter analyze lib --no-pub`：366 个既有 issue，0 error（`p14d_analyze_full.log`）。
- 格式：仅对两个新增文件执行 `dart format`，`Formatted 2 files (0 changed)`（`p14d_format_new.log`）。既有 `unified_detail_view.dart` 与 `detail_strings.dart` 保持仓库原有排版，只保留最小功能 diff，避免把整文件格式化噪声混入阶段提交。

## 6. 构建与真机验收

### 6.1 构建

- 命令：`flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2570 --no-pub`
- 结果：`BUILD_EXIT=0`、`Running Gradle task 'assembleRelease'... 313.3s`、`√ Built build\app\outputs\flutter-apk\app-arm64-v8a-release.apk (18.8MB)`（`p14d_build_2570.log`、`p14d_build_2570.status.txt`）。
- APK：19,764,207 字节；aapt2 校验 `versionCode='4570' versionName='0.1.0'`。普通 release，无 QA define，后台探针路径与 P14-C 相同。

### 6.2 内屏验收（展开 1856×2160 / 420dpi = 707.0×822.9dp）

1. 首页 → 右侧 dock「发现」→ 左侧搜索 → 输入 `dune` → 打开「沙丘（2021，TMDB 7.8）」。
2. 详情加载后：主操作行 4 段为「搜索片源 / 追剧 / 收藏 / 播出日历」，不再出现换源按钮；「片源与线路」区显示「换源（166）」；初始来源无剧集时主按钮为「搜索片源」。证据：`p14d_detail_loaded.png/.xml`。
3. 点「换源（166）」打开来源 sheet，选择第二个来源（44分鐘）后，主按钮变为「播放」、选集 1、线路 chips 出现「B站 / 相关」。证据：`p14d_source_sheet.png/.xml`、`p14d_source_switched.png/.xml`。
4. 点「相关」后线路选中切换成功，选集变 40。证据：`p14d_line_switched.png/.xml`。
5. 首页 Hero「寒夜怪谈」为单站源 3 线路：只显示线路 chips，无换源按钮，主操作仍为播放/追剧/收藏/播出日历。证据：`p14d_single_top.png/.xml`。
6. 打开「查看集数」→「全部集数」sheet 正常显示站源/线路标签与剧集列表。证据：`p14d_episode_sheet.png/.xml`。

### 6.3 外屏验收（`cmd device_state state 0`，968×2376 / 420dpi = 368.8×905.1dp，非物理合盖）

- 同一详情（沙丘，多线路状态）完整显示 Hero、元数据、4 主操作、「选集 40 / 查看集数」、片源与线路区、线路 chips 与下方选集缩略图，无溢出或点击遮挡；随后 `cmd device_state state 3` 恢复内屏。证据：`p14d_outer_detail.png/.xml`。

### 6.4 日志

- 采集 `logcat` 2221 行；`E/flutter` 0 行；`FATAL EXCEPTION` / `Unhandled Exception` / `RenderFlex overflowed` 0 行（`p14d_logcat.txt`）。仅见既有自动探针的 PROBE 输出，与 UI 无关。

## 7. UI 评审（八维，满分 16）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 详情页保持「看资料 → 选片源/线路 → 播放/选集」单一路径 |
| 信息层级 | 2/2 | Hero、元数据、评分、主操作、剧情、选集、演员顺序不变；片源/线路位于选集标题之后 |
| 组件语义 | 2/2 | 换源用 assist chip、线路用 choice chip、主操作沿用 ConnectedButtonGroup；未用外观猜语义 |
| Token 纪律 | 2/2 | 新组件使用现有 typography/ExpressiveTokens/context.colorScheme；无裸紫、无新增字体/阴影 |
| 自适应 | 1/2 | 内/外屏真机与 320dp/2×字号用例通过；分屏、横屏低高度与多窗口真机未覆盖 |
| 状态与反馈 | 2/2 | 无空切换条、选中态、切源后剧集与主按钮更新、既有查看集数反馈保留 |
| 无障碍 | 1/2 | 48dp 命中与语义标签具备；共享 `ExpressiveChip` 双 Semantics 重复朗读待 P14-I；全页读屏未实测 |
| Expressive 克制 | 2/2 | 无新增动画或装饰；切换区只承担真实状态与动作 |
| **合计** | **14/16** | 无 0 分项 |

## 8. 已知限制与未测项

1. 真机样本中未找到「单站源 + 单线路」页面；该组合由 `p14_detail_test.dart` 覆盖，真机组合记为 NOT TESTED。
2. 真机只覆盖 Fold6 内屏与外屏两种宽度；分屏/横屏/<480dp 高度、以及 200% 字号整页读屏未实测。既有 P11 回归仍通过。
3. 「已看」由既有观看记录/续播入口体现；「稍后看」映射为既有追剧；隐藏与下载未实现，因为没有对应 MAZHA 后端语义，阶段不添加空按钮。
4. 上游的清晰度/配音版本概念不引入；本阶段把真实可切换版本表示为站源与线路（`EpisodeGroup`）。
5. 既有聚合搜索在《沙丘》上返回 166 条同名来源（换源 sheet 重复出现站点名与时长），属于 P14-D 之前已有的聚合行为；本阶段只重排展示，不修改聚合算法。`ExpressiveChip` 的双层 Semantics 也是既有组件层问题，列入 P14-I。
6. 自动探针继续在普通 release 中运行；其日志里的 PROBE FAIL 与 P14-D 详情 UI 逻辑无关。
7. 无法声称全项目所有详情小 widget 都做了真机覆盖；本阶段覆盖的是主详情首屏、片源/线路区、选集入口与内外屏布局。

## 9. 证据与提交

- 自动化/构建/日志证据：`p14d_detail_tests.log`、`p14d_regression.log`、`p14d_adjacent_tests.log`、`p14d_analyze.log`、`p14d_analyze_full.log`、`p14d_format_new.log`、`p14d_build_2570.log`、`p14d_build_2570.status.txt`、`p14d_logcat.txt`。
- 真机证据：`p14d_detail_loaded.png/.xml`、`p14d_source_sheet.png/.xml`、`p14d_source_switched.png/.xml`、`p14d_line_switched.png/.xml`、`p14d_outer_detail.png/.xml`、`p14d_single_top.png/.xml`、`p14d_episode_sheet.png/.xml`。
- P9 保护：`p9_protected_sha256_check_p14d.txt`（27 MATCH / 0 DIFF）。
- 源码提交：`5e782ec7ae969c52ec3571045df3af165cd3a5c6`（4 files，显式暂存；不含 P9/P10）。
- 文档/证据提交：`974c6ab5a057b5aa4cd0800f560c3b67ecd41c8c`（27 files；含本报告、主报告、索引、P14-D 证据与 P9 校验记录）。
- 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `974c6ab5a057b5aa4cd0800f560c3b67ecd41c8c`；推送后 P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14d_after_push.txt`）。
- 同步记录见 `docs/evidence/p14/p14d_sync.txt`；阶段提交只推已验收内容，worktree 中既有 P9/P10 WIP 保持未提交。
