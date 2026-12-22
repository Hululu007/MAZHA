# MAZHA-P10-A-DOCK-INSETS-CORRECTION-R3

> 范围：只改 **Dock 布局约束与 Insets 计算**。Dock 的视觉、图标、尺寸、圆角、背景、选中态、动画、触觉、页面切换行为，以及内屏右侧位置 / 外屏底部位置均未改动（`lib/ui/navigation_dock.dart` 仅新增 1 个只读静态计算函数；P9 未提交的长按镜片改动保留原样，不进入本阶段提交）。
>
> 依据：`docs/MAZHA-P10-DOCK-AUDIT.md`（P10 只读审计报告，未改）。

## 0. 结论摘要

| # | 事项 | 结论 |
|---|---|---|
| 1 | 内屏右侧竖向悬浮 Dock · 页面零 Dock 避让/零 Dock gutter/零 DockTrailingInset | **PASS**（源码 + 17 个相关测试文件 + Fold6 真机） |
| 2 | 外屏底部横向 Dock · Shell 统一底部占位（Dock 本体 + 边距 + 阴影，与系统手势区取较大值、不相加） | **PASS**（真机最后一项完整显示在 Dock 上方） |
| 3 | 内外屏切换后 Dock 形态跟随刷新（外→内→外） | **PASS**（修复 `AppShell` 未在换屏后重查 fold snapshot 的缺陷；新增回归测试） |
| 4 | 播放器全屏/横屏独立于普通页面 Dock | **PARTIAL**：外屏播放自动横屏全屏、控制栏显隐、退出 = PASS；内屏竖屏播放/控制栏 = PASS；**内屏横屏全屏 NOT TESTED**（无法用 adb 触发内屏横屏，见 §E） |
| 5 | 自动化：analyze / 定向测试 / APK 构建 | **PASS**：analyze lib 0 error；相关 17 个测试文件 +79 passed；APK 2498 41,143,848 B 构建并安装 |
| 6 | 独立提交 + push origin/main + 三方核验 | 见 §H（回填） |

## A. 开工基线及 P9 保护结果

**PASS**

| 项 | 实测 |
|---|---|
| 分支 | `main`，remote `https://github.com/zuopie2024/MAZHA.git` |
| HEAD | `0c142043793e1518ad24650dd8bd66ad46381736` |
| origin/main | `0c142043793e1518ad24650dd8bd66ad46381736` |
| ls-remote origin refs/heads/main | `0c142043793e1518ad24650dd8bd66ad46381736` |
| worktree（开工时） | 25 行 = 23 行 P9 WIP + 2 个未跟踪的 P10 只读审计报告（`docs/MAZHA-P10-DOCK-AUDIT.md`、`docs/MAZHA-P10-FONGMI-KERNEL-AUDIT.md`） |
| verify_p9.ps1（开工时） | `files=27 same=24 diff=3`（DIFF：MainActivity.kt、ref_player_stage.dart、player_stage.dart）；`aheadBehind=0 0` |
| verify_p9.ps1（R3 修改后、提交前） | `files=27 same=23 diff=4`——新增第 4 个 DIFF 是 `lib/ui/navigation_dock.dart`：P9 的 +28/-12 长按镜片改动仍在，外加 R3 新增的 `bottomReservedHeightOf` 7 行（该函数以单独 blob 进入本阶段提交，P9 hunk 不进提交） |
| worktree（R3 提交前） | 42 行：23 行 P9 WIP + 2 份 P10 报告 + R3 的 6 个修改测试 / 2 个新测试 / 1 个删除 / 7 个仅 R3 的修改源文件 + 1 个混合文件（navigation_dock.dart）+ 证据目录 |

- 开工时基线与审计基线一致，未发现需清理的意外差异。
- 两份 P10 审计报告保留（未改、未提交）。
- 所有 23 行 P9 WIP（含 `android/app/build.gradle.kts`、`MainActivity.kt`、`navigation_dock.dart`、`ref_player_stage.dart`、`player_stage.dart`、`ScrubPlayerBridge.kt` 等）保持原样，且 **未进入本阶段任何提交**。
- 工作区新增/修改的文件全部属于 R3 或其证据/文档。

## B. 内屏 Dock 布局整改

**PASS**

原则：内屏竖向悬浮 Dock 仍是浮层，不参与页面内容布局；页面内容保持原宽、可延伸到 Dock 下方并被其覆盖（这是内屏的预期设计）。

