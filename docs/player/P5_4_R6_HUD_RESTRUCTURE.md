# P5-4-R6 播放器控件形态重构与材质交互修复

> 基线：P5-4-R5 本地提交 `82c237c` / `2e139b0`（其上为 R4 已推送 `2105d6c`）。
> 范围：**生产播放器**（`lib/ui/player/**`）与配套测试；不改播放内核、不改 P9 工作区。
> 结论口径：`PASS / PARTIAL / NOT TESTED`。

## 0. 改动文件

| 文件 | 内容 |
|---|---|
| `lib/ui/player/stage_v2/ref_hud_tokens.dart` | R6 Token：`toolbarInnerRadius`、`groupInnerRadius`、`progressStop*`、`levelInsetPad`、`groupSideFill`、`stopMark`、`played` |
| `lib/ui/player/stage_v2/ref_hud_buttons.dart` | `_PressScale` Material 形状裁剪 + InkWell 圆角/焦点轮廓；Connected 控制组与 Connected 工具栏的分段圆角；玻璃状态下的侧段透明 |
| `lib/ui/player/stage_v2/ref_progress.dart` | 纯色粗型 Slider（去渐变）+ Stops 渲染接口 |
| `lib/ui/player/stage_v2/ref_level_slider.dart` | `Inset icon / Vertical / Size L` 亮度/音量滑块 |
| `lib/ui/player/stage_v2/ref_more_sheet.dart` | `Vertical menu with gap`（独立圆角项、各自热区与按压裁剪） |
| `test/p5_4_r6_hud_test.dart` | 新增 28 条 R6 守卫测试（A/B/C/D/E/G/H） |
| `test/p5_4_r4_hud_test.dart` | E2 断言由「渐变端色」改为「纯色三段」（R6 语义，未削弱） |

## 1. A — 中央播放控制组（快退 | 播放/暂停 | 快进）

**参数（`PlayerHudTokens`，唯一来源）**

| 项 | 值 |
|---|---|
| 组高 / 外轮廓半径 | `groupHeight = 56` / `groupRadius = 28`（pill） |
| 内部连接边界半径 | `groupInnerRadius = 8` |
| 分段 | 左右 `groupSideFlexInt = 2`，中央 `groupHeroFlexInt = 3`（主操作更宽） |
| 段间连接 | `groupSeam = 2` |
| 图标 | 侧段 24，中央 30（`groupIcon` / `groupHeroIcon`） |

**形态**：三段在一个 pill 轮廓内**连续**排布；侧段之间共用边界（首/末段只在外侧两角用 pill 半径 `28`，靠内侧两角用 `groupInnerRadius = 8`；中间段四角均为 `8`）。没有三个独立圆形、没有把三个图标塞进一个矩形。

**颜色（全部来自 `Theme.of(context).colorScheme`）**

- 玻璃关：侧段 `PlayerHudTokens.groupSideFill(scheme, glass:false) = scheme.surfaceContainerHighest`（M3 深灰次级容器）；
- 玻璃开：侧段**透明**（`groupSideFill(..., glass:true) = 0x00000000`），中央段 `heroFill(scheme, glass:true) = scheme.primary @ heroFilmAlpha(0.12)`，避免实色盖住整组玻璃表面；
- 中央段玻璃关：`heroFill = scheme.primary`，前景 `heroForeground = scheme.onPrimary`。

**功能保留**：`-10s`（`onSeekBy(-10)`）、`播放/暂停`（`onPlayPause`）、`+10s`（`onSeekBy(10)`）——未改成切集，未改播放状态管理。

## 2. B — 进度条（纯色粗型 Slider + Stops 接口）

**去渐变**：`PlayerProgressPainter` 删除了 `accentEnd` 与 `LinearGradient`；已播放段 `..color = accent`（`PlayerHudTokens.played(scheme) = scheme.primary`）单一纯色；未播放段 `trackColor = PlayerHudTokens.track(scheme)`；缓冲段 `bufferedColor = PlayerHudTokens.buffered(scheme)`。

**粗型尺寸**（沿用 R4 Token）：轨道 8（空闲）/ 10（拖动），手柄 14 / 18（拖动），画布 20，命中热区 `progressHitHeight = minTapTarget = 48`。

**Stops 接口**：`RefProgressBar({stops = const <Duration>[]})`；`build` 把 `Duration` 映射为 `s / duration`（只保留 `0 < s < duration` 的刻度），传给 painter 的 `stops: List<double>`；painter 在轨道上画低干扰、统一标记（`progressStopWidth = 2`、`progressStopHeight = 8`、两端 `progressStopInset = 12` 不遮挡手柄/端点），位于手柄之下，不影响点击/拖动 seek。

