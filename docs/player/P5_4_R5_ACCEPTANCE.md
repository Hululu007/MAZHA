# P5-4-R5 播放器体验验收与必要修复（A–F）

- 阶段：P5-4-R5（基于 P5-4-R4 提交 `2105d6c21938ed076f9b1e3b14e1b091ce519d3e`）
- 设备：Samsung Galaxy Z Fold6 `SM-W9025`，Android 15，420dpi
  - 内屏 1856×2160 px（≈707×823 dp），120 Hz（`renderFrameRate 120.00001`，supportedModes 120/96/60/48/30/24/10）
  - 外屏 968×2376 px（≈369×905 dp），60 Hz
- 构建：Release APK **2474**（`--dart-define=MAZHA_HLS_PROBE=true`）
  - 40,569,172 B / SHA-256 `B42DFA2E0E9D492CE5F4D69F2F660960E6BA1C3139B8673FDCA9CB4B667EF9E5`
  - `adb install -r` → `versionCode 2474`，真机实际播放《鬼影战士》（奶酪｜秒播，HLS）

## A. 四类面板动态颜色（真机前后对照）

### 修复前（APK 2473）
字幕 / 音轨 / 更多 三个面板走 `PlayerPanelPalette` 的 const 静态调色板，与 `Theme.colorScheme` 无关：橙色主题下音轨选中行/勾选仍是浅靛蓝 `#BFC9FF`，面板容器恒为 `#101012`。
证据（修复前，橙色主题）：`p1_subtitles_orange.png`、`p1_audio_orange.png`、`p1_more_orange.png`、`p1_episodes_orange.png`。

### 修复（commit `82c237c`）
`lib/ui/player/panels/player_panel.dart` 新增 `PlayerPanelSkin.fromScheme(ColorScheme)`（surface = `surfaceContainerHigh`、rowSurface = `surfaceContainerHighest` 55% / pressed 90%、title = `onSurface`、detail = `onSurfaceVariant`、accent = `primary`、divider = `outlineVariant` 45%、danger = `error` 等），`showPlayerPanel` 与 `PlayerPanelScaffold/Section/Row/Note/Divider` 以及 `player_subtitle_panel.dart` 全部改为从 `Theme.of(context).colorScheme` 派生；`PlayerPanelPalette` 仅保留为对比度测试基线，不再被面板消费。无独立颜色 Provider。

### 修复后（APK 2474，两主题色真机对照）
| 面板 | 橙色主题（跟随系统/橙 swatch） | 蓝色主题 | 说明 |
|---|---|---|---|
| 字幕 | `a_subtitles_orange.png` | `a_subtitles_blue.png` | 容器随主题着色（暖棕 / 灰蓝），选中行「简中」+ ✓ 为 `primary`，分隔线随主题 |
| 音轨 | `a_audio_orange.png` | `a_audio_blue.png` | 选中行标题/勾选 = primary（橙 / 蓝），描述文字 = onSurfaceVariant |
| 更多 | `a_more_orange.png` | `a_more_blue.png` | 容器与行底色随主题，标题/说明两级文字层级 |
| 选集 | `a_episodes_orange.png` | `a_episodes_blue.png` | 选中集块 = primary/onPrimary（橙块白字 / 蓝块深字），本已用 colorScheme |

- 打开 / 关闭 / 返回：Back 关闭面板回到播放器，HUD 与状态一致（真机脚本流程反复验证）。
- 未覆盖：更多面板的「选中态」与禁用态（该面板只有动作行）；未逐项截图 hover/focus。
- 结论：A **PASS**（四面板 × 两主题色真机对照齐备）。

## B. 按钮按压反馈（真机连续截图）

真机按住（`input motionevent DOWN`，隔 240ms `screencap`，再 `CANCEL`）采集，无任何临时生产视觉状态：

