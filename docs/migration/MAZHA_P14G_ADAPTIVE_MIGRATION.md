# MAZHA-P14-G Fold 内/外屏自适应迁移报告

- 日期：2026-12-29
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 阶段基线：P14-F 最终同步提交 `c8552c8c7f94fa3df03e887f0a10c3bd7d63c099`
- 源码提交：`61352539509e660d486c53e8329844c0c492552c` — `feat(p14-g): adapt search hero and menus to compact windows`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 最终验收构建：`versionCode 4574`（`--build-number 2574`，arm64-v8a release，19,784,079 bytes）
- 证据目录：`docs/evidence/p14/`（索引见 `docs/evidence/p14/README.md`）

## 1. 结论

**P14-G：PASS（限定在 Fold6 内/外屏、横竖屏、低高度与软键盘占用；紧凑 Search、短高度 Hero、旋转中的 ChoiceMenu 与状态保持均通过真机与自动化验证。分屏/自由窗口、半折叠、平板大宽度与真机 200% 字号系统缩放未测，见第 8 节）。**

| 验收项 | 结论 | 依据摘要 |
|---|---|---|
| 内容驱动的短高度策略 | PASS | `ImmersiveHero` 在窗口高度 `<480dp` 时按 `hShort` 收缩高度与内容；外屏横屏 905.1×368.8dp 下 Hero 约 228.7dp，ScopeBar 与后续内容首屏可见 |
| 搜索页紧凑形态 | PASS | `SearchView` 依据 `MediaQuery` 剩余高度与 `LayoutBuilder` 实际约束进入 compact：隐藏页标题/筛选标签、输入框 48dp、结果与空筛选改为可滚动 slivers；非矮窗保留原标题与 56dp 输入 |
| 软键盘占用与操作可达 | PASS | 无 Scaffold 的 AppShell 内以 `Padding(bottom: viewInsets.bottom)` 抬升搜索内容；内/外屏横屏与内屏竖屏弹出 IME 后无 RenderFlex 溢出，空态标题/操作经拖动收键盘后可达，widget 测试覆盖壳式视口 |
| 状态与草稿保持 | PASS | 内屏横竖屏往返时查询「暴雪2026」、焦点与键盘状态保持；组件测试覆盖范围/来源筛选与搜索 State 在旋转与键盘变化中保持 |
| 交互宿主/弹窗 | PASS | ChoiceMenu 旋转后 Route 保持不关闭，基于当前 anchorBox/overlayBox 重算位置并保持选项可选择；真机内屏竖→横验证 |
| 窗口矩阵 | PASS（限定） | Fold6 OPENED 内屏 707.0×822.9dp 与 822.9×707.0dp、CLOSED 外屏 368.8×905.1dp 与 905.1×368.8dp 均验证；使用窗口尺寸/高度/insets 判定，无设备型号或固定 dp 分支 |
| 字号缩放 | PASS（组件层） | 紧凑 Search 与宽矮 Hero 在 200% `TextScaler` widget 测试下不溢出且筛选可操作；真机系统字号缩放未测 |
| 自动化与静态分析 | PASS | P14-G 测试 12/12；相关回归 194/194；定向 analyze 2 条既有 info、全量 367 条存量 issue（80 warning/287 info）、均 0 error；新增 error 0 |
| P9 保护 | PASS | 提交前与源码推送后 P9 27 文件均为 `27 MATCH / 0 DIFF`；`lib/ui/navigation_dock.dart` 等 P9/P10 WIP 未暂存、未提交 |

## 2. 阶段目标与实现边界

依据 `M3CatVod/docs/migration/MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md:163-175`、`M3CatVod/docs/design-system/MAZHA_ADAPTIVE_LAYOUT.md`：

1. 复验 Fold6 展开/折叠、内/外屏横竖屏、低高度与软键盘占用状态，记录窗口尺寸（dp）、方向、折叠状态与 insets；
2. 修复低高度键盘态下内容被键盘遮挡、底部操作不可达、Search 固定头部在低高度溢出风险；
3. 保持横竖屏、键盘变化与折叠状态切换中的搜索草稿、焦点与筛选状态；
4. 确保统一交互宿主的弹窗/Route 在窗口变化时不误重建，并跟随当前锚点；
5. 不写设备型号/固定分辨率分支，不修改无关页面、不升级依赖。