### 布局策略（单一来源）

- `lib/ui/shell/app_shell.dart:63-67`：`verticalDockFor({innerDisplay, width, navMode}) => innerDisplay && width >= kFloatingDockMinWidth(600) && navMode != 'horizontal'`（沿用既有窗口尺寸 + 折叠探测判定，未用机型/固定分辨率/displayId）。
- `lib/ui/shell/shell_inset.dart:35-41`：`shellPageBottomInset(context, {required bool floatingDock})` → `floatingDock ? shellBottomInset(context) : shellHorizontalDockInset(context)`（内屏只返回系统 `MediaQuery.padding.bottom`，不含任何 Dock 高度）。
- `lib/ui/shell/app_shell.dart:324-329`：页面链 `BottomInsetScope(inset: shellPageBottomInset(context, floatingDock: floating))`；**移除了 `DockGutterScope` 注入**，页面宽度与滚动范围不再因 Dock 改变。
- `lib/ui/shell/shell_inset.dart:50-52`：`shellTailGap(context, {contentGap = 0})` 改为 `contentGap + (BottomInsetScope.maybeOf(context) ?? shellBottomInset(context))` —— 读 Shell 安装的单一来源，不再叠加原始系统 bottom（壳外路由回退系统安全区）。

### 内屏页面的局部避让清理（全部删除，改为原本固定边距）

| 消费点 | 改动前 | 改动后 |
|---|---|---|
| `lib/ui/history/history_card.dart:213` | `EdgeInsets.fromLTRB(10, 10, 10 + DockGutterScope.of(context), 10)` | `const EdgeInsets.all(10)` |
| `lib/ui/mine/mine_view.dart:527`（状态卡内容） | `DockTrailingInset(child: Padding(16,12,16,12,...))` | 直接 `Padding(EdgeInsets.fromLTRB(16,12,16,12), ...)`；卡片背景仍全宽延伸到 Dock 下方 |
| `lib/ui/mine/mine_view.dart:842`（设置行） | 右侧 `12 + gutter` | `const EdgeInsets.fromLTRB(14, 10, 12, 10)` |
| `lib/ui/mine/mine_row.dart:94` | `16 + gutter` | `const EdgeInsets.fromLTRB(16, 10, 16, 10)` |
| `lib/ui/home/home_view.dart:770`（SectionHeader） | 右侧 `gutter > 0 ? gutter + 20 : 16` | `const EdgeInsets.fromLTRB(16, 18, 16, 10)`；尾部 trailing 用 `?trailing` |
| `lib/ui/home/home_view.dart:1390` | `NavigationDock.insetOf(context)` | `shellTailGap(context) + 12`（不再依赖 Dock 细节） |

- 删除 `lib/ui/widgets/dock_trailing_inset.dart`；`lib/ui/inherited.dart` 删除整个 `DockGutterScope` 类（并新增 `BottomInsetScope.maybeOf`）。
- 静态回归守卫（`test/p5_vod_explore_r4_3_test.dart:764-782`）断言 home/mine/history 等文件不再出现 `DockGutterScope` / `DockTrailingInset`。
- 页面原本与 Dock 无关的 Padding/SafeArea/MediaQuery 处理未改；未把局部 83dp 换成另一个数字，也未增加页面宽度补偿。
- 内屏真机前后对比（见 §G）：`before_inner_03_history.png`（28% 右推，右侧大幅空白）vs `after_inner_history.png`（28% 靠右，卡片全宽；Dock 悬浮覆盖在右下区域）；`before_inner_05_mine.png` vs `after_inner_mine.png`（状态卡数值/设置行值回到右侧，Dock 正常覆盖内容）；首页/发现页打底相同。页面宽度、卡片宽度、网格列数未因 Dock 改变。

## C. 外屏 Dock 布局整改

**PASS**

### 单一来源占位公式

- `lib/ui/navigation_dock.dart:503-504`（仅新增 1 个只读静态方法）：

```dart
static double bottomReservedHeightOf(BuildContext context) =>
    _shadowRoom + heightOf(context) + _bottomMarginOf(context);
```

