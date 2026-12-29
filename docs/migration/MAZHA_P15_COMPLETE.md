# MAZHA P15 COMPLETE — MaterialGlass 组件生产化与 Lumora 页面体验接入

日期：2026-12-29
阶段目标：在 MAZHA 既有架构上移植 MaterialGlass 玻璃组件与 Lumora Discover / Details / Search 体验，保留既有底部导航、源管理、播放器架构、Spider/Guard、网盘、元数据缓存与用户状态。
基线 HEAD：`2708ad06a93cb0e0cac55ad63dfa6745cc1cad2f`（P14 收口）

> 后续更新：P15-FINAL-R1 已修复本报告记录的部分限制（候选区 TMDB 异常、Discover 年份/类型筛选、搜索页结果长按径向），并新增视频过滤与三页面差距审查，见 [MAZHA_P15_FINAL_R1.md](MAZHA_P15_FINAL_R1.md)。本报告保留 P15（build 2593）时点的历史验收状态。

## 0. 结论摘要

| 主题 | 结果 | 说明 |
|---|---|---|
| A 参考研究 | PASS | 阅读 MaterialGlass 文档/源码与 Lumora 页面，登记许可与边界，未复制参考仓库源码或资源 |
| B MaterialGlass 组件 | PASS | 组件库（IconButton/ButtonGroup/FloatingToolbar/SplitButton/FabMenu/RadialMenu/MediaControls）与动效层落地，按压/收角/展开弹簧/减少动效/焦点/语义完整，测试覆盖 |
| C 页面接入 | PASS | Discover 固定搜索栏 + FAB 快捷菜单 + 模块/候选卡长按径向菜单；Detail 顶栏玻璃圆钮；Search 输入框玻璃 |
| D 播放器与真实视频 | PASS | 最终 2593 完成真实 B 站播放；播放器 HUD 沿用 P9 架构并更新按压 1.12×/收角；MediaControls 为独立组件，不替换 P9 HUD |
| E 状态、无障碍、动效 | PARTIAL | 组件测试覆盖语义/48dp/200% 字号/减少动效/离环取消；真机验证 200% 字号 Discover；TalkBack、减少动效开关真机未测 |
| F Fold6 / 自适应 | PARTIAL | 内屏 707×822.9dp、外屏 368.8×905.1dp、200% 字号内屏实测；Theme Center 高质量→关闭→高质量实测（实色回退）；分屏/铰链态未测，低端设备未覆盖 |
| G 许可审查 | PASS | 见 `MAZHA_P15_LICENSE_AUDIT.md`；MaterialGlass 为 MIT，本地 Lumora 副本为非目标 GPL-3.0 仓，P14-B 目标上游为 PolyForm Noncommercial 1.0.0 |
| H 测试 / 分析 / 构建 | PASS | P15 组件+集成 18 通过；9 文件回归 75 通过；HUD/MaterialGlass 6 文件 124 通过；analyze 19 条既有 info/warning、0 error；release 2593 构建成功 |
| I 真机证据 | PARTIAL | 内屏 Discover/FAB/搜索栏/径向菜单/Detail/真实视频/Search；外屏 Search/Discover/FAB；200% 字号；玻璃关闭回退；分屏与部分无障碍项未测 |
| J 交付文档 | PASS | 本报告、许可审查、`docs/evidence/p15/` 日志与截图 |
| K P9 保护 | PASS | P9 27 文件 SHA 全部匹配（P9_MATCH=27，P9_DIFF=0）；P9/P10 WIP 保留且未暂存 |

## 1. 实现范围与文件

### 1.1 新增代码

