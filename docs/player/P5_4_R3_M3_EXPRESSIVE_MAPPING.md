# P5-4-R3 · M3 Expressive 播放器 HUD 映射表

本文件记录 **P5-4-R3** 的实施依据：每一条 M3 Expressive 机制 → MAZHA 里的真实实现位置 → 决定了什么 → 由哪条测试兜底。
R2 的 Cinema Glass / 四类按钮方案已作废（提交 `9e76368` 仅作为历史保留，不再是基准）。

---

## 1. 布局：新 HUD 结构（按用户任务书 §1 + 底部两层修正）

| 位置 | 控件 | 实现 | 说明 |
|---|---|---|---|
| 左上 | 横向椭圆返回按钮 | `PlayerBackButton`（`lib/ui/player/stage_v2/ref_hud_buttons.dart`） | 由 X 改 ←（`Icons.arrow_back_rounded`），保留原退出逻辑；胶囊形 `PlayerHudTokens.backHeight × backWidth` |
| 右上 | Floating Toolbar（字幕 / 音轨 / 设置） | `PlayerHudToolbar`（同文件） | 单一悬浮工具条：`Row[字幕, 分隔, 音轨, 分隔, 设置]`，段间 `PlayerHudTokens.gapXs`，整条圆角 `groupRadius`；字幕、音轨从右下迁入 |
| 中央 | 相连三段控制组 | `PlayerPlaybackGroup`（同文件） | `Row[−10 · 播放/暂停 · +10]`，统一外轮廓 + 中段 accent 实底 + 两侧透明底；中段 flex 更大但**不挤压**两侧热区 |
| 底部第一层 | 已播时间 + 粗线性进度 + 剩余时间 | `ref_player_stage.dart`（`Column` 内第一行） | 进度条在锁定/比例**上方** |
| 底部第二层 | 锁定胶囊（左）+ 画面比例纯图标（右） | `PlayerLockCapsule` / `PlayerAspectButton` | 同一水平行 |

源码守卫：`test/p5_4_r3_hud_test.dart` 的 I2 / I3 断言以上五类组件全部接线、且底部是「进度条在上、锁定与比例在下」的两层结构。

---

## 2. M3 Expressive 机制 → MAZHA 实现

| 机制 | MAZHA 真实位置 | 采用方式 | 测试 |
|---|---|---|---|
| 形状体系（圆角/胶囊/相连分组） | `lib/ui/expressive/expressive_tokens.dart`（`cornerSm/Md/Lg/Xl/Full`）、`lib/ui/player/stage_v2/ref_hud_tokens.dart`（`backRadius/groupRadius/lockRadius/toolbarRadius`） | 全部从 ExpressiveTokens 派生，HUD 只做命名映射，不写字面量 | `p5_4_r3_hud_test` A 组 + `p5_1_icon_button_test` 反向守卫 |
| 相连控制组（Segmented / Connected） | `PlayerPlaybackGroup` + `_GroupSegment` | 一个 `PlayerHudSurface` 承载三段，段间 `VerticalDivider` 语义（细线分隔），中段 `accent` 实底 | A2 / C1–C3 |
| Floating Toolbar | `PlayerHudToolbar` | 一条 `PlayerHudSurface` + 三段 `InkWell`，TalkBack 三段各自独立语义 | D1–D3 |
| 按压状态层 | `InkWell`（M3 状态层语义） | 不使用自造缩放；按压反馈由 M3 ink + 触觉给出 | B 组 |
| Spring | `ExpressiveSpringProfile`（`durationFor` / `reduceMotionOf`） | HUD 不写毫秒；图标切换 `AnimatedSwitcher(duration: durationFor)` + `AppMotion.enter/exit` | `p5_2_motion_test` |
| 进度条抓取弹簧 | `ExpressiveSpringValue`（`ref_progress.dart`） | grab 0→1→0 由 Adapter 弹簧驱动（P9 不变式） | `p5_4_r3_hud_test` G3 + `p5_2_motion_test` |
| 图标 morph | `AnimatedSwitcher` + `ScaleTransition`（reduce 时只淡入淡出） | 播放/暂停、锁定/解锁只换字形与状态层，不做夸张弹跳 | `p5_2_motion_test` |
| 触觉 | `ExpressiveHaptics.play(level)`（唯一出口） | 进度：`snap`（两端）/`selection`（刻度）；控件：`selection`/`toggle` | `p5_2_motion_test` 触觉组 |
| 动态颜色 | `PlayerPalette`（`ref_palette.dart`，来自媒体 Logo/海报） | 进度已播段、进度手柄、播放键实底、锁定激活底、控制组中段共用**同一份** `pal.primary` | `p5_4_r3_hud_test` 色彩组 |
| Linear Progress Indicator 视觉 | `PlayerProgressPainter`（`ref_progress.dart`） | 静止轨道 6dp → 拖动 8dp、胶囊端点、圆形手柄、三色三段（已播 accent / 缓冲 mid / 未播 track） | G1–G2 |
| Reduce Motion | `ExpressiveSpringProfile.reduceMotionOf` | 唯一判定点；HUD 只委托 | `p3_2_spring_usage_guard_test` |
| 材质（液态玻璃） | `LiquidGlassScope` / `LiquidGlass`（`lib/ui/liquid_glass.dart`）+ `PlayerHudSurface` | HUD 全部表面共用同一个全局开关；播放器**没有**自己的三档枚举 | `p5_4_r3_hud_test` H 组 |