- 含义：`_shadowRoom = 8`（阴影预留）+ `heightOf(context) = 62 + textScale.scale(10) - 10`（横栏本体高度）+ `_bottomMarginOf(context) = max(21, MediaQuery.paddingOf(context).bottom)`（Dock 与屏幕底边的距离，已包含系统 bottom inset 的较大值）。
- `textScale=1` 且 Fold6 外屏 `padding.bottom`（导航条 39px≈14.9dp）时：`8 + 62 + 21 = 91dp`；文字放大到 1.5 时 `8 + 67 + 21 = 96dp`。系统手势安全区若高于此值则取手势区（`max`，非相加）。
- `lib/ui/shell/shell_inset.dart:24-30`：`shellHorizontalDockInset(context) = math.max(NavigationDock.bottomReservedHeightOf(context), MediaQuery.systemGestureInsetsOf(context).bottom)`。
- `lib/ui/shell/app_shell.dart:324-329`：外屏（`floating == false`）时 `BottomInsetScope` 安装 `shellHorizontalDockInset(context)`；所有主 Tab 页面末尾通过 `shellTailGap(context, ...)` 读取这个单一来源，**不再每个页面重复实现 Dock 高度/阴影占位，也不重复叠加 SafeArea 或 MediaQuery.padding**。
- 普通页面（Home/Discover/History/Search/Mine/详情/直播等）原有尾部 `shellTailGap` 均自动获得外屏 Dock 占位；不需要逐个页面改 Padding。

### 外屏真机验证

- 对照截图：`before_outer_06_home_bottom.png`（最后一张「电视剧榜单」卡片被底部 Dock 覆盖、残缺）vs `after_outer_home_bottom.png`（最后一张卡片完整位于 Dock 上方，Dock 下方保留必要的系统手势带）；`before_outer_10_mine_bottom.png` vs `after_outer_mine_bottom.png`（Mine 页最后一行完整、底部没有多余大块留白）。
- 其余四页（`after_outer_discover*.png` / `history` / `search` / `mine` / `home`）均通过底部滚动与静止截图核对；`after_2497_outer_home_bottom.png`、`after_2498_outer_home_bottom.png` 为 2497/2498 APK 复验。
- 外屏内容滚动到最底部时最后一项完整显示在 Dock 上方：Home（电视剧榜单卡片）PASS；Mine（关于 MAZHA 行 + 底部安全区）PASS；History/Search 内容不足一屏，底部占位未造成多余大块空白 PASS。

## D. 局部 Gutter 和 Insets 清理清单

**PASS**（最终源码 grep：`DockGutterScope` / `DockTrailingInset` 仅在注释与测试的否定断言中出现，生产代码 0 处消费）

| 文件 | 变更 |
|---|---|
| `lib/ui/shell/shell_inset.dart` | 新增 `shellHorizontalDockInset`、`shellPageBottomInset`；`shellBottomInset` 保持系统语义；`shellTailGap` 改读 `BottomInsetScope.maybeOf ?? shellBottomInset` |
| `lib/ui/inherited.dart` | 删除 `DockGutterScope`；新增 `BottomInsetScope.maybeOf`（无 scope 返回 null；`of` = maybeOf ?? 0） |
| `lib/ui/widgets/dock_trailing_inset.dart` | **删除** |
| `lib/ui/history/history_card.dart` | 去 Dock gutter；`Padding(const EdgeInsets.all(10))`；顺带去掉未使用的 `widgets.dart`/`surface.dart` import |
| `lib/ui/home/home_view.dart` | SectionHeader 去 gutter；`_NoSubscription` 底部 `shellTailGap + 12`（不再 `NavigationDock.insetOf`）；移除 `navigation_dock.dart` import；`if (trailing != null)` → `?trailing` |
| `lib/ui/mine/mine_row.dart` | 去 gutter，固定 `EdgeInsets.fromLTRB(16,10,16,10)`；注释更新 |
| `lib/ui/mine/mine_view.dart` | 状态卡去 `DockTrailingInset`（内容 Padding 16,12,16,12）；设置行去 gutter（right 12）；移除 unrelated imports |
| `lib/ui/shell/app_shell.dart` | 去 `Padding(EdgeInsets.zero)` 与 `DockGutterScope`；`BottomInsetScope(inset: shellPageBottomInset(context, floatingDock: floating))`；新增折叠刷新（§E/§H） |
| `lib/ui/navigation_dock.dart` | **仅新增** `bottomReservedHeightOf`（7 行含注释）；P9 既存改动不动 |
| `test/p11_dock_gutter_test.dart`、`test/p11_section_header_gutter_test.dart`、`test/p11_mine_row_gutter_test.dart` | 旧「强制 gutter 移动」契约改为「内屏零避让、保持原右边距」 |
| `test/p5_vod_explore_r4_1_test.dart`、`test/p5_vod_explore_r4_3_test.dart`、`test/r1_1_mine_redesign_test.dart` | 去掉 `DockGutterScope` 用例/参数；新增 Shell 底部占位单源断言与静态守卫 |
| `test/p10_r3_dock_inset_policy_test.dart`（新） | 7 组纯策略测试（91dp / 96dp / 手势 max / 内屏 14.9dp / tail 单源 / verticalDockFor / 静态守卫 + 删除文件） |
| `test/p10_r3_shell_fold_refresh_test.dart`（新） | mock `m3catvod/fold_probe` 快照 + metrics 变化，验证 `NavigationDock.axis` 横→竖→横 |

