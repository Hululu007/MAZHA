# P5-4 播放器 UI 深度重设计 — 实现与验收记录

基线提交：`644a2b25affdf51b1f4772a98a5c1164b687e746`（`fix(player): guard locked hud by zone and honor system bar insets`）
本阶段 APK：**2458**（`--build-number 2458 --dart-define=MAZHA_HLS_PROBE=true`）
设备：Samsung Galaxy Z Fold6 / SM-W9025 / Android 15 / 内屏 1856×2160 px（420dpi ≈ 707.0×822.9 dp）

---

## 1. 交付物

| 类型 | 文件 | 说明 |
| --- | --- | --- |
| 研究 | `docs/player/P5_4_BUNPOD_SOURCE_RESEARCH.md` | BunPod 真实源码逐条取证与采用/不采用判定 |
| 规范 | `docs/player/P5_4_PLAYER_DESIGN_SPEC.md` | 布局契约、Token 表、层级表、进度三段、动效与无障碍 |
| 实现 | `lib/ui/player/stage_v2/ref_hud_tokens.dart` | `PlayerHudTokens`：HUD 唯一 Token 源 |
| 实现 | `lib/ui/player/stage_v2/ref_hud_buttons.dart` | `PlayerHudIconButton` / `PlayerPlayButton` / `PlayerAspectPill` / `PlayerHudCornerClipper` |
| 改造 | `lib/ui/player/stage_v2/ref_player_stage.dart` | HUD 全部常驻控件改用上面三个组件；删除私有 `_IconButton`/`_AspectPill`/`_PlayPauseMorph`/`_RoundedClipper` |
| 改造 | `lib/ui/player/stage_v2/ref_progress.dart` | 命中高度 28→48dp、`PlayerProgressPainter` 公开、三段颜色与几何 Token 化、`RepaintBoundary` |
| 测试 | `test/p5_4_hud_test.dart` | 26 条用例（A–G 组） |
| 证据 | `docs/evidence/p5_4/` | 播放态 / 暂停态 / 锁定态三张内屏截图 |

## 2. Token 表（`PlayerHudTokens`）

| 组 | 项 | 值 | 依据 |
| --- | --- | --- | --- |
| 形状 | `primaryRestCorner` | `ExpressiveTokens.cornerFull` | 播放态正圆（BunPod `play_button.dart` `roundRadius = shortestSide / 2`） |
| 形状 | `primaryPausedCorner` | `cornerMd` = 16 | 暂停态收角（BunPod `_pressedRadius = 16`） |
| 形状 | `assistRestCorner` / `toolRestCorner` | `cornerFull` | 圆形工具键 |
| 形状 | `pillCorner` | `cornerSm` = 8 | 比例胶囊 |
| 形状 | `pressedCornerOf(rest)` | `ExpressivePressGeometry.pressedFrom(rest, level: light)` | 按压收角沿用现有几何体系，不新造弹簧 |
| 尺寸 | `minHit` | 48 | 交互目标下限 |
| 尺寸 | `primaryVisualSize` / `primaryIconSize` | 52 / 36 | 主操作视觉权重最高 |
| 尺寸 | `assistVisualSize` / `assistIconSize` | 44 / 24 | ±10 秒 |
| 尺寸 | `toolVisualSize` / `toolVisualSizeRegular` / `toolIconSize` | 40 / 48 / 22 | 顶栏与底栏轻量工具 |
| 尺寸 | `pillHeight` / `pillPaddingH` | 28 / 10 | 比例胶囊 |
| 字号 | `timeFontSize` / `timeFontSizeActive` | 11 / 12 | 正常 11；拖动中升到 12 + w600 |
| 进度 | `progressHitHeight` | 48 | 热区；视觉画布仍是 `progressCanvasHeight = 14` |
| 进度 | `progressTrackHeight` / `progressGrabTrackHeight` | 3 / 6 | 抓取时加粗（BunPod `4 + 2 * grab` 的同类语义） |
| 进度 | `progressThumbRadius` / `HaloExtra` / `InnerInset` | 6 / 2 / 3 | 拇指只在抓取时出现 |
| 颜色 | `hudForeground` / `hudForegroundMuted` | `0xF2FFFFFF` / `0xB3FFFFFF` | 视频上可读性 |
| 颜色 | `primarySurface` / `assistSurface` / `toolSurface` / `pillSurface` | `0x33` / `0x24` / `0x1A` / `0x33` 白 | **材质按层级递减**，不是所有按钮同一块厚容器 |
| 颜色 | `progressTrack` / `progressBuffered` / `progressThumbHalo` | `0x38FFFFFF` / `0x5CFFFFFF` / `0x66000000` | 三段分明 + 拇指阴影 |
| 间距 | `transportGap` / `progressRowGap` | 34 / 10 | 布局值原样保留（不重排） |
| 动效 | `loadingFade` | 200ms | 缓冲指示器与图标交叉淡入 |

