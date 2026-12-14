# P5-4-R4 · 播放器 HUD 深化：M3 Expressive 材质 / 粗型 Slider / 动态取色 / 手势系统

本文件记录 **P5-4-R4**（基线 P5-4-R3 = `06230aaa2a38e7e450eb36d5d14bec4114327b0b`）的实现依据：
每一条机制 → MAZHA 真实实现位置 → 决定了什么 → 由哪条测试兜底。
唯一视觉体系仍是 **MAZHA 全局 M3 Expressive + 全局动态取色 + 全局液态玻璃**，没有新增平行设计系统。

---

## 1. 布局（R4）

```text
┌──────────────────────────────────────────────┐
│ [← 返回]        [字幕 | 音轨 | 比例 | 更多]   │
│                                              │
│              [−10 | ▶/Ⅱ | +10]               │
│                                              │
│  42:23   ━━━━━━━━━━━━━━━━━━━━━   -41:41      │
│  [锁定胶囊]                    [选集胶囊]     │
└──────────────────────────────────────────────┘
```

| 位置 | 控件 | 实现 | 说明 |
|---|---|---|---|
| 左上 | 横向椭圆返回 | `PlayerHudBackButton`（`ref_hud_buttons.dart`） | 44dp 高胶囊 + `Icons.arrow_back_rounded`，热区 48 |
| 右上 | Floating Toolbar **四段** | `PlayerHudToolbar` | 单块 `PlayerHudSurface` + 四段 `_ToolbarSegment` + 细竖线分隔；字幕 / 音轨 / 比例 / 更多 |
| 中央 | 相连三段控制组 | `PlayerPlaybackGroup` | 一个表面承载三段，中央段 flex 3、两侧 flex 2；**玻璃下中央段无实底** |
| 底部第一层 | 时间 + 粗型 Slider + 剩余 | `ref_player_stage.dart` | 时间用 tabular digits；`RefProgressBar` 在锁定/选集**上方** |
| 底部第二层 | 锁定胶囊（左）+ 选集胶囊（右） | `PlayerLockCapsule` / `PlayerEpisodesCapsule` | 同族横向椭圆胶囊（高 40、半径 20、热区 48） |

---

## 2. 中央控制组：真正的透明液态玻璃

`PlayerPlaybackGroup`（`lib/ui/player/stage_v2/ref_hud_buttons.dart`）：

| 状态 | 中央段填充 | 图标色 |
|---|---|---|
| 玻璃开启（标准 / 高质量） | `heroFill(scheme, glass: true)` = `scheme.primary.withValues(alpha: 0.12)` | `scheme.primary` |
| 玻璃关闭 | `heroFill(scheme, glass: false)` = `scheme.primary`（M3 正常实色容器） | `scheme.onPrimary` |

- 整组（三段）共用一个 `PlayerHudSurface`，材质由全局 `LiquidGlassScope.of(context)` 决定 —— 播放器没有本地玻璃枚举。
- `heroFilmAlpha = 0.12`：足以显示主次，又不会遮住后方画面（R3 的「实心强调色」被移除）。
- 测试：`test/p5_4_r4_hud_test.dart` C1–C4（整组一表面、玻璃下 alpha < 0.3 且等于 0.12、关玻璃回退 primary、不读本地档位）。
- 关闭玻璃时同一组件的形状/尺寸/热区/语义完全保留（`p5_4_r3_hud_test` A/D 组）。

---

## 3. 粗型进度条（M3 Expressive Slider）

Token（`ref_hud_tokens.dart`）：

| 项 | 值 | 用途 |
|---|---|---|
| `progressIdleHeight` | 8dp | 静止轨道（> 旧 3dp 细线，也粗于 R3 的 6dp） |
| `progressActiveHeight` | 10dp | 抓取态轨道 |
| `progressThumb` / `progressThumbActive` | 14 / 18dp | 圆形手柄（随 `grab` 线性成长） |
| `progressCanvas` | 20dp | 绘制画布 |
| `progressHitHeight` | 48dp | 垂直命中区 |