### 顺手修复：内外屏切换后 Dock 形态不刷新（R3 范围内，布局策略）

- 真机现象：`cmd device_state state 0`（外屏，底部横栏）切到 `state 3`（内屏）后仍保持横栏，因为 `AppShell` 只在打开时取一次 fold snapshot，事件流未再发送新布局。
- 修复（`lib/ui/shell/app_shell.dart:77-176`）：`_AppShellState` 混入 `WidgetsBindingObserver`，`didChangeMetrics()` 与 `didChangeAppLifecycleState(resumed)` 调用 `_scheduleFoldRefresh()`（120ms 防抖 Timer）→ `_refreshFold()` 重新 `snapshot` 并 `_applyFold`；dispose 移除 observer 与 timer。仅改判断时机，未改 Dock 视觉/动画/命中。
- 真机复验：`after_2497_inner_from_outer_scrolled.png`（外→内后立即恢复右侧竖挂）、`after_2497_inner_after_switch_back.png`（横屏窗口下仍为竖挂）、`after_2498_inner_home.png` / `after_2498_inner_again.png`（最终 2498 APK，内屏竖挂）；`after_2498_outer_home.png`（外屏横栏）。回归测试 `p10_r3_shell_fold_refresh_test.dart` 通过。

## E. 播放器特殊场景验证

**PARTIAL**

| 场景 | 结果 | 证据 / 说明 |
|---|---|---|
| 内屏竖屏播放 | **PASS** | 从观看记录卡片进入 `PlayerView`；`after_player_inner_portrait_controls.png`（真实影片画面 + 顶部胶囊 + 底部进度 14:10/-33:25 + 手势条上方控制布局）；`after_player_inner_portrait_controls_hidden.png`（控制层自动隐藏） |
| 内屏横屏全屏 | **NOT TESTED** | 尝试 `wm user-rotation lock 1`、`wm set-ignore-orientation-request true`、`wm size 2160x1856` 均未让内屏旋转（`screencap` 始终 1856×2160）；当前 v2 播放器 UI（`RefPlayerStage`）没有可点的全屏切换按钮；无物理翻折/传感器注入手段 → 如实标 NOT TESTED |
| 外屏播放 | **PASS** | 外屏打开同一记录自动进入横屏 2376×968；`after_player_outer_controls.png`（视频画面 + 全控制）、`after_player_outer_controls_hidden.png`（隐藏后真实画面） |
| 全屏进入/退出 | **PARTIAL** | 外屏自动横屏全屏为 PASS；退出（系统返回）返回历史页 PASS（`after_player_outer_exit.png`，返回后窗口保持 2376×968 横放，系统/应用方向既有行为）；内屏主动进入横屏全屏未验证 |
| 控制栏显示/隐藏 | **PASS** | 内屏竖屏：点击表面显示、约 2.8s 自动隐藏（before/after 两张）；外屏：同样有 controls 与 controls_hidden 两张 |
| 控制栏系统手势区 | **PASS** | `after_player_inner_portrait_controls.png` 与 `after_player_outer_controls.png` 中底栏控件位于手势条上方，未与 Dock 占位冲突 |
| 播放器是否受普通页面 Dock 占位影响 | **PASS（源码）** | `PlayerView` 是独立 route，不在 `AppShell` 的 `BottomInsetScope`/`DockGutterScope` 子树内；`lib/ui/player/**` 零改动（git diff 中无 player 文件属于 R3） |