| 文件 | 内容 |
|---|---|
| `lib/ui/material_glass_motion.dart` | `MaterialGlassMotion` 常量（pressScale=1.12、releaseThreshold=0.75、travelMergeRadius=60）；`pressCorner` 高度步点、`pressScale/growth/travelBell`；`pressPhysics/releasePhysics` 使用 `ExpressiveSpringProfile`；`MaterialGlassPress`（AnimationController + SpringSimulation，按指针速度延续、0.75 释放阈值、键盘 Enter/Space、焦点、语义、触觉、减少动效）；`MaterialGlassPressSurface`（≥48dp 命中、视觉尺寸、圆角 morph、按压缩放、选中薄膜、焦点环） |
| `lib/ui/material_glass_components.dart` | `MaterialGlassButtonSize`；`MaterialGlassIconButton`；`MaterialGlassButtonGroup`；`MaterialGlassFloatingToolbar`；`MaterialGlassSplitButton`；`MaterialGlassFabMenu`；`MaterialGlassRadialMenuItem` / `showMaterialGlassRadialMenu`；`MaterialGlassMediaControls`。所有玻璃表面经既有 `MaterialGlass`（tinted `LiquidGlass` 或实色回退）绘制，不铺滚动内容 |
| `test/p15_material_glass_test.dart` | 13 条组件测试：PressShape 数学、语义/48dp、按压与快速释放阈值、Reduce Motion、选中/禁用、Toolbar/ButtonGroup、SplitButton、FAB 展开与选择、Radial 最近项/离环取消、玻璃 tint 断言、200% 字号、MediaControls 暂停收起/播放展开 |
| `test/p15_discover_integration_test.dart` | 5 条生产集成测试：FAB 快捷菜单、垂直 dock 避让、候选卡长按径向菜单、Discover 搜索栏避让状态栏、TMDB 模块卡长按径向菜单 |

### 1.2 页面与壳层接入

| 文件 | 改动 |
|---|---|
| `lib/ui/discover/discover_view.dart` | 搜索打开时固定 `DiscoverSearchBar`（顶部用 `MediaQueryData.fromView(View.of(context)).padding.top` 与 `SafeArea` 取实际状态栏 inset，修复搜索栏与状态栏重叠）；FAB 快捷菜单（搜索/刷新/元数据设置），在垂直 dock 场景右移 `NavigationDock.verticalInsetOf(context)+24`；`_showCandidateActions` 以卡片中心为锚点、clamp 到视口 72dp，打开径向菜单（查看详情/搜索同名/刷新推荐） |
| `lib/ui/discover/discover_explorer.dart` | `DiscoverCandidateGrid` 可选 `onLongPress` 透传到 `MotionPressable`；搜索框改 `MaterialGlass` 圆角表面 |
| `lib/ui/discover/discover_candidates.dart` | `DiscoverCandidateSection` 透传 `onLongPress` |
| `lib/ui/discover/discover_modules.dart` | `DiscoverModuleSection` 可选 onLongPress 经 `Builder` 传卡片 context，`_ModuleCard` 接入长按；使 TMDB 模块卡（如热门动漫）可触发径向菜单 |
| `lib/ui/detail/detail_shell.dart` | `DetailTopControls` 的返回/搜索/分享/更多改为 `MaterialGlassIconButton`（私有 `_TopGlassAction`）；滚动区的 `DetailEpisodeRow` 保持原实色表面 |
| `lib/ui/search/search_view.dart` | `_SearchInput` 外壳由实色 `Material` 改为 `MaterialGlass`（`AppRadius.full`），保留 `search-input`/`search-clear` 等 key；搜索结果的 `DiscoverCandidateGrid` 未接长按 |
| `lib/ui/player/stage_v2/ref_hud_buttons.dart` | 非 P9 文件；`_PressScale` 缩放由 0.96 改为 1.12，使用 `MaterialGlassMotion.pressCorner(height)` 做圆角 morph；保留 `_PressScale`、`ExpressiveHaptics.play`、`reduceMotionOf(context)`、`AnimatedScale.duration == Duration.zero`、`clipBehavior: Clip.antiAlias`、`BorderRadius`、`onFocusChange`、焦点 2px `scheme.primary`、hover/splash 等既有守卫 |
| `lib/ui/shell/shell_inset.dart` / `lib/ui/shell/app_shell.dart` | 把 `kFloatingDockMinWidth` 与 `verticalDockFor` 从 `app_shell.dart` 移到 `shell_inset.dart` 并显式 export 保持既有导入；`app_shell` 行为不变；`navigation_dock.dart` 的 P9/P10 WIP 改动未触碰、不暂存 |
| `docs/design-system/MAZHA_M3_ADAPTATION.md` | 新增 D-20：MaterialGlass 生产组件/固定悬浮层偏离登记、回退与许可说明 |
| `docs/design-system/MAZHA_DESIGN_TOKENS.md` | §10.2 登记 P15 组件尺寸/动效/按压几何与径向/媒体控制条参数 |

### 1.3 播放器与渲染架构