实现边界：仅修改 `lib/ui/search/search_view.dart`、`lib/ui/discover/immersive_hero.dart`、`lib/ui/widgets/choice_menu.dart` 并新增 `test/p14_g_adaptive_test.dart`。`lib/ui/navigation_dock.dart` 属 P9 保护范围，本阶段未修改；其右侧浮 dock 与最右列/底部横向 dock 的已知叠加（R3 设计）作为限制保留，见第 8 节。

## 3. 实现

### 3.1 SearchView 紧凑窗口与 IME 抬升

- 常量 `_kSearchCompactHeight = 480`；`LayoutBuilder` 中同时计算 `media.size.height - media.viewInsets.bottom`（`MediaQuery` 剩余高度）与 `constraints.maxHeight`（Scaffold 宿主已经扣除 IME 后的实际约束），任一 `<480dp` 即进入 compact。因此既支持 AppShell 无 Scaffold 的壳式页面，也支持带 Scaffold 的测试/其他宿主。
- IME 占用：在 AppShell 中页面不自动收缩，`viewInsets` 以底部覆盖方式存在；`build` 将内容 Column 包在 `Padding(padding: EdgeInsets.only(bottom: media.viewInsets.bottom))` 中，把标题、筛选、空态与结果整体抬到键盘上方。
- compact 形态：隐藏搜索页标题与「筛选」标签；顶部 padding 收紧为 `topInset+6 / bottom 8`，标题到输入区间距 4dp；`_SearchInput` 固定高度 48dp（非 compact 56dp，key `search-input-shell`）；返回按钮与搜索输入保持可达。
- 结果区域：非 compact 保留原 `Column` + 固定头部 + `GridView`；compact 改为 `CustomScrollView(key: ValueKey('search-results-scroll'), keyboardDismissBehavior: onDrag)`，依次放置紧凑范围条、间距、52dp 来源横条、条件状态行与 `SliverGrid`（沿用 `maxCrossAxisExtent:132`、`childAspectRatio:0.56` 的网格参数）。
- 空筛选状态：compact 改为 `CustomScrollView(key: ValueKey('search-filtered-scroll'))` + 紧凑范围条 + `SliverFillRemaining(hasScrollBody:false)`，在 `_SearchProgress`、`NullStatus` 与清除筛选操作间切换；非 compact 保留原 `Column + Expanded`。
- 搜索输入、范围筛选、来源筛选、清除筛选与会话状态逻辑均沿用 P14-E 实现，未改搜索协议或结果模型。

### 3.2 ImmersiveHero 短高度形态

- `viewportHeight = MediaQuery.sizeOf(context).height`，`shortHeight = viewportHeight < 480`。
- 高度：短窗 `(viewportHeight * 0.62).clamp(200.0, 280.0)`；常规窗 `(viewportHeight * 0.62).clamp(420.0, 720.0)`。因此 905.1×368.8dp 外屏横屏为约 228.7dp（不再被 420dp 下限占满首屏），707.0×822.9dp 内屏仍约 510.2dp，保持原观感。
- 内容收紧：短窗 `contentBottom 12 / contentGap 6 / actionsGap 8 / logoMaxHeight 44 / logoMaxWidth 220 / overviewLines 2`；常规窗保持 `18 / 10 / 14 / 84 / 300 / 3`。logo、标题、元信息、简介与指示点同步收紧，避免只缩高度造成底部溢出。

### 3.3 ChoiceMenu 旋转锚点跟随

- 新增 `_currentAnchorRect({required RenderBox anchorBox, required RenderBox overlayBox, required Rect fallback})`：在当前布局坐标中通过 `overlayBox.globalToLocal(anchorBox.localToGlobal(...))` 重新计算锚点矩形；anchorBox 未 attach/无尺寸时回退到打开时的 `anchorRect`。
- `_ChoiceMenuRoute` 持有初始 `anchorBox` 与 `overlayBox`，`_ChoiceMenuOverlay` 在 `LayoutBuilder` 每次重新布局时以当前锚点计算 `_ChoiceMenuLayout.compute` 与 `_MorphFrame.at`。Route 仍为 `maintainState=true` 的 PopupRoute，不因旋转销毁/重建选择状态。
- 菜单卡片增加 `ValueKey('choice-menu-card')` 以稳定测试定位；选项点击、关闭和动画路径保持既有行为。

### 3.4 测试

新增 `M3CatVod/test/p14_g_adaptive_test.dart`（12 条）：