> 播放器文件（`lib/ui/player/**`）本阶段未改任何一行。`ref_player_stage.dart` / `player_stage.dart` 的 diff 均为既有 P9 WIP，不在本次提交。

## F. 自动化测试及构建结果

**PASS**

| 项 | 结果 |
|---|---|
| `flutter analyze --no-pub lib`（最终，2498 源码） | **0 errors / 90 warnings / 292 infos（382 issues）**；均为既有问题。R3 修改文件的 warning 仅既有 `lib/ui/shell/app_shell.dart:520 unused_field '_glyphs'` |
| R3 修改/新增文件的针对性 analyze | 新增/改动的测试与源文件无新增 warning/error；`history_card.dart` 仅余既有 `unawaited_futures` info，`home_view.dart` 仅既有 unnecessary_import info |
| 定向测试（最终，17 个文件） | **+79 All tests passed!**：`p10_r3_dock_inset_policy`、`p10_r3_shell_fold_refresh`、`p11_dock_gutter`、`p11_section_header_gutter`、`p11_mine_row_gutter`、`p11_shell_inset`、`p11_dock_policy`、`p11_mine_row_narrow`、`p11_mine_hero_metrics`、`p2_bottom_inset_single_source`、`p9_1_tail_and_overlay`、`p9_1_badge_and_immersion`、`p5_vod_explore_r4_1`、`p5_vod_explore_r4_3`、`r1_1_mine_redesign`、`p3_shell_keepalive`、`history_card_test` |
| 全量 `flutter test --no-pub`（折叠修复前后、最终 lint 调整前） | `+2719 ~9 -29`；29 条失败均为既有环境失败（`quickjs_c_bridge.dll` 缺失，基线同 29 条：`+2713 ~9 -29`）。注：全量在最终「去掉 history_card 两个未用 import + home_view ?trailing + 新测试 lint」之前跑过；定向 17 文件在 lint 调整后重跑通过 |
| APK 构建 | 2496（无折叠刷新）→ 2497（含折叠刷新）→ **2498（最终代码）**；命令 `flutter build apk --release --no-pub --build-number 2498`，产物 `build/app/outputs/flutter-apk/app-release.apk` |
| APK 2498 | **41,143,848 B**，构建时间 2026-12-22 21:23:37，**SHA-256 `621D7D705DA4D7F2E95EB8F11FC3474C293C798A89214C6AA7F84E78A9BE6377`**；`adb install -r` Success；`dumpsys package` versionCode=2498 |
| APK 2497（中间验证） | 41,143,840 B，SHA-256 `AE6E583893B276636DAA0D9EC18A0902DA8CAACF40F60FCA5EA31EFD4429B734`（用于 2497 系列真机截图） |
| APK 2496（首次安装成功） | 41,133,812 B，SHA-256 `23DFD4F7FA2DC4BE7B3FD28A70D0DB7498E9CA87D9829B775CB6262D2F8104B8` |
| 首版失败记录 | 默认 versionCode=1（pubspec `0.1.0+1`）在设备已有 2495 时被系统拒绝（version downgrade）；改用 `--build-number` 解决。首版 2495 是既有 APK 版本号 |

构建输出中的 KGP/Flutter warning（`applies the Kotlin Gradle Plugin...`）为既有警告，不影响构建成功；PowerShell 将其 stderr 计为非零退出码，但 Gradle 输出 `√ Built ... (39.2MB)`。

## G. Fold6 真机截图和录屏证据

设备：Samsung Galaxy Z Fold6 `SM-W9025`，序列号 `RFCX61NMQQM`，Android 15，420dpi（2.625）。  
内屏：1856×2160 px = 707.0×822.9dp；外屏：968×2376 px = 368.8×905.1dp。  
切换方式：`adb shell cmd device_state state 3`（展开/内屏）与 `state 0`（折叠/外屏）——为系统 DeviceStateManager 驱动的**真实内/外屏显示切换**，非物理合盖；内/外屏截图为 `screencap` 原生分辨率（1856×2160 / 968×2376）。  
**未使用模拟器或合成截图**；所有截图来自上述 Fold6 实机。

### 清理后的最终证据：`docs/evidence/p10_r3/`（53 个文件 = 51 PNG + 2 MP4）