---

## 3. 图标：全部来自 M3 图标集（`Icons.*`）

| 功能 | 字形 |
|---|---|
| 返回 | `Icons.arrow_back_rounded` |
| 字幕 | `Icons.subtitles_rounded` |
| 音轨 | `Icons.music_note_rounded` |
| 设置 | `Icons.settings_rounded` |
| 画面比例（随状态变化） | `fit_screen_rounded`（自适应）/ `crop_16_9_rounded` / `crop_7_5_rounded` / `fullscreen_rounded`（充满） |
| 后退 10s | `Icons.replay_10_rounded` |
| 播放 / 暂停 | `Icons.play_arrow_rounded` / `Icons.pause_rounded` |
| 前进 10s | `Icons.forward_10_rounded` |
| 锁定 / 解锁 | `Icons.lock_rounded` / `Icons.lock_open_rounded` |

守卫：`test/p5_4_r3_hud_test.dart` I4 断言 HUD 图标全部是 `Icons.*`，不再使用手绘 `RefGlyphIcon`（旧字形体系保留给非播放器用途）。

> 说明：项目当前以 Flutter 内置 Material Icons 为 M3 图标来源；Material Symbols 的可变轴（FILL/wght/GRAD/opsz）在本仓库没有打包字体，未引入（避免为 11 个图标增加字体资产与包体），此项在报告中记为 PARTIAL 并写明替代口径。

---

## 4. 液态玻璃：全局三档接入

| 全局设置 | 枚举值 | 播放器表现 | 证据 |
|---|---|---|---|
| 关闭 | `LiquidGlassMode.none` → `glassEnabled == false` | `PlayerHudSurface` 直接返回 M3 实色容器（`surfaceContainerHigh`），**形状/尺寸/热区/状态反馈全部保留** | `r3_hud_10_glass_off.png` |
| 标准 | `LiquidGlassMode.standard` | `LiquidGlass(style: pill/regular)`，轻量折射与描边 | `r3_hud_11_glass_standard.png` |
| 高质量 | `LiquidGlassMode.ultra` | 同一 `LiquidGlass`，质量由 `LiquidGlassScope.quality` 决定（`LiquidGlassHost` 消费） | `r3_hud_01_playing.png`、`r3_hud_12_glass_high_full.png` |

- 装配点：`lib/app.dart` → `AppFrame`（`lib/app_frame.dart:61`）把 `LiquidGlassScope(enabled: appearance.glassEnabled && !transitioning, quality: …)` 与 `LiquidGlassHost` 包在 **MaterialApp.builder** 里，因此播放器路由天然在 Scope 之下。
- 播放器侧只有 `PlayerHudSurface.glassOf(context) => LiquidGlassScope.of(context)`，没有本地档位、没有硬编码效果。
- 守卫：`p5_4_r3_hud_test` H1（关闭时不出现 `LiquidGlass`）、H2（开启时出现且共用同一开关）、I2（播放器源码不含 `LiquidGlassMode`）。

---

## 5. 测试与证据

- 新测试：`test/p5_4_r3_hud_test.dart`（24 例，A–I 九组）。
- 受影响回归：`p5_2_motion_test`（弹簧/触觉/时长唯一出口）、`p5_1_icon_button_test`（几何来源）、`p3_2_spring_usage_guard_test`、`p3_5_guard_self_test`（减少动效单点）、`p9_bunpod_convergence_test`、`ref_player_ui_test`、`p5_3_4_alpha_ui_test`、`p5_4_r1_shapes_aspect_test`、`p8_5_player_rules_test`。
- 真机证据目录：`docs/evidence/p5_4_r3/`（布局/播放/暂停/拖动/锁定/三档比例/玻璃三档/亮暗背景）。

## 6. 与 R2 的取舍差异（明确记录）

| R2 做法 | R3 决定 | 理由 |
|---|---|---|
| 自建 Cinema Glass 材质（深底 + sheen + 1dp 描边） | 删除，改走全局液态玻璃 | 用户要求材质统一由外观设置控制，播放器不得另造一套 |
| 主 64/r21、辅 52 圆、工具 44 圆、状态 36 胶囊 | 删除，改 M3 形状 + 相连分组 + 椭圆返回 + 胶囊锁定 | 用户否决 R2 按钮体系 |
| 每个控件一个独立玻璃底板 | 中央控制组/工具栏合并为单表面 | M3 Expressive 的连接关系；避免拼凑感 |
| 比例用文字胶囊 + 面板 | 纯图标 + 点按循环四档 | 用户 P0 要求「即点即切、不弹抽屉」 |
| 自定义 200ms 渐变时长 | 统一 `ExpressiveSpringProfile.durationFor` | 回落到仓库既有动效单点 |