配色（`PlayerProgressPainter`）：
- 已播段：`accent → accentEnd`（`ColorScheme.primary → tertiary`，相等时纯色）；
- 缓冲段：`PlayerHudTokens.buffered(scheme)`（独立中间色，绝不冒充已播）；
- 未播段：`PlayerHudTokens.track(scheme)`（低对比容器色）；
- 手柄：`accent` 实心圆 + `accent.withValues(alpha: 0.28)` 光环。

真实数据：`position` / `duration` / `buffered` 全部来自 `PlayerSnapshot`；点按定位、连续拖动、松手才 `seekTo`；拖动波形（λ 26、幅度 2dp）只在 `grab > 0.02` 时绘制，静止帧相位恒为 0（`ExpressiveSpringValue` 驱动抓取态，沿用 P9 不变式）。

**R4 变化**：`RefProgressBar` 与 `PlayerProgressPainter` 都去掉了 `palette` 参数，强调色只从 `Theme.of(context).colorScheme` 取（`accent` / `accentEnd` / `accentOn`）。
测试：`p5_4_r3_hud_test` G1–G3、`p5_4_r4_hud_test` E2（painter 的 accent 等于主题 primary）。

---

## 4. 全局动态取色（统一消费规则）

来源：全局主题的 `Theme.of(context).colorScheme`（其上游是「设置 → 主题色 / 配色风格 / 跟随系统」），
**不再**用媒体 `PlayerPalette` 作为控件强调色。

| 角色 | Token | 使用处 |
|---|---|---|
| 强调色 | `PlayerHudTokens.accent(scheme)` = `scheme.primary` | 进度已播、手柄、播放态图标、比例/字幕/音轨激活态、锁定激活底 |
| 强调前景 | `onAccent(scheme)` = `scheme.onPrimary` | 锁定激活态图标 |
| 普通前景 | `foreground(scheme)` = `scheme.onSurface` | 普通图标、胶囊文本、时间 |
| 弱化前景 | `foregroundMuted(scheme)` | 次要文本 |
| 轨道 / 缓冲 | `track(scheme)` / `buffered(scheme)` | 进度三段 |
| 无玻璃容器 | `containerFill(scheme)` | 关玻璃回退 |

R4 实际改动：
- `ref_hud_buttons.dart`：全部控件只用 `Theme.of(context).colorScheme`（不再 `pal.primary`）；
- `ref_progress.dart`：删 `palette` 字段与 `ref_palette.dart` 依赖；
- `ref_player_stage.dart`：中央控制组不再包 `ValueListenableBuilder<PlayerPalette>`，进度条不传 `palette`；
- `ref_level_slider.dart`：竖向 Slider 的 accent / track 同样来自 scheme。

测试：`p5_4_r4_hud_test` E1–E3 + `p5_4_r3_hud_test` E3。

---

## 5. 图标（M3 / Material Rounded）

| 功能 | 图标 | 说明 |
|---|---|---|
| 返回 | `Icons.arrow_back_rounded` | 不是 X |
| 字幕 | `Icons.subtitles_rounded` | |
| 音轨 | `Icons.queue_music_rounded` | R4 专用替换：多音轨/音频队列语义，不再用喇叭类 |
| 画面比例 | `PlayerAspectGlyph.iconFor`：自适应 `fit_screen_rounded` / 16:9 `crop_16_9_rounded` / 4:3 `crop_7_5_rounded` / 充满 `fullscreen_rounded` | 纯图标，无文字 |
| 更多 | `Icons.more_horiz_rounded` | R4 专用替换：更多操作，不再用齿轮 |
| 后退 / 前进 10s | `replay_10_rounded` / `forward_10_rounded` | |
| 播放 / 暂停 | `play_arrow_rounded` / `pause_rounded` | |
| 锁定 / 解锁 | `lock_rounded` / `lock_open_rounded` | |
| 选集胶囊 | `Icons.grid_view_rounded` | **沿用更多面板里选集的同一字形** |
| 亮度 / 音量（竖滑 HUD） | `brightness_low/medium_rounded`、`light_mode_rounded`；`volume_off/down/up_rounded` | 音量 0 用静音图标 |