**内屏 before（旧 APK 2495 / 未应用 R3）**：
`before_inner_01_home.png`、`before_inner_02_discover.png`、`before_inner_03_history.png`（28% 被推离右缘，卡内右侧空白）、`before_inner_04_search.png`、`before_inner_05_mine.png`（状态卡/设置行右侧被推左）。

**内屏 after（APK 2497/2498 系列）**：
`after_inner_home.png`、`after_inner_home_bottom.png`、`after_inner_discover.png`、`after_inner_discover_bottom.png`、`after_inner_history.png`、`after_inner_history_bottom.png`、`after_inner_search.png`、`after_inner_search_bottom.png`、`after_inner_mine.png`、`after_inner_mine_bottom.png`；以及 2498 最终冒烟 `after_2498_inner_home.png`、`after_2498_inner_again.png`。

**外屏 before（旧 APK 2495）**：
`before_outer_01_home.png`、`02_discover`、`03_history`、`04_search`、`05_mine`、`06_home_bottom.png`（最后卡片被 Dock 遮住）、`07_discover_bottom.png`、`08_history_bottom.png`、`09_search_bottom.png`、`10_mine_bottom.png`。

**外屏 after（APK 2497/2498）**：
`after_outer_home.png`、`after_outer_home_bottom.png`（最后卡片完整在 Dock 上方）、`after_outer_discover.png`、`after_outer_discover_bottom.png`、`after_outer_history.png`、`after_outer_history_bottom.png`、`after_outer_search.png`、`after_outer_search_bottom.png`、`after_outer_mine.png`、`after_outer_mine_bottom.png`；以及 `after_2497_outer_home.png`、`after_2497_outer_home_bottom.png`、`after_2498_outer_home.png`、`after_2498_outer_home_bottom.png`。

**切换为竖挂/横栏证据**：
`after_2497_inner_from_outer_scrolled.png`、`after_2497_inner_after_switch_back.png`（横向窗口内仍竖挂）、`after_2497_outer_home.png`。

**播放器证据**：
`after_player_inner_portrait.png`（进入时缓冲含 HUD）、`after_player_inner_portrait_controls.png`（真实画面+控制栏）、`after_player_inner_portrait_controls_hidden.png`（隐藏后）、`after_player_inner_exit.png`；`after_player_outer_landscape.png`（缓冲中控制栏）、`after_player_outer_controls.png`、`after_player_outer_controls_hidden.png`、`after_player_outer_exit.png`（退出后历史页横屏）。

**录屏证据**（MP4，ftyp/moov/mdat 结构有效，`screenrecord` 真机采集）：
- `r3_inner_dock.mp4`（77,362 B，约 12s：内屏首页滚动触发竖 Dock 折叠/展开与页面切换尝试）
- `r3_outer_dock.mp4`（16,818 B，约 9s：外屏底部横栏与滚动到底部）
> 录屏只作动态佐证；关键断言以原始 PNG 截图与自动化测试为准。内屏播放最早一帧 `after_player_inner_portrait.png` 是缓冲瞬间（画面为纯色但 HUD 完整），真实画面见 `after_player_inner_portrait_controls.png`。

**设备还原**：验证结束后恢复 `wm size reset`、`wm set-ignore-orientation-request false`、`wm user-rotation free`、`accelerometer_rotation=1`、`user_rotation=0`；最终停留在内屏（state 3）、APK 2498、首页。未改动用户订阅源/播放源/观看记录内容（播放测试只推进了既有记录「多喜一家人」进度并写回 30%）。

## H. Git 提交、推送和远端核对

**PASS**

- 功能提交：`e09113ad4fb3275cef33ffb2231d0783c745ff38`（标题 `MAZHA-P10-A-DOCK-INSETS-CORRECTION-R3`），`71 files changed, 719 insertions(+), 252 deletions(-)`：
  - R3 源文件 7 个修改（history_card、home_view、inherited、mine_row、mine_view、app_shell、shell_inset）+ 1 个删除（`lib/ui/widgets/dock_trailing_inset.dart`）
  - 混合文件 `lib/ui/navigation_dock.dart`：以 HEAD 版 + R3 helper 组成新 blob `02857362b9bbdea3cc693a0fb52e4aee4441ffac` 入索引；提交 diff 仅 `bottomReservedHeightOf` 一处，**不含** P9 的 +28/-12 长按镜片 hunk
  - 测试 8 个：6 个修改（p11_dock_gutter、p11_mine_row_gutter、p11_section_header_gutter、p5_vod_explore_r4_1、p5_vod_explore_r4_3、r1_1_mine_redesign）+ 2 个新增（p10_r3_dock_inset_policy、p10_r3_shell_fold_refresh）
  - 证据 53 个文件（51 PNG + 2 MP4）与交付文档 1 份
  - **未包含**任何 `android/**`、P9 文档/测试/桥接文件、两份 P10 报告