进度条已播段仍是 M3 动态色（`palette.primary → palette.tertiary`，来自海报/Logo 取色），本阶段未改颜色来源。

## 3. 组件语义

- `PlayerHudLevel { primary, assist, tool }` 决定视觉尺寸、表面透明度与触觉等级：主操作 `press`，其余 `selection`，`selected` 覆盖为 `toggle`。
- `PlayerPlayButton`：`cornerFor(playing)` 给静止角（播放正圆 / 暂停 16）；`ExpressiveSpringValue(tier: standard)` 逐帧给半径；`ClipPath(PlayerHudCornerClipper(radius))` 做形状过渡；缓冲时 `_PlayGlyph` 内交叉淡入 `ExpressiveLoadingIndicator`，**形状不变、不阻断点击**（指示器只在 `buffering == true` 时才入树，避免常驻无限动画）。
- `PlayerHudIconButton`：统一包 `ExpressiveIconButton`（形状/按压几何/命中区都来自现有体系），字形切换仍用 `AnimatedSwitcher` + `ExpressiveSpringProfile.durationFor`。
- `PlayerAspectPill`：空串不占位；否则读 Token 的胶囊表面与字号。

## 4. 进度条

- 命中高度 48dp（此前 28dp，低于规范下限），视觉画布仍 14dp，轨道 3dp、抓取态 6dp。
- 三段：缓冲段 `progressBuffered`（仅当 `bw > fw + 0.5` 才画，避免 0 宽噪声）、已播段动态色渐变、未播段 `progressTrack`。
- 拇指只在 `grab > 0.02` 时出现（静止不画圆点），抓取时轨道加粗、拇指带阴影。
- `RepaintBoundary` 包住绘制层，位置刷新只重绘进度层。
- 拖动 → 松手按原路径 `onSeek`，未改 seek 语义；触觉仍是两端 `snap`、其余 `selection`。
- 时间文字：正常 11sp/w500、拖动中升到 12sp/w600（升一级强调）、剩余时间恒为次要色。

## 5. 自动化测试

`test/p5_4_hud_test.dart`（26 条，全通过）：

| 组 | 覆盖 |
| --- | --- |
| A1–A4 | Token 层级单调、形状关系、三段高度、材质透明度递减 |
| B1–B4 | 三层级尺寸与表面色、禁用不触发、命中 ≥48 |
| C1–C4 | `cornerFor` 真值、弹簧终态经 `PlayerHudCornerClipper.radius` 实测、Reduced Motion 直接落位、缓冲态指示器与字形交叉淡入且仍可点 |
| D1 | 比例胶囊 |
| E1–E5 | 进度命中 48、`PlayerProgressPainter.fraction/bufferedFraction`、点按 seek、拖动回调 + 松手 seek、禁用 |
| F1–F3 | 触觉分级（注入 `ExpressiveHapticsPlatform` 假实现） |
| G1–G5 | 源码守卫：旧私有组件已删除、控件级裸色已清零、`bw > fw + 0.5` 仍在、面板层不引 HUD Token、锁定真值表与 `safe.top` 仍在 |