> 口径：项目使用 Flutter 内置 Material Icons（Rounded 变体）。Material Symbols 的可变轴（FILL/wght/GRAD/opsz）没有在仓库打包字体，本轮不声明不存在的可变轴参数。

---

## 6. 画面比例：右上 Toolbar + 150ms 状态反馈 + 串行

- 顺序表：`kPlayerAspectCycle = [auto, ratio16x9, ratio4x3, fill]`（`aspect_cycle.dart`，与 R1 相同）；
- 过渡窗口：`kAspectTransitionDelay = 150ms`（落在任务书 150–200ms 区间）；
- 舞台 `_cycleAspect()`（`player_stage.dart`）：
  1. `_locked` 时直接返回（锁定态不绕过 HUD 锁定）；
  2. `_aspectCycling` 为真时直接返回 —— **连点被合并，不产生并发覆盖**；
  3. `setState(_aspectPending = true)` → `await Future.delayed(kAspectTransitionDelay)`（图标区在窗口内显示 `ExpressiveLoadingIndicator`）；
  4. `_applyAspectMode(_aspectOfIndex(...nextAspectMode(current)))` → 真实 `setAspectMode` + 回读确认（日志 `SOURCE_03_B player.aspect … confirmed=`）；
  5. `finally` 复位 `_aspectPending` / `_aspectCycling`。
- Toolbar 比例段只显示图标；语义为「画面比例 <当前>，点按切换下一个」（TalkBack）。

测试：`p5_4_r4_hud_test` D1–D4（延时区间、先反馈后应用、串行防重入、四档图标、Toolbar 内有 onAspect、底部无比例按钮）。

---

## 7. 选集独立胶囊 + 更多面板去重

- 新增 `PlayerEpisodesCapsule({onTap, label = '选集'})`：`PlayerHudSurface` + 胶囊半径 `capsuleRadius`，`Icons.grid_view_rounded` + 文本「选集」，语义 `选集`（`excludeSemantics: true` 避免与文本节点重复播报）。
- 位置：底部第二层右侧，与锁定胶囊同行（对照 `p5_4_r3_hud_test` I3 源码守卫：`RefProgressBar` < `PlayerLockCapsule` < `PlayerEpisodesCapsule`）。
- `RefMoreAction` 枚举**删除 `episodes`**，仅保留 `quality / speed / switchLine / refreshSession / reparse`；`RefMoreSheet` 构造删除 `hasEpisodes`。
- 接线：`RefPlayerStage.onEpisodes` → `PlayerStage._openLibrary()`（原有真实选集面板）。

测试：`p5_4_r4_hud_test` A1–A3、B1–B2。

---

## 8. 手势系统与仲裁

`PlayerGestureLayer`（`player_gesture_layer.dart`）在 R4 增加可选回调并用 `LayoutBuilder` 拿到自身宽度：

```dart
onHorizontalDragStart
onVerticalDragStart(DragStartDetails details, double width)
onVerticalDragCancel
```

舞台 `_withGestures`（`player_stage.dart`）：

| 手势 | 进入条件 | 行为 |
|---|---|---|
| 横向滑动 | `onHorizontalDragStart` | 以当前位置为基准，`delta * 400ms/px` 算预览并 clamp 到 `[0, duration]`；松手 `seekTo(target)` 并清预览（不在每个像素 seek） |
| 左侧竖滑 | `onVerticalDragStart` 时 `localPosition.dx < width / 2` | **整次手势锁定为亮度**：`_screenBrightness = clamp(+dy/300, 0.01, 1.0)` → `ScreenBrightness.set(...)` |
| 右侧竖滑 | 同上，`dx >= width/2` | **整次手势锁定为音量**：`_volume = clamp(+dy/300, 0, 1)` → `_facade.setVolume(...)` |
| 单击 / 双击 / 长按 | 不改 | 切 HUD 显隐 / 播放暂停 / 临时倍速 |