1. 宽矮窗口 + 键盘时紧凑搜索、筛选与结果可滚动；
2. 内屏横屏（822.9×707.0dp）+ 键盘时同样紧凑且无溢出；
3. 非紧凑窗口保留搜索标题与 56dp 输入，矮窗空闲隐藏标题；
4. 紧凑空筛选使用可滚动空态，清除筛选后恢复结果；
5. Scaffold 壳式视口下键盘占用把内容抬到键盘上方，空态操作仍可达；
6. 紧凑搜索在 200% 字号下不溢出且筛选可操作；
7. 旋转与键盘变化保留搜索草稿、范围与来源筛选；
8. ImmersiveHero 在宽矮窗口按 hShort 收缩且不溢出；
9. ImmersiveHero 在常规窗口保留原高度与三行简介；
10. ImmersiveHero 在宽矮窗口与 200% 字号下不溢出；
11. ChoiceMenu 旋转后保持打开并跟随新锚点，选项仍可选择；
12. DetailLayout 根据窗口尺寸给出栏数与短高策略（保持既有详情布局策略，不改动）。

## 4. 交互与状态

| 状态 | 行为 | 验证 |
|---|---|---|
| 常规高度窗口（可用高度 ≥480dp） | 保留页标题、56dp 输入、固定筛选头部与 GridView | widget 测试第 3 条；内屏竖屏非键盘态截图 |
| 矮高度/IME（可用高度 <480dp） | 隐藏页标题与筛选标签、48dp 输入、紧凑间距、sliver 结果/空态；内容整体抬升 `viewInsets.bottom` | widget 测试第 1、2、4、5 条；真机内屏竖/横与外屏横屏截图 |
| 搜索草稿/焦点 | 旋转、键盘变化与内外屏切换中保持查询文本、焦点与范围/来源筛选；输入框不因 compact 重建 | widget 测试第 7 条；真机内屏横竖往返 EditText `暴雪2026`、focus=true |
| 空筛选 | compact 用可滚动空态；拖动/返回收键盘后说明与「清除筛选」可达；点击清除筛选恢复全部结果 | 真机 `p14g_2574_landscape_movie_empty_scrolled.png/.xml` 与 `p14g_2574_landscape_cleared.png/.xml`；widget 第 4、5 条 |
| 宽矮 Discover Hero | 高度按 62% 并 clamp 200–280dp；内容行数与间距同步收紧；常规窗口不变 | widget 第 8–10 条；外屏横屏 905.1×368.8dp 真机截图 |
| 旋转中的 ChoiceMenu | Route 保持打开；按当前锚点重新定位并保持选项可点选 | widget 第 11 条；真机内屏竖→横 `p14g_2574_menu_landscape.png/.xml`，选择后 XML 菜单关闭 |
| 200% 字号 | 紧凑 Search 与宽矮 Hero 不溢出，筛选/操作仍可操作 | widget 第 6、10 条（`TextScaler.linear(2.0)`） |

## 5. 自动化与静态分析

- 新增 P14-G 测试：`flutter test test\p14_g_adaptive_test.dart --no-pub` → `+12: All tests passed!`（`_p13/p14g_test7.log`，`TEST_EXIT=0`）。
- 相关回归：22 个测试文件（P14-C–G、r1_2/r1_3、4 个 adaptive、r1_adaptive_icon、p3 壳保活、p4_2 sheet、p10 fold refresh、p11 inset、pan_qr_shell、a5_viewport）→ `+194: All tests passed!`（`..\_p13/p14g_regression2.log`，`REGRESSION_EXIT=0`）。
- 定向 analyze（`search_view.dart` + `p14_g_adaptive_test.dart`）：2 条既有 info（`unnecessary_import` 与 `use_null_aware_elements`），0 error（`..\_p13/p14g_analyze_targeted3.log`）。
- 全量 `flutter analyze lib --no-pub`：`367 issues found`，其中 80 warning、287 info、0 error；均为存量 issue，无新增 error（`..\_p13/p14g_analyze_full_final.log`）。
- 格式：仅新增测试文件做 `dart format`，0 changed；旧大文件未整体 format，保持最小 diff。
- P9 保护：提交前 27 MATCH / 0 DIFF（`..\_p13/p9_protected_sha256_check_p14g_precommit.txt`）；源码推送后 27 MATCH / 0 DIFF（`..\_p13/p9_protected_sha256_check_p14g_after_source_push.txt`）。P9/P10 WIP 未暂存、未提交。