- MAZHA 生产视频渲染保持 `lib/ui/player/widgets/player_video_surface.dart` 的 `VideoPlayer(c)` 纹理路径（auto/16:9/4:3 用 `AspectRatio`，fill 用 `FittedBox(BoxFit.cover)`），没有把视频改写成原生 `SurfaceView/TextureView` 嵌入。
- 玻璃 shader 由既有 `LiquidGlass` 在 Flutter 层合成 backdrop 采样，播放器 HUD 玻璃表面来自既有 `PlayerHudSurface`；P15 只改 `ref_hud_buttons.dart` 的按压缩放/收角，`ref_player_stage.dart`、`player_stage.dart` 均为 P9 保护文件，未改动。
- `MaterialGlassMediaControls` 已实现并测过暂停收起/播放展开、语义与减少动效，但未替换 P9 生产 HUD 的播放组（避免破坏 P9 架构与已有真机播放链路）。

## 2. 测试、静态分析与构建

| 项目 | 命令/范围 | 结果 | 证据 |
|---|---|---|---|
| P15 组件+集成 | `flutter test --no-pub test/p15_material_glass_test.dart test/p15_discover_integration_test.dart` | 18 通过 | `docs/evidence/p15/test_summary.txt`、`p15_test_threshold.status.txt` |
| P15 + 相关回归 | 9 文件：p15 组件、p15 集成、p14 discover/search/detail/g_adaptive/closure_r1_material_glass、p10_r3 dock inset policy、p11 dock policy | `+75: All tests passed!` | `docs/evidence/p15/p15_tests_final4.status.txt`、`test_summary.txt` |
| HUD / MaterialGlass 回归 | p5_4_r3/r4/r6/r7、p14_closure_r1_material_glass、p14_h_material_glass | `+124: All tests passed!` | `docs/evidence/p15/test_summary.txt` |
| 定向 analyze | 13 个 P15/页面/壳层/测试文件 | 19 issues，exit 1，**0 error**（全部既有 info/warning：未用 import/局部、`unnecessary_this`、`unawaited_futures`、`use_null_aware_elements` 等） | `docs/evidence/p15/p15_analyze_12.status.txt`、`test_summary.txt` |
| Release 构建 | `flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2593 --no-pub` | BUILD_EXIT=0，Gradle 307.2s，APK 19,816,059 bytes，versionCode 4593 | `docs/evidence/p15/build_2593.status.txt`、`test_summary.txt` |
| APK SHA-256 | — | `66A03FB2BE92F029D84D9028BAA7220B7164996725E1E65F657AFB89F9A08F63` | `build_2593.status.txt` |
| P9 保护核对 | 对比 `docs/evidence/p14_closure_r1/p9_sha256_before.txt` | P9_MATCH=27，P9_DIFF=0 | `docs/evidence/p15/p9_sha256_p15_now.txt` / `.status.txt` |

> 当前环境的 Flutter 不在默认 PATH，命令通过 `D:\dev\flutter\bin\flutter.bat` 执行；adb 通过 `D:\dev\android-sdk\platform-tools\adb.exe` 执行。
> 完整 `*.log` 位于本地 `docs/evidence/p15/`，按 `.gitignore:3`（`*.log`）不纳入版本库；入库证据为 `test_summary.txt`、各 `.status.txt` 与截图。

## 3. Fold6 真机验收

设备：Samsung Galaxy Z Fold6 `SM-W9025`，Android 15，420dpi（2.625×）。
内屏：1856×2160 px（707.0×822.9 dp），展开态 `cmd device_state state 3`。
外屏：968×2376 px（368.8×905.1 dp），折叠态 `cmd device_state state 0`（系统 DeviceStateManager 切换到真实外屏面板，非物理合盖）。