| 控件 | 证据 | 观察 |
|---|---|---|
| 左上返回 | `b_press_01_back.png` | 按压态缩略 + Ink 高亮（可见浅色方块） |
| 右上字幕 | `b_press_02_subtitle.png` | 分段芯片按压高亮 |
| 右上音轨 | `b_press_03_audio.png` | 同上 |
| 右上比例 | `b_press_04_aspect.png` | 同上 |
| 右上更多 | `b_press_05_more.png` | 同上 |
| 中央快退 | `b_press_06_rewind.png` | 中央段按压高亮 |
| 中央播放/暂停 | `b_press_07_playpause.png` | 中央段高亮、图标切换形变 |
| 中央快进 | `b_press_08_forward.png` | 同上 |
| 底部锁定 | `b_press_09_lock.png` | 胶囊按压 |
| 底部选集 | `b_press_10_episodes.png` | 胶囊按压 |
| 进度 Slider | `b_press_11_progress.png` | 抓住态：轨道加粗 + 波形 + 手柄放大（44:22） |
| 亮度 Slider | `b_press_12_brightness_drag.png` | 竖向 Slider 56% + 亮度图标 + 画面变暗 |
| 音量 Slider | `b_press_13_volume_drag.png` | 竖向 Slider 拖动态 |

- 相邻按钮误触、连续快速点击叠加：**未做专门采样**（PARTIAL）。
- Focus / Disabled / Cancel 态真机未逐一取证：**PARTIAL**（`_PressScale` 的 up/pressed/cancel 逻辑在 `test/p5_4_r4_hud_test.dart` H 组覆盖；Disabled 仅锁定态控件由 `!locked` 控制）。
- 触觉统一 `ExpressiveHaptics.play(level)`、Reduce Motion 走 `ExpressiveSpringProfile.reduceMotionOf(context)`：源码守卫在 `test/p5_4_r4_hud_test.dart` H1–H3。
- 结论：B **PARTIAL**（13 项按压真机截图齐；focus/disabled/cancel 与连点未真机取证）。

## C. Fold6 多形态

| 形态 | 证据 | 结果 |
|---|---|---|
| 内屏展开竖屏 | 本轮全部 `a_*` / `b_*` / `d_*` 截图（1856×2160） | PASS：返回左上、四段工具栏右上、中央组、时间+粗进度条、锁定/选集胶囊互不重叠 |
| 外屏（横屏，`cmd device_state state 0` 系统态覆盖） | `c_outer_hud.png`（2376×968） | 布局正确：四段工具栏右上、进度条底部不压胶囊 |
| 半折叠（`cmd device_state state 2` 系统态覆盖） | `c_half_open.png`、`c_half_open_hud.png`（1856×2160） | HUD 与竖屏一致；**非物理折叠**（无铰链姿态参与布局） |
| 展开横屏 | 无 | **NOT TESTED**：`cmd window user-rotation lock 1/0`、`settings user_rotation 1` 均未能让内屏进入横屏（`c_landscape_hud.png` 实拍为竖屏，作无效样本保留） |

- 说明：外屏 / 半折叠为 **ADB 系统态覆盖**（`cmd device_state state 0 / 2 / 3`），不是真实折叠动作，也未驱动铰链角度传感器（`dumpsys` 见 `mLastHingeAngleEventTime=0`）。真实物理折叠未实测。
- 布局分支自检：应用层仍只按窗口尺寸/方向/折叠可用布局判断，无机型/固定分辨率分支（review 于 `player_window.dart` 见 `FoldPresence / PlayerPhysicalPosture / PlayerLayoutState / PlayerWindowInfo`，无 `SM-W9025` 分支）。
- 结论：C **PARTIAL**（内屏竖屏 PASS；外屏与半折叠为系统态覆盖 PARTIAL；展开横屏 NOT TESTED；物理折叠 NOT TESTED）。

## D. Reduced Motion 真机对照