## 6. 构建与真机验收

### 6.1 构建

- 命令：`flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2574 --no-pub`
- `BUILD_EXIT=0`；Gradle `assembleRelease` 215.2s；APK `M3CatVod/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`，19,784,079 bytes，`LastWriteTime=2026-12-29 00:08:35`；日志详见 `docs/evidence/p14/p14g_build_2574.log` 与 `.status.txt`。
- 安装：`adb -s RFCX61NMQQM install -r <apk>` 成功；`dumpsys package com.m3catvod`：`versionCode=4574`、`versionName=0.1.0`、`minSdk=24`、`targetSdk=37`。普通 release，无 QA define；真机日志前清空 logcat 并 force-stop/冷启动。

### 6.2 设备窗口矩阵、折叠状态与 insets

真机为 Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，`RFCX61NMQQM`），采样日期 2026-12-29（设备本地，Asia/Shanghai），系统 `wm density=420`。折叠使用 `cmd device_state state 0`（CLOSED，外屏）与 `state 3`（OPENED，内屏）切换，非人工物理合盖。

| 窗口状态 | 物理尺寸 / dp | 方向 | 折叠状态 | 系统 insets 采样 | 验证摘要 |
|---|---|---|---|---|---|
| 内屏展开 | 1856×2160px / 707.0×822.9dp | 竖屏 | OPENED（state 3） | 内容 insets 约 top 63px/24.0dp、bottom 39px/14.9dp（dumpsys task snapshot 采样） | Search 紧凑态 + 键盘；EditText「暴雪2026」保留，focus=true；`p14g_2574_portrait_kb_after_rotate.*`；ChoiceMenu 竖→横 |
| 内屏展开 | 2160×1856px / 822.9×707.0dp | 横屏（user_rotation=1） | OPENED（state 3） | 状态栏/手势 insets 由 MediaQuery 读取；IME 弹出后可用高度 <480dp 触发 compact | Search 结果加载态、电影筛选空态、清除筛选恢复；`p14g_2574_landscape_results_kb.*`、`p14g_2574_landscape_movie_empty.*`、`p14g_2574_landscape_movie_empty_scrolled.*`、`p14g_2574_landscape_cleared.*` |
| 外屏折叠态 | 968×2376px / 368.8×905.1dp | 竖屏（user_rotation=0） | CLOSED（state 0） | 内容 insets 约 top 88px/33.5dp、bottom 39px/14.9dp（dumpsys task snapshot 采样） | 首页 2 列分类、Discover Hero（62%≈561dp）与 ScopeBar；底部浮动 dock 与最下方内容叠加（R3 既有限制）；`p14g_2574_outer_portrait_home.png`、`p14g_2574_outer_portrait_discover.png/.xml` |
| 外屏折叠态 | 2376×968px / 905.1×368.8dp | 横屏（user_rotation=1） | CLOSED（state 0） | 物理高度 368.8dp；IME 弹出时可用高度进一步不足一屏，仍由 compact 规则处理 | Discover Hero 收缩为约 228.7dp、ScopeBar 首屏可见；Search 空闲/IME/拖动收键盘；`p14g_2574_outer_land_discover2.png/.xml`、`p14g_2574_outer_land_search_idle.png`、`p14g_2574_outer_land_search_kb.png/.xml`、`p14g_2574_outer_land_search_after_drag.png` |

insets 说明：上表中的系统 insets 来自 `dumpsys window`/task snapshot 采样；IME 高度随键盘类型和横竖屏变化（内屏与外屏均观测到键盘弹出后可用高度低于 480dp 并进入 compact），未将任何设备 inset 写成生产常量；生产代码只读取当前 `MediaQuery` 与约束。

刷新率采样：`dumpsys display` 中内屏当前 modeId=6、renderFrameRate≈24.0Hz，另有 120/96/60/48/30/24/10Hz 支持模式；本次为静态证据，未做动效帧率压力测试。

### 6.3 内屏验收