| 场景 | 结果 | 证据（`docs/evidence/p15/`） |
|---|---|---|
| 内屏 Discover 常态 + FAB 避让纵向 dock | PASS | `p15_final_discover.png` |
| 内屏 FAB 展开/收起、3 个玻璃菜单项 | PASS | `p15_final_fab_open.png` |
| Discover 搜索栏固定玻璃表面 + 状态栏避让 | PASS（修复后） | `p15_final_searchbar.png` |
| Discover 模块区真实 TMDB 卡片 | PASS | `p15_final_modules.png` |
| 长按 TMDB 模块卡打开径向菜单 | PASS | `p15_final_radial.png`；离环点击取消后 `p15_final_radial_cancel.png` |
| Detail 顶栏玻璃返回/分享圆钮 | PASS | `p15_final_detail2.png` |
| 真实视频播放 + 生产玻璃 HUD | PASS | `p15_final_play.png`（控制条：返回、顶部工具栏、中央 ±10/暂停、底部锁定/选集）；`p15_final_player1.png`、`p15_final_player2.png`（Bilibili 水印、字幕、画面帧变化） |
| Search 页玻璃搜索输入框 | PASS | `p15_final_search_page.png` |
| 外屏 Search / Discover / FAB 菜单 | PASS | `p15_final_outer_search.png`、`p15_final_outer_discover.png`、`p15_final_outer_fab.png`；外屏自动切为底部横向 dock，三列网格与 FAB 无裁切 |
| 200% 系统字号 Discover | PASS | `p15_final_font200_discover.png`（采样后已恢复 `font_scale=1.0`） |
| 分屏 / 铰链态 | NOT TESTED | P15 未做分屏窗口与铰链/多窗口切换；P14-G 有既有自适应证据 |
| 玻璃开关关闭真机 / 低端设备回退 | PASS（关闭真机；低端设备未测） | Fold6 Theme Center：高质量→关闭→返回 Discover→重新打开 FAB 菜单→恢复高质量。截图 `p15_theme_off.png`（关闭勾选）、`p15_glassoff_discover.png`（dock/FAB 实色）、`p15_glassoff_fab.png`（菜单实色回退）、`p15_theme_restored.png`（高质量恢复）；低端 Android 硬件未覆盖，组件测试覆盖 `forceFallback` 与 `LiquidGlassScope(enabled:false)` |
| TalkBack / 减少动效系统开关真机 | NOT TESTED（组件测试 PASS） | 语义 tap/selected、焦点、Reduce Motion 由 widget 测试覆盖 |
| 性能 / 热 / 低刷新率采样 | PARTIAL | `dumpsys SurfaceFlinger --latency` 采到 Discover FAB 展开 spring 动画 122 帧 / 1.108s：呈现延迟 avg 16.04ms / max 21.70ms，相邻帧间隔 p50 8.33ms / max 41.66ms，1 次 >25ms（120Hz 面板）；长时热、低刷新率、连续滚动与视频播放帧率未采样。详见 `docs/evidence/p15/perf_summary.txt` 与 `perf_latency_fabopen2.txt`（`dumpsys gfxinfo` 对 Flutter 返回 0 帧，未采用） |

验证说明：
- Fold6 内屏上通过 `adb shell input swipe` 对 Discover `CustomScrollView` 的触摸竖向滚动未生效（同一页面 `uiautomator dump` 标记 root/scroll 为 scrollable；`input keyevent 20/19` DPAD 可正常滚动并定位模块区）。这可能是 adb 手势注入/手势竞技场与嵌套横向 `ContinueWatchingRail` 的组合，不据此判定应用滚动缺陷；报告中仅把 DPAD 导航作为验收手段并如实记录。
- 「发现候选」区真机出现 `TMDB 请求异常`（重试仍失败），因此径向菜单真机通过真实 TMDB 模块卡（热门动漫）验证；该候选区错误非 P15 代码引入，P14 已存在相同外部请求边界。
- 径向菜单视觉为图标圆钮（label 仅在 Semantics 中），未额外加视觉文字；如产品需要文字标签可作为后续迭代。

## 4. 许可审查摘要

详见 `docs/migration/MAZHA_P15_LICENSE_AUDIT.md`。

- **MaterialGlass（`_refs/MaterialGlass`）**：MIT License，Copyright (c) 2026 Rikin Marfatia。P15 读取其文档/源码语义后以 Dart/Flutter 重写为本项目组件（复用既有 `LiquidGlass` 引擎），未复制 Kotlin/Compose 源文件、资源或字体；MIT 署名与许可文本保留在许可审查文档。
- **本地 `_refs/Lumora` 参考副本**：远端 `github.com/fahadalijaved/Lumora`，LICENSE 为 GPL-3.0，HEAD `a1cc950b90f8d57620d7c3ead579abfd9a32d9d5`。P14-B 审计已确认 P14-B 的目标上游是 `LumoraPlayer/Lumora`（PolyForm Noncommercial License 1.0.0），本地副本是非目标参考仓。P15 未复制该仓任何源码、布局文件、drawable 或图片。
- **P15 新增依赖**：无；未改 `pubspec.yaml`。
- **页面实现来源**：Discover/Details/Search 的既有业务结构来自 MAZHA P14 代码；P15 只加固定悬浮层玻璃与径向/快捷操作入口，未移植参考仓页面。
- **证据截图**：`docs/evidence/p15/` 中海报/封面是运行时 TMDB/Bilibili 页面截图的测试证据，不进入应用资源包。