**数据来源核查**：生产代码中**不存在**章节/片段/时间点数据（`lib/dev/player_proto/proto_widgets.dart` 的 `chapters` 为开发原型占位，不参与生产）；本轮不编造时间点——Stops 渲染接口已实现并在单测中用注入数据验证，生产数据流为 **空列表**，B 的「Stops 业务接入」标为 **PARTIAL**（无真实数据源，不是视觉或接口缺失）。

## 3. C — 亮度 / 音量 Slider（Inset icon / Vertical / Size L）

**参数**：`levelWidth = 76`、`levelSliderHeight = 208`（Size L 竖向）、轨道 `levelTrackWidth = 16`、手柄 `levelThumb = 26`、内嵌图标 `levelInsetIcon = 22`、图标 well `levelInsetWell = 40`（圆形）、底部留白 `levelInsetPad = 8`、数值 `levelValueFontSize = 13`。

**结构**：`PlayerHudSurface` → 76×208 竖向画布 → 自上而下：百分比数值（tabular，真实值）、竖向轨道与手柄（自下而上填充）、底部圆形图标 well。图标**嵌入**轨道画布内部（不是外挂一行），随真实数值切换：
- 亮度：`brightness_low_rounded` / `brightness_medium_rounded` / `light_mode_rounded`；
- 音量：`volume_off_rounded`（0）/ `volume_down_rounded`（<0.5）/ `volume_up_rounded`（≥0.5）。

**真实控制链路（保留）**：左侧上下滑 → `_screenBrightness`（`ScreenBrightness.set` 原生窗口亮度桥 `mazha/screen_brightness`，释放后 `ScreenBrightness.restore`）；右侧上下滑 → `_facade.setVolume`；`onVerticalDragStart` 锁定侧别、`onVerticalDragUpdate` 不再按位置重判；1.2s 定时器自动隐藏 `_levelHudKind`。Reduced Motion 下按压缩放 `Duration.zero`（全局 `ExpressiveSpringProfile.reduceMotionOf`），不改手势逻辑。

## 4. D — 右上 Connected button group（字幕 / 音轨 / 比例 / 更多）

- 一个 `PlayerHudSurface`（pill），内部四段各 48×48、`toolbarIcon = 22`、`toolbarSeam = 2`。
- 圆角：首段仅左上/左下用 `toolbarRadius(=24)`，右上/右下用 `toolbarInnerRadius = 8`；中间两段四角 `8`；末段镜像。四段之间有 1dp 分隔线（seam 内），每段独立 `InkWell`（各自 `borderRadius` 与独立回调、独立 `Semantics` label、支持焦点，焦点在自身轮廓画 2dp 主色描边）。
- 图标：字幕 `Icons.subtitles_rounded`、音轨 `Icons.queue_music_rounded`（非喇叭类）、比例 `PlayerAspectGlyph.iconFor(label)`、更多 `Icons.more_horiz_rounded`。
- 业务保留：`onSubtitle` / `onAudio` / `onAspect` / `onSettings`（更多）。

## 5. E — 更多菜单（Vertical menu with gap）

`RefMoreSheet` 由 `PlayerPanel*` 列表改为独立条目：`kMoreMenuItemGap = 12`，每条独立圆角表面（`ExpressiveTokens.cornerLg`）+ `MotionPressable`（`restRadius: cornerLg`，`pressedRadius: ExpressivePressGeometry.pressedFrom(cornerLg, level: light)`），各自 48dp+ 热区、各自按压按条目轮廓裁剪；颜色来自 `PlayerPanelSkin.of(context)`（全局 `ColorScheme` 派生，R5 修正未回退）。

条目：清晰度 / 播放速度 / 刷新会话 / 重新解析（+ 有线路时切换线路 + 调试构建的测试源）；**不含**字幕/音轨/比例/选集等已在别处提供的入口。打开/关闭/返回仍走 `showPlayerPanel` 的 `Navigator.pop` 链路。

## 6. F — 液态玻璃无法透视视频：根因定位（本轮 PARTIAL）

**检查链路**：`PlayerHudSurface` → `PlayerPlaybackGroup` → `PlayerHudScope` → `LiquidGlass` / `LiquidGlassHost` → `lib/ui/liquid_glass_capture.dart` 的 `_LiquidGlassHostLayer._capture()`。

**根因（运行时 + 源码双证据）**：