1. 内屏竖屏 Search：启动搜索「暴雪2026」后弹出分体键盘，compact 视图隐藏页标题、48dp 输入、范围 chips、来源横条与结果行均位于键盘上方；横转到内屏横屏再转回竖屏，查询文本、焦点、键盘和结果保持（`p14g_2574_portrait_kb_after_rotate.png/.xml`，EditText bounds [294,122][1683,206]，focus=true，mInputShown=true）。
2. 内屏横屏 Search：键盘弹出时紧凑页不溢出；切换「电影」范围后空态标题「当前筛选下没有结果」位于键盘上方；拖动后键盘收起，完整空态说明与「清除筛选」可见并点击恢复结果（`p14g_2574_landscape_movie_empty*.png/.xml`、`p14g_2574_landscape_cleared.png/.xml`）。
3. 我的页地区 ChoiceMenu：竖屏打开地区菜单（`p14g_2574_menu_portrait.png`），旋转到横屏后菜单保持打开并按新锚点重算（`p14g_2574_menu_landscape.png/.xml`；地区节点 [1561,463][2087,1562]、跟随语言 (CN) [1561,552][2087,684]、美国 (US) [1561,1077][2087,1209]）；选择跟随语言后 XML 确认菜单关闭。
4. 误触清理：曾误触首页源标题而打开「切换播放源」sheet（`p14g_2574_inner_land_results*.png`）和一次键盘未打开的竖屏图；这些文件未纳入证据。

### 6.4 外屏验收

1. `state 0` 折叠到 CLOSED，外屏物理 968×2376px/420dpi：竖屏首页 2 列分类（`p14g_2574_outer_portrait_home.png`）与 Discover（`p14g_2574_outer_portrait_discover.png/.xml`，Hero 62% 高度、范围条可见）。
2. 强制 `user_rotation=1`，外屏横屏 2376×968px/905.1×368.8dp：Discover Hero 使用 hShort 200–280dp 规则，实测约 228.7dp，ScopeBar 与下一内容进入首屏；底部横向浮动 dock 仍按既有 R3 设计叠加（`p14g_2574_outer_land_discover2.png/.xml`）。
3. 外屏横屏 Search：空闲紧凑页面保留结果（`p14g_2574_outer_land_search_idle.png`）；聚焦后键盘弹出（`p14g_2574_outer_land_search_kb.png/.xml`），头部/范围 chips 在键盘上方且无溢出；拖动后 keyboardDismissBehavior.onDrag 收起键盘（`p14g_2574_outer_land_search_after_drag.png`，mInputShown=false）。
4. 外屏横屏 My 页面（`p14g_2574_outer_test.png`）与底部 dock 关系记录在案；`navigation_dock.dart` 本阶段未改。

### 6.5 日志

- 最终完整设备日志 `..\_p13/p14g_2574_logcat_final.txt`：116,107 行（约 28MB，未入库）；`E/flutter=0`、`F/flutter=0`、`RenderFlex/RenderBox overflow/build error matches=0`、`FATAL EXCEPTION=0`。
- 入库摘要 `docs/evidence/p14/p14g_2574_logcat_summary.txt` 记录文件、行数与各项 0 值；另含安装后 force-stop/冷启动与全流程操作，无 Flutter 异常或布局溢出。
- 备注：P14-F 报告中已有的发现页 Hero/继续观看区域起手竖向滑动不滚（P14-C 观察项）与右侧浮 dock 遮挡最右列（R3 既有限制）属存量问题，本阶段未引入也未修改。

## 7. UI 评审（八维，满分 16）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 搜索、范围/来源筛选、Hero 与弹窗行为在紧凑窗口仍保持明确路径；空筛选与恢复动作清晰 |
| 信息层次 | 2/2 | compact 优先保留搜索输入、范围与结果，隐藏非必要标题/筛选标签；Hero 短窗收紧内容层级 |
| 组件语义 | 2/2 | 沿用既有 Search 输入、ExpressiveChipGroup、NullStatus、Expressive 按钮与 ChoiceMenu 组件，没有新增外观型自造控件 |
| Token 纪律 | 2/2 | 继续使用既有颜色/字阶/圆角/间距与组件 Token；仅新增窗口阈值常量 480 与短高 clamp 数值，属响应式实现参数 |
| 自适应 | 1/2 | 内/外屏横竖、低高度与 IME 真机通过，组件测覆盖断点高度/字号；分屏、自由窗口、半折叠与平板宽度真机未测；R3 浮 dock 叠加保留 |
| 状态与反馈 | 2/2 | 搜索草稿/焦点/筛选保持，ChoiceMenu 旋转保持打开并跟随锚点，空态/筛选恢复与加载态均有清晰反馈 |
| 无障碍 | 1/2 | 200% 字号组件测试不溢出、筛选仍可达；未做真机系统字号缩放与 TalkBack 全流程；共享组件语义问题留待 P14-I |
| Expressive 克制 | 2/2 | 未增加装饰动画或新视觉风格；只做布局/占位/尺寸调整，保留表达性 Hero 与既有动效 |
| **合计** | **14/16** | 无 0 分项 |