- 方向一旦被 `GestureDetector` 的横/竖 recognizer 胜出就不会中途切换；侧别（左/右）在 **drag start 时**用 `_levelHudKind` 锁定，`onVerticalDragUpdate` 不再按位置重判（R3 之前每次 update 都重判，可在拖动中途从亮度跳成音量）。
- 手势层只包视频画面（不盖住 HUD 按钮与面板），控件上的触摸不会触发视频手势。
- **层序缺陷与修复（真机发见）**：R4 之前 `RefPlayerStage` 在视频之上又叠了一层 `Positioned.fill(GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTapSurface))`，opaque 命中测试把指针事件全吞走，视频里的 `PlayerGestureLayer` 永远收不到事件 → 竖滑亮度/音量、横滑进度、双击、长按在真机上全部失效。修复：把该兜底 tap 检测器移到 `Center(child: video)` **之下**（Stack 首个节点），视频手势层在上优先命中；测试中视频为 0 尺寸 `ColoredBox` 时兜底 tap 仍生效（`p8_5` 锁定唤醒用例不变）。同时把 `PlayerGestureLayer.onTap` 与 `onTapSurface` 统一到同一私有实现 `_onSurfaceTap()`（锁定态只唤醒不做切换）。
- 触觉：`ExpressiveHaptics.play(...)`（唯一出口）；横滑松手 `press`。

### 亮度桥（新增原生能力）

| 文件 | 职责 |
|---|---|
| `lib/ui/player/controller/screen_brightness.dart` | `MethodChannel('mazha/screen_brightness')` 的 `read / set / restore`；`MissingPluginException` / `PlatformException` 时 fail-closed（read→null、set→false） |
| `android/app/src/main/kotlin/com/m3catvod/ScreenBrightnessBridge.kt` | 用 `activity.window.attributes.screenBrightness` 写**窗口级**亮度覆盖，首次 set 保存原值、`restore` 还原；通道 `mazha/screen_brightness` |
| `MainActivity.kt` | 注册行插在 `documents.attach(...)` 之后，避开 P9 的 `ScrubPlayerBridge` hunk |

生命周期：`initState` 读取真实亮度作为起点；`dispose` 调 `ScreenBrightness.restore()`，退出播放器不留下临时亮度。
画面遮罩 `_brightness` 固定为 `1.0`（不再用黑遮罩伪造亮度）。

### 竖向 Slider 反馈

`PlayerLevelSlider({kind, value})`（`ref_level_slider.dart`）：
- 容器 `PlayerHudSurface(pill: false)`（跟随全局玻璃设置），宽 64dp；
- 顶部图标（亮度/音量随数值变化）、tabular 百分比、竖向轨道（8/10dp、手柄 20dp）自下而上填充；
- 语义 `屏幕亮度 42%` / `音量 42%`（`excludeSemantics: true`）；
- 舞台停手 1.2s 后自动隐藏；停手计时沿用原 `_levelHudTimer`。

测试：`p5_4_r4_hud_test` F1–F3（百分比/语义/竖向比例/图标映射/材质跟随玻璃）、G1–G3（drag start 回调带宽度与 localPosition、横竖分离、舞台侧别锁定与真实亮度/音量接线）。

---

## 9. 按压 / 状态反馈

`_PressScale`（`ref_hud_buttons.dart`）统一所有 HUD 控件的按压反馈：

- `Listener` 监听 down / up / cancel → `AnimatedScale`（0.96 ↔ 1，`Curves.easeOut`，时长 `ExpressiveSpringProfile.durationFor(context)`）→ `InkWell`（M3 ink + `onTap`）；
- 热区与动画分离：`AnimatedScale` 只缩放视觉子节点，外层 `SizedBox(height: 48)` 的命中区域不随动画变化；
- Reduce Motion：`ExpressiveSpringProfile.reduceMotionOf(context)` 为真时 `duration = Duration.zero`、不缩放，点击仍生效；
- 触觉：`_PressScale` 统一调用 `unawaited(ExpressiveHaptics.play(level))` —— 返回 `press`、其他段 `selection`、锁定 `toggle`；文件内无 `HapticFeedback.*` 直接调用；
- 播放/暂停图标切换用 `AnimatedSwitcher`（reduce 时只淡入淡出），快进/快退只换状态层，不做果冻弹跳。