- 系统设置：`animator_duration_scale=0`、`window_animation_scale=0`、`transition_animation_scale=0`、`secure remove_animations=1`（测后已恢复为 1/1/1/0）。
- 修复：`lib/ui/player/stage_v2/ref_progress.dart` 中 `_wave.repeat()` 前加 `if (!ExpressiveSpringProfile.reduceMotionOf(context))`；reduce 下保留静态波形与手柄放大（不丢反馈）。
- 真机像素对照法：先点暂停（截 `d_ctrl_paused.png`），再抓住进度条保持拖动 700ms，以 350ms 间隔连拍两帧：
  - Reduce Motion 开启：`d_rm_drag_static_A.png` 与 `d_rm_drag_static_B.png` 完全相同（整幅 4,008,960 px 差异 0）→ 波形静止、无无限循环。
  - 动画恢复（1/1/1/0）：`d_ctrl_drag_wave_A.png` 与 `d_ctrl_drag_wave_B.png` 在 y=1943–1956 区间有 **4481 px** 差异 → 波形在动（对照成立）。
- 截图：`d_rm_press_playpause.png`、`d_rm_progress_drag.png`（RM 下按压仍有高亮、抓取仍放大）。
- 未逐帧取证：HUD 显隐、面板开关、比例切换过渡、亮度/音量 Slider 显隐的 RM 差异 → **PARTIAL**（代码路径均走 `ExpressiveSpringProfile`/`reduceMotionOf`）。
- 结论：D **PARTIAL**（核心「波形循环被抑制」有像素级真机证据；其余动效项未逐帧对照）。

## E. 性能实测

### 工具与限制
- `dumpsys gfxinfo com.m3catvod`（HWUI）对 Flutter 无效：本应用走 `Pipeline=Skia (Vulkan)` 的 `SurfaceView`，HWUI 只统计到 0 帧（s1–s5 全部 `Total frames rendered: 0`；s6 仅 14 帧来自平台视图/触摸）。因此**不能**给出 Flutter UI/Raster 帧耗时。
- 改用 `dumpsys SurfaceFlinger --latency 'SurfaceView[com.m3catvod/com.m3catvod.MainActivity]@0(BLAST)#39496'` 连续采样（160ms 间隔），取 `actualPresentTime` 去重后计算相邻呈现间隔。采样期间首行刷新周期均为 8.33 ms（120 Hz）。
- 局限：SurfaceFlinger 呈现间隔是「新帧被上屏的节奏」，不等于每一帧的 build/raster 耗时；Flutter 只在有脏区时出帧，HUD 隐藏时本来就不逐 vsync 出帧。GPU 逐帧耗时**不可得 → NOT TESTED**。

### 数据（间隔 ms；>阈值 为超过 8.33ms / 16.68ms / 33.34ms 的占比）
| 场景 | 帧数 | 跨度 | median | p90 | p95 | p99 | max | >8.33 | >16.68 | >33.34 |
|---|---|---|---|---|---|---|---|---|---|---|
| s1 正常播放 HUD 隐藏 | 340 | 10.6s | 33.33 | 41.67 | 49.99 | 50.00 | 58.33 | 100% | 72.9% | 45.4% |
| s2 HUD 显示（玻璃=高质量） | 256 | 6.84s | 25.00 | 41.66 | 49.99 | 50.00 | 50.00 | 99.2% | 59.6% | 35.7% |
| s2' HUD 显示（玻璃=关闭） | 180 | 5.09s | 33.32 | 41.66 | 49.99 | 50.00 | 50.00 | 89.4% | 63.7% | 42.5% |
| s3 进度 Slider 拖动 | 868 | 9.73s | 8.33 | 16.66 | 41.66 | 41.66 | 74.98 | 97.3% | 9.2% | 5.7% |
| s4 横向手势预览 | 423 | 9.22s | 16.66 | 41.66 | 41.67 | 50.00 | 83.32 | 86.5% | 44.5% | 25.8% |
| s5 亮度竖滑 | 501 | 10.8s | 16.66 | 41.66 | 41.66 | 49.99 | 83.32 | 95.4% | 45.0% | 11.4% |
| s6 更多面板开/关（1） | 242 | 4.99s | 8.33 | 41.67 | 41.68 | 50.00 | 58.33 | 93.4% | 39.0% | 25.7% |
| s6' 更多面板开/关（2） | 238 | 4.95s | 8.33 | 41.66 | 49.99 | 63.66 | 83.33 | 100% | 39.2% | 21.1% |