## 8. 已知限制与未测项

1. 真机只验证 Fold6 展开/折叠、内屏横竖、外屏横竖与单应用全屏；未做分屏/自由窗口、半折叠 posture、平板/桌面大宽度、外接显示器真机验收（组件/布局测试仅覆盖部分尺寸）。
2. 200% 字号仅在 widget 测试（`TextScaler.linear(2.0)`）验证；真机 130%/200% 系统字体、TalkBack 完整朗读未测。
3. Search compact 状态使用 `keyboardDismissBehavior.onDrag`：真机在键盘态拖动会先收起 IME，随后内容可滚动；空态说明/清除筛选在收键盘后完整可见。该交互符合「拖动收起键盘」，但未声称在键盘保持打开时单次拖动可同时滚动内容。
4. 右侧竖向浮 dock 与 Discover 最右列/My 右端 trailing、外屏底部横向浮动 dock 与最下方内容的叠加均属 R3 既有设计；`lib/ui/navigation_dock.dart` 在 P9 保护范围内，本阶段未改。若后续调整需要按 P9 hunk 隔离流程处理。
5. Discover 从 Hero/继续观看区域起手的 ADB 竖向滑动不滚（鼠标滚轮与候选区起手可滚）是 P14-C 已记录观察项，本阶段未改其手势结构。
6. ChoiceMenu 重算锚点依赖 anchorBox 仍 attached 且具有尺寸；若锚点所在行在旋转中被卸载/移出可布局树，则回退到打开时锚点矩形。本阶段已验证同一页面旋转与选项选择，未覆盖极端布局切换/快速连续旋转。
7. 全量 analyze 含 367 条存量 info/warning（80 warning/287 info，0 error）；本阶段新增文件无新增 error，未清理存量。
8. 构建 2574 前的 build 2573 曾用于初轮真机排查并发现 AppShell 无 Scaffold 时 IME Padding 缺失，随后修复并重建 2574；最终证据全部来自 2574，2573 的旧截图不纳入验收。

## 9. 证据与提交

- 源码提交：`61352539509e660d486c53e8329844c0c492552c` — `feat(p14-g): adapt search hero and menus to compact windows`，显式暂存 4 个文件（修改 `lib/ui/search/search_view.dart`、`lib/ui/discover/immersive_hero.dart`、`lib/ui/widgets/choice_menu.dart`，新增 `test/p14_g_adaptive_test.dart`；4 files changed, 1006 insertions(+), 122 deletions(-)）。未包含任何 P9/P10 文件。
- 证据索引：`docs/evidence/p14/README.md`；P14-G 证据文件（含 png/xml/log/status/manifest）位于 `docs/evidence/p14/p14g_*` 与 `docs/evidence/p14/p9_protected_sha256_check_p14g_*.txt`；完整日志仅保留在 `_p13` 本地，不进入仓库。
- 自动化与真机日志见 `docs/evidence/p14/p14g_test7.log`、`p14g_regression2.log`、`p14g_analyze_targeted3.log`、`p14g_analyze_full_final.log`、`p14g_build_2574.log`、`p14g_build_2574.status.txt`、`p14g_2574_logcat_summary.txt`。
- P9 保护：源码提交前 27 MATCH / 0 DIFF（`p9_protected_sha256_check_p14g_precommit.txt`）；源码推送后 27 MATCH / 0 DIFF（`p9_protected_sha256_check_p14g_after_source_push.txt`）。
- 文档/证据提交：`ce2b9c7f19d8e97be79a65753bcae3510b1e737c` — `docs(p14-g): add adaptive migration report and device evidence`，显式暂存 37 个文档/证据文件；推送 `origin/main`（`6135253..ce2b9c7`）。推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `ce2b9c7f19d8e97be79a65753bcae3510b1e737c`；P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14g_after_push.txt`）；记录见 `docs/evidence/p14/p14g_sync.txt`。
- 本阶段只以已验收的 build 2574 作为最终验收依据；worktree 中既有 P9/P10 修改保持未暂存、未提交。