1. 视频渲染在 `lib/ui/player/widgets/player_video_surface.dart`：`VideoPlayer(controller)`（`video_player` 2.14.1 / `video_player_android` 2.12.2，默认 `viewType = textureView`），在 Flutter 层对应 **`TextureLayer`**（`TextureBox` → `TextureLayer`，由 `SceneBuilder.addTexture` 加入场景）。
2. 液态玻璃的"背景采样"来自每帧自绘的 **atlas 快照**（`_frozen`），由 `_Replay` 遍历场景层得到；`_LiquidGlassHostLayer._capture()` 通过 `_gather`（仅递归 `ContainerLayer`）与 `_Replay._walk`（`:953-989`）重组场景。
3. `_Replay._walk` 的 `switch` 只处理 `_LiquidGlassLayer`（同帧已捕获则跳过）、`PictureLayer`、`_LiquidGlassVeilLayer`、`ContainerLayer`——**没有 `TextureLayer` 分支**（也没有其它外部纹理层）→ 视频纹理不进 atlas，玻璃着色器采到的背景里**不含视频画面**（只剩其下方的静态/HUD 内容或空）。
4. `_snapshot` 的 `toImageSync` 只能把记录到的绘制（Picture）栅格化，无法把 GPU 外部纹理编进这张图。

**因此**：现有 shader 参数（模糊/折射/色散）作用于一张"没有视频的 atlas"，表现为用户看到的「玻璃按钮不透视视频」。单纯调 alpha 无法解决。

**可行路径（未在本轮实施，需另立阶段评估）**：
- 在 `_Replay`/`_capture` 里识别 `TextureLayer`，用 `SceneBuilder.addTexture(textureId, …)` 把纹理编进一个临时 `Scene`，再用 `Scene.toImageSync()` 取帧合成进 atlas（需要 `TextureLayer` 的 textureId/rect/滤镜与 Engine 合成时序，存在延迟与性能风险）；
- 或用 `BackdropFilter` + `ImageFilter.shader`（Impeller 支持）直接对真实后景采样（改动面在 HUD 层，需验证与 `LiquidGlass` 现有实现的关系）；
- 或在 Android 侧用 `PixelCopy`/已有 `ScrubPlayerBridge`（P9 WIP，本轮不触碰）取视频帧。
- 本轮遵守「不改整个播放引擎、不引入高频昂贵截图、不用假背景」，未硬接，**F 标 PARTIAL**；关闭玻璃时正常回退 M3 实色容器（`groupSideFill` / `heroFill`）已验证（测试 I/C 组与真机）。

## 7. G — 四方块阴影 / 按压反馈

- 旧实现：`_PressScale` 的 `InkWell` 没有把 ink 裁到按钮轮廓（`Material` 未带形状裁剪），按压时出现矩形 splash/highlight 方块（R5 真机证据 `docs/evidence/p5_4_r5/b_press_01_back.png` 可见返回按钮外的灰色方块）。
- 新实现：`_PressScale` 用 `Material(type: MaterialType.transparency, shape: RoundedRectangleBorder(borderRadius), clipBehavior: Clip.antiAlias)` 包裹 `InkWell(borderRadius: …)`；`focusColor/hoverColor/splashColor/highlightColor` 设为低干扰主题色；`onFocusChange` 驱动 2dp 主色焦点轮廓；`Listener` + `AnimatedScale(0.96)` 保持，外层热区不随缩放缩小。
- 每类控件传入自己的轮廓半径：返回椭圆（胶囊）、工具栏四段各自分段圆角、控制组三段各自分段圆角、锁/选集胶囊、更多菜单项 `cornerLg`。
- 触觉统一保留（`ExpressiveHaptics.play`），Reduced Motion 下缩放时长 `Duration.zero`。

## 8. H — 一致性

- 全 HUD 的颜色一律来自 `Theme.of(context).colorScheme`（Token 断言：`ref_hud_tokens.dart` 无 `Colors.`）。
- 形态族：返回/工具栏/中央组 = 连体胶囊；锁/选集 = 同族横向胶囊；进度条 = 粗型纯色 Slider；亮度/音量 = Size L 竖向 inset-icon Slider；更多 = 带间距独立项。
- 未恢复：花瓣按钮、R2 深色玻璃方案、进度条渐变、四方块按压阴影。

## 9. 测试与门禁（本轮实测）