- 玻璃高质量 vs 关闭（同为 HUD 显示）：median 25.00 vs 33.32 ms，p90/p95 一致（41.66 / 49.99）。本次采样**未见**高质量玻璃带来更高呈现在场间隔；样本小（256 / 180 帧），且混杂 Flutter 脏区出帧节奏与解码抖动，**不作「无性能损失」结论**。
- 原图：`C:\pt\p5_4_r5\sf_s*.txt` 原始采样与 `parse_sf.py` 结果；`gfxsum_*` 为 gfxinfo 无效证据。
- 结论：E **PARTIAL**（呈现在场间隔有真机采样；Flutter build/raster 与 GPU 耗时 NOT TESTED）。

## F. 中央液态玻璃专项复核

- 实现：`lib/ui/liquid_glass.dart` + `shaders/liquid_glass.frag`（`FragmentProgram.fromAsset`）。着色器对背景抓取纹理 `texture(...)` 采样：`shift = normal * -uOptics.x * smoothstep(0.0, bevel, inset)`（L470，边缘折射位移）、`uEdge.y` 沿边缘做颜色通道分离（L482–490 dispersion）、`uHaze` 混合预模糊层（L495–496）、rim 高光/描边（L537–552）、`uTint/uVeil` 着色。
- 三档表现（真机 HUD 中央控制组，蓝色主题）：
  - 关闭：中央段回退 M3 实色容器（`b_press_07_playpause.png` 等，画面不可透见）
  - 标准：可见后方视频的半透材质
  - 高质量：完整玻璃（叠加色散/边缘高光）
- 边界：确为**对背景抓取的真实采样 + 折射/色散着色**，不是实心半透明色板，也不是白色描边；但采样源是面板背后的抓取纹理（层抓取），不是屏幕实时后处理。未做 GPU 逐帧耗时，F 的「性能」项见 E 的 NOT TESTED。
- 结论：F **PASS**（按实现边界如实描述）；性能项 NOT TESTED。

## G. 必要修复

1. 面板动态色：`player_panel.dart` / `player_subtitle_panel.dart` → `PlayerPanelSkin`（见 A）。
2. Reduce Motion：`ref_progress.dart` 波形不再无限循环（见 D）。
3. 未改动 R4 布局（返回左上 / 右上四段 / 中央相连控制组 / 底部时间+粗进度条 / 锁定+选集胶囊），未恢复花瓣按钮与 R2 玻璃，未改细线进度条。

## H. 自动化门禁

- `flutter analyze lib test --no-pub`：**569 issues / 0 error**（与 R4 基线一致）。
- 全量 `flutter test --concurrency=1 --no-pub`：**2583 passed / 9 skipped / 0 failed**。
- 新增：`test/p5_4_r5_panels_test.dart`（7）、`test/p5_4_r5_motion_test.dart`（2）。
- 受影响：`test/p5_3_panel_test.dart`、`test/p5_3_3_track_subtitle_test.dart`（对照度与静态调色板锚点未改）。
- 无测试被删除或削弱。

## 证据索引（`docs/evidence/p5_4_r5/`）

- A：`a_subtitles_orange.png` / `a_subtitles_blue.png` / `a_audio_orange.png` / `a_audio_blue.png` / `a_more_orange.png` / `a_more_blue.png` / `a_episodes_orange.png` / `a_episodes_blue.png`（修复前 `p1_*_orange.png`）
- B：`b_press_01_back.png` … `b_press_13_volume_drag.png`
- C：`c_outer_hud.png`、`c_half_open.png`、`c_half_open_hud.png`、`c_landscape_hud.png`（无效，实拍竖屏）
- D：`d_rm_press_playpause.png`、`d_rm_progress_drag.png`、`d_rm_drag_static_A.png`、`d_rm_drag_static_B.png`、`d_ctrl_drag_wave_A.png`、`d_ctrl_drag_wave_B.png`、`d_ctrl_paused.png`