旧的四个守卫（`p5_1_icon_button` / `p5_2_motion` / `p9_bunpod_convergence` / `p5_3_4_alpha_ui`）因按钮层下沉到 `ref_hud_buttons.dart` 而跟随，断言强度只增不减：仍要求 `ExpressiveIconButton` 与 `ExpressiveSpringProfile.durationFor` 是唯一来源，且**两个文件都不许出现** `pressedRadius:` 字面量与 `Icons.play_arrow_rounded`。

## 6. 质量门禁

| 项 | 结果 |
| --- | --- |
| `flutter analyze lib --no-pub` | 363 issues / **0 error**（基线 364，少 1 因 `_IconButton.filled` 已删除） |
| `flutter analyze lib test --no-pub` | 512 issues / **0 error** |
| 受影响 9 文件合跑 | **179 passed** |
| 全量 `flutter test --concurrency=1` | **2534 passed / 9 skipped / 0 failed** |
| Release APK | 2458 = 40,574,836 B / SHA-256 `3CD8C35205A3048A518B962CC79DD7F7F3D794E02C9C3B5EB4F771EDF63206E5` |

## 7. 真机证据（内屏 1856×2160，方向：竖屏，折叠状态：展开）

| 截图 | 证明 |
| --- | --- |
| `p5_4_hud_playing_2458.png` | 播放态：关闭键 / 比例胶囊 + 比例键 + 设置键 / −10 · 暂停(正圆) · +10 / 时间 + 进度 + 剩余 / 锁定 · 字幕 · 音轨，全部走 Token 材质 |
| `p5_4_hud_paused_2458.png` | 暂停态：主键从正圆**弹簧收角成圆角方形**并显示播放三角（形状变化有真实状态依据） |
| `p5_4_hud_locked_2458.png` | 锁定态：只留解锁键 + 「已锁定 · 点按左下角解锁」，其余分区全部隐藏（R1 真值表未被本轮改动破坏） |

## 8. 能力矩阵

| 项 | 结论 | 证据 |
| --- | --- | --- |
| 常驻控件统一形状/重量/图标尺寸 | **PASS** | 三张真机截图 + B1–B4 |
| 进度条三段分明 | **PASS**（缓冲段随真实 `bufferedPosition` 出现） | E1–E5 + 播放态截图 |
| 播放/暂停形状 morph（含 Reduced Motion） | **PASS** | 暂停态截图 + C1–C3 |
| 缓冲加载态不伪造进度 | **PASS** | C4（指示器只在 buffering 时入树） |
| 锁定分区真值表 | **PASS** | 锁定态截图 + G5 + E1–E2 |
| 顶栏 Insets 避让 | **PASS**（`mq.padding`，沉浸态为 0 时不额外下推） | G3 |
| 关闭 / ±10s / 字幕 / 音轨 / 比例 / 设置入口仍在原位 | **PASS** | 截图 + C1–C6（入口唯一性） |
| 设置面板与字幕面板内部未改 | **PASS** | 面板层无 `ref_hud_*` 引用（G4） |
| 拖动中时间文字升级 | **PARTIAL** | 代码与单测到位；真机拖动截图未拿到（见 §9） |
| HLS 多码率切档 / 恢复 automatic | **NOT TESTED** | 与 P5-3-4 遗留项同一原因，未因本轮标 PASS |
| 外屏 / 半折叠 / 展开横屏 | **NOT TESTED** | 需物理折叠或旋转，本轮未采 |

## 9. 已知限制

1. **真机拖动截图未拿到**：`adb shell input motionevent DOWN/MOVE` 在暂停态下未能稳定触发拖动，本轮不伪造该证据。
2. **物理形态未覆盖**：外屏（968×2376）与半折叠需要手动折叠设备；展开横屏需要改系统旋转，均未在本轮执行。
3. **HUD 自动隐藏与点击的时序**：真机上控制层 3 秒自动隐藏，隐藏后的首次点击只负责唤出控制层；这是既有行为，不是本轮引入。抓证据时必须「先唤出、窗口内再点」。
4. **P9 载体**：`ref_player_stage.dart` 同时承载 P9 scrub WIP，本次提交用 hunk 隔离，工作区 P9 内容原样保留。