- 提交方式：只用逐文件 `git add --`（禁用 add -A / add . / reset / clean）；`navigation_dock.dart` 走 `git hash-object -w` → `git update-index --add --cacheinfo 100644,<blob>,lib/ui/navigation_dock.dart`。
- 推送：`git push origin main` → `0c14204..e09113a  main -> main`（PowerShell 将 git 进度输出记为 stderr，非失败；随后远端回查一致）。
- 功能提交后核对：`HEAD = origin/main = git ls-remote origin refs/heads/main = e09113ad4fb3275cef33ffb2231d0783c745ff38`；`ahead/behind = 0 0`。
- 功能提交后工作区：`git status --short` **25 行** = 10 个 P9 已修改文件 + 13 个 P9 未跟踪文件/目录 + 2 个未跟踪的 P10 审计报告（即 23 行 P9 WIP + 2 报告）。
- 功能提交后 `verify_p9.ps1`：`files=27 same=23 diff=4`（DIFF：MainActivity.kt、ref_player_stage.dart、player_stage.dart 为既有 P9；`lib/ui/navigation_dock.dart` 因 R3 helper 进入 HEAD，对基线 manifest 呈 DIFF）。工作区 `git diff HEAD -- lib/ui/navigation_dock.dart` 仍为 `28 insertions(+), 12 deletions(-)` 的 P9 长按镜片 hunk（`_dropLift(force: true)`、`_held = false`、`onLongPress: null` 均原样保留）；工作树文件 = HEAD 中 R3 helper + 未提交 P9 改动，二者互不混入提交。
- 回填提交：随后用仅改动本文件的 docs-only 提交记录本节（提交 SHA 见会话交付报告与 `git log`）；回填提交推送到 origin/main 后最终三方核对结果为 HEAD=origin/main=ls-remote，ahead/behind=0 0，工作区仍为上述 25 行。

## I. 未完成事项、风险及后续建议

**未完成/未验证**
1. **内屏横屏全屏** — NOT TESTED。原因：adb `wm size`/`user-rotation` 均未能使内屏旋转；当前 v2 播放器 UI（`RefPlayerStage`）中未见可点的全屏切换入口；无物理折叠翻转/传感器注入手段。建议下一轮在真机手动展开屏横持验证；如 UI 需全屏入口，可列为独立播放器任务（本阶段禁止改播放器 UI）。
2. **外屏退出横屏全屏后，底页保持横屏** — 既有方向交互，非本阶段改动（进入全屏时锁 landscape，退出后回到页面仍横屏，系统旋转锁保持）。未列为本次缺陷。
3. **全量 flutter test 在最终 lint 小改后未重跑**（仅定向 17 文件重跑 79 PASS）；29 条既有 quickjs 环境失败与 R3 无关。

**风险**
- `shellHorizontalDockInset` 使用 `MediaQuery.systemGestureInsetsOf(context).bottom`：在非常规系统（手势区为 0 或异常大）下取 `max(91dp, 手势)`；若后续 Dock 高度/间距改变，`bottomReservedHeightOf` 会自动同步，避免硬编码漂移。
- `NavigationDock.bottomReservedHeightOf` 依赖 textScale；大字号下外屏底占位自动增大（1.5× → 96dp），已由单测覆盖。
- `AppShell` 增加 `WidgetsBindingObserver` 与 120ms 防抖 Timer；仅在窗口 metrics/恢复前台触发，开销可忽略；didChangeMetrics 在折叠态变化时刷新，避免内外屏 Dock 形态错配。
- 证据截图 `after_inner_history.png` 与 `_bottom` 相同（仅一条记录，无法滚动），已保留同名两份用于页面对照；录屏码率低，仅作动态旁证。

**未改动确认**：FongMi 内核、JavaScript/Python 爬虫、播放器解码引擎/音轨字幕/UI、主题配色、其他页面视觉设计均未修改；`lib/ui/player/**` 的 diff 全为既有 P9 WIP。版本/依赖未升级。