## 5. 已知限制与后续

1. **未接入生产 P9 HUD 的 MaterialGlassMediaControls**：组件库完整并通过测试，生产播放器继续使用既有 HUD（含 P15 按压 1.12×/收角更新），未做跨架构替换。
2. **候选区请求异常**：设备网络环境下候选区 TMDB 请求失败（重试仍失败）；TMDB 模块卡正常；径向菜单在此候选区空态下无卡片可长按，已用模块卡验证。
3. **搜索页结果网格**：Discover 固定搜索态的结果网格只接 `onOpen`，没有 `onLongPress`；长按径向菜单只在 Discover 常态候选区与 TMDB 模块卡生效。
4. **原生视频表面**：真实视频使用 Flutter `VideoPlayer` 纹理，不是原生 `SurfaceView/TextureView`；玻璃在 Flutter 合成层叠加，不改变 Media3 解码路径。
5. **P15 性能采样**：`dumpsys gfxinfo` 对本应用 Flutter 渲染返回 0 帧，未作为结论；已补采 `dumpsys SurfaceFlinger --latency`（Discover FAB 展开 spring 动画，122 帧 / 1.108s，120Hz 面板）：呈现延迟 avg 16.04ms / max 21.70ms，相邻帧间隔 p50 8.33ms / max 41.66ms，1 次 >25ms。该单次观测为 PARTIAL，不覆盖长时热、低刷新率、连续滚动与视频播放帧率；见 `docs/evidence/p15/perf_summary.txt`。
6. **TrueTalkBack / Reduce Motion / 分屏 / 低端设备**：由 widget 测试覆盖逻辑，未在全系统开关状态或低端 Android 硬件上做 P15 真机验收；标记 NOT TESTED。玻璃关闭回退已在 Fold6 真机验证（见 §3）。
7. **`navigation_dock.dart` 既有 WIP**：本次没有修改/暂存其 WIP diff；仍在工作区保留。

## 6. UI 评审自评（`MAZHA_UI_REVIEW_CHECKLIST.md`）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | Discover 主任务（发现/搜索）与快捷动作分离；FAB 仅在 Discover 常态出现 |
| 信息层级 | 2/2 | 玻璃只用于固定/悬浮层，滚动列表保持普通表面；搜索栏固定后不再随内容滚走 |
| 组件语义 | 2/2 | IconButton/FAB/selection/径向菜单使用按钮语义与状态，无 chip 当按钮新增 |
| Token 纪律 | 2/2 | 新几何/时长/尺寸登记于 `MAZHA_DESIGN_TOKENS.md` §10.2 与 D-20；动效使用 `AppMotion`/`ExpressiveSpringProfile` |
| 自适应 | 1/2 | 内屏/外屏/200% 与玻璃关闭回退已验证；分屏、铰链未测 |
| 状态与反馈 | 2/2 | 按下/选中/禁用/展开/收起/焦点/减少动效均有实现；FAB 隐藏项不可点不可读 |
| 无障碍 | 1/2 | 48dp、语义标签、200% 字号组件与内屏实测通过；TalkBack/减少动效系统开关真机未测 |
| Expressive 克制 | 2/2 | 弹簧/按压 morph 解释状态变化；未给普通内容加装饰性循环动画 |
| **合计** | **14/16** | 达到 ≥14 且无 0 分项；未测项已在 §3 逐条列出 |

## 7. 提交与同步

- 本阶段代码、测试、文档与证据使用独立 commit；提交前已完成 P9 27 文件 SHA 核对（P9_MATCH=27，P9_DIFF=0），未暂存任何既有 P9/P10 WIP。
- 同步检查：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main`，工作区仅保留既有 P9/P10 WIP 与本次新证据（如仍有未跟踪 WIP）。