| 命令 | 结果 |
|---|---|
| `flutter analyze lib test --no-pub` | **0 error**（577 issues = 136 warning + 441 info，均为既有级别） |
| `flutter test --no-pub --concurrency=1 test/p5_4_r6_hud_test.dart` | **28 passed** |
| `flutter test --no-pub --concurrency=1 test/p5_4_r4_hud_test.dart` | 30 passed |
| `flutter test --no-pub --concurrency=1 test/p5_4_r3_hud_test.dart` | 28 passed |
| 9 个播放器相关测试文件合跑 | **139 passed** |
| 全量 `flutter test --concurrency=1 --no-pub` | **2611 passed / 9 skipped / 0 failed** |

Release APK：`flutter build apk --release --build-number 2475 --dart-define=MAZHA_HLS_PROBE=true` → 40,576,676 B，SHA-256 `0DEC8B8A8F66B2596BE33FD0A1F70CD587804143CD570D095F656E473337FE28`，已 `adb install -r` 到 Fold6（`versionCode=2475`）。

## 10. 真机证据（Galaxy Z Fold6 SM-W9025，内屏 1856×2160 @420dpi，竖屏）

APK：`app-release-2475.apk`，40,576,676 B，SHA-256 `0DEC8B8A8F66B2596BE33FD0A1F70CD587804143CD570D095F656E473337FE28`，`versionCode=2475`。
主题：橙色（全局主题色），液态玻璃三档在设置中切换后各截一张。

| 文件 | 说明 |
|---|---|
| `docs/evidence/p5_4_r6/r6_01_hud_glass_high.png` | 液态玻璃=高质量：新 HUD 全貌（左上返回胶囊 / 右上 Connected 四段 / 中央 快退·暂停·快进 连续三连胶囊、中央段更亮 / 纯色粗型进度条 / 左下锁定 / 右下选集） |
| `docs/evidence/p5_4_r6/r6_01b_hud_glass_standard.png` | 液态玻璃=标准：同一位置，控制组半透、可见后方视频 |
| `docs/evidence/p5_4_r6/r6_01c_hud_glass_off.png` | 液态玻璃=关闭：回退 M3 实色容器（中央段 `primary` 实色、侧段 `surfaceContainerHighest`） |
| `docs/evidence/p5_4_r6/r6_02_press_center.png` | 中央段按压（hold）：高亮只落在中央段轮廓内（按分区裁剪），无矩形方块 |
| `docs/evidence/p5_4_r6/r6_03_press_audio.png` | 右上第二段（音轨）按压（hold）：高亮仅限该段分段轮廓内 |
| `docs/evidence/p5_4_r6/r6_04_brightness.png` | 左竖滑亮度：Size L 竖向 inset-icon Slider（69%）、图标嵌入底部圆形 well |
| `docs/evidence/p5_4_r6/r6_05_volume.png` | 右竖滑音量：Size L 竖向 inset-icon Slider（100%，音量图标） |
| `docs/evidence/p5_4_r6/r6_06_more_menu.png` | 更多：Vertical menu with gap（各条目独立圆角块、间距 12dp；无字幕/音轨/比例/选集重复入口） |
| `docs/evidence/p5_4_r6/r6_07_episodes.png` | 选集面板（从详情页进入，vod 非空） |
| `docs/evidence/p5_4_r6/r6_09_progress_drag.png` | 进度条拖动（粗轨 + 放大的手柄 + 纯色已播放段，无渐变） |
| `docs/evidence/p5_4_r6/r6_10_glass_high_crop.png` | F 对照裁剪：高质量玻璃中央组（不透视视频、呈深色） |
| `docs/evidence/p5_4_r6/r6_11_glass_standard_crop.png` | F 对照裁剪：标准玻璃中央组（半透、可辨后方视频） |

**F 结论细则**：标准档下控制组半透、能辨认出视频明暗，但这是玻璃层 alpha 叠在视频之上的透出，着色器 atlas 中**没有**视频纹理（`_Replay._walk` 不处理 `TextureLayer`，见 §6）——不是实时折射/色散的透视；高质量档下玻璃更实，视频内容不可辨。故 F 记为 **PARTIAL**：根因已定位，标准/高质量存在可验证差异，但「玻璃采样真实视频」未实现。

**未实测（NOT TESTED）**：外屏竖屏、半折叠、展开横屏、Reduced Motion 真机对照、帧耗时采样（本轮未做）；Stops 有真实数据时的点击定位（无数据源）。
**已保持**：R4/R5 验证过的手势链路（亮度/音量竖滑、横滑 seek、锁定、选集胶囊、比例循环）未被 R6 改动破坏（同一套 `_withGestures` / `_openLibrary` / `_cycleAspect` 代码路径）。