测试：`p5_4_r4_hud_test` H1–H3。

---

## 10. 测试与门禁（本轮实测）

| 项 | 结果 |
|---|---|
| `flutter analyze lib test --no-pub` | 569 issues / **0 error**（R3 基线 565） |
| `flutter test --concurrency=1 --no-pub`（全量） | **2574 passed / 9 skipped / 0 failed** |
| 新增 `test/p5_4_r4_hud_test.dart` | 30 passed（A 3 / B 2 / C 4 / D 4 / E 3 / F 3 / G 4 / H 3 / I 4） |
| 重写 `test/p5_4_r3_hud_test.dart` | 28 passed（四入口 Toolbar、选集胶囊、粗型 Slider 8/10/14→18） |
| 受影响回归（10 个玩家相关文件） | 161 passed |
| 既有测试被削弱 | 无：旧守卫只按新 API 更新断言（`PlayerAspectGlyph`、`onEpisodes`、`RefMoreAction` 集合） |

---

## 11. 真机验收证据（Fold6 SM-W9025，内屏 1856×2160 px ≈ 707×823 dp @420dpi）

Release APK 2473（`--dart-define=MAZHA_HLS_PROBE=true`）= 40,566,780 B / SHA-256 `E33491779429E4DD3BF1C5CA5F24D7969598F7411714477007AD581BFCCF6879`，装在真机实测；截图在 `docs/evidence/p5_4_r4/`。

| 截图 | 证明什么 |
|---|---|
| `r4_hud_01_playing.png` | 新 HUD 完整布局：左上椭圆返回 / 右上四入口 Floating Toolbar（字幕·音轨·比例·更多）/ 中央相连三段控制组（玻璃开启、中央段半透明显见后方画面）/ 粗型 Slider / 左下锁定胶囊 + 右下选集胶囊 |
| `r4_hud_02_paused.png` | 暂停态：中央图标 morph 为播放三角，其余一致 |
| `r4_hud_03_episodes.png` | 选集胶囊打开真实选集面板（专线 · 共 1 集 / TC中字） |
| `r4_hud_04_more.png` | 更多面板：清晰度 / 播放速度 / 刷新会话 / 重新解析 — **已无选集入口** |
| `r4_hud_05_aspect_before.png` → `r4_hud_06_aspect_after.png` | 比例即点即切：右上图标从自适应换成 16:9，**画面真实变化**（全宽） |
| `r4_hud_07_brightness.png` | 左侧竖滑：M3 Expressive 竖向 Slider（78% + 亮度图标），真实窗口亮度 |
| `r4_hud_08_volume.png` | 右侧竖滑：竖向 Slider（100% + 音量图标） |
| `r4_hud_09_hseek.png` | 横滑 seek：拖动中时间预览 1:13:19（进度条已到目标），松手后真实 seek |
| `r4_hud_10_progress_drag.png` | 粗型 Slider 拖动：轨道变粗 + 手柄放大 + 拖动波形 + 目标时间 50:36 |
| `r4_hud_11_glass_off.png` | 液态玻璃「关闭」：中央段回退 M3 实色容器（淡紫色实底） |
| `r4_hud_12_glass_standard.png` | 液态玻璃「标准」：中央段半透明，后方画面可见 |
| `r4_hud_13_glass_high.png` | 液态玻璃「高质量」：完整材质（半透 + 折射高光） |
| `r4_hud_14_dynamic_accent.png` | 全局动态取色：主题色改橙色后，中央图标 / 进度条渐变 / 锁定胶囊同步变橙黄 |

未实测项（保持 NOT TESTED）：外屏 / 半折叠 / 展开横屏布局检查；性能采样（GPU 帧耗时）；字幕面板 / 音轨面板动态取色单独截图（面板容器读 `Theme.colorScheme`，与 HUD 同源）。
