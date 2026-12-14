# P5-4-A BunPod 真实源码研究（MAZHA 播放器 HUD）

> 基线：`644a2b25affdf51b1f4772a98a5c1164b687e746`（P5-3-4-α-R1 收口）。
> 研究来自 BunPod 实际源码 `C:\pt\bunpod\repo`（Flutter 工程，360 个 `.dart`），
> 未使用任何历史映射文档或截图作为结论依据。
> 本文只记录**机制**；不复制 BunPod 的 GPL 代码、品牌资源或品牌 Token。

## 0. 研究范围与依赖

| 项 | 事实 |
|---|---|
| 工程类型 | Flutter（非 Compose）：`material_ui ^1.9.0`、`motor ^1.1.0`、`haptic_feedback ^0.8.0`、`google_fonts ^9.0.0` |
| 内置包 | `packages/expressive_loading_indicator`、`expressive_refresh_indicator`、`expressive_shapes`、`expressive_sheet`、`expressive_snack`、`material_wavy_progress_indicator` |
| 播放器文件 | `lib/features/player/widgets/{play_button,seek_button,player_controls,player_progress}.dart`、`lib/common/values/shape_values.dart`、`lib/common/helpers/haptics_helper.dart` |
| 弹簧预设 | `motor-1.1.0/lib/src/motion.dart`（`MaterialSpringMotion.expressive*`） |

结论的使用方式：**只迁移可独立实现的机制**（弹簧参数、形状拓扑、状态机、触觉分级、热区策略），
MAZHA 用自己的 `ExpressiveTokens` / `ExpressiveControlGeometry` 表达同样语义。

## 1. 按钮

### 1.1 Play/Pause 主按钮 — `lib/features/player/widgets/play_button.dart`

- 形状：`RoundedSuperellipseBorder`（通过 `ShapeBorderClipper` 裁剪），不是 `BorderRadius` 圆角矩形。
- 半径真值表（`build` 内）：

  ```dart
  final roundRadius  = constraints.biggest.shortestSide / 2;   // 圆
  final pausedRadius = roundRadius * 0.42;                     // 暂停 = 收窄的超椭圆
  final target = _down && !reduce ? 16.0                       // 按下
               : (playing ? roundRadius : pausedRadius);       // 播放 / 暂停
  ```

- 动画：`SingleMotionBuilder(motion: MaterialSpringMotion.expressiveSpatialFast(), value: target)`
  —— 按下时的 16 与播放/暂停之间的两个静息形状用**同一套弹簧**驱动。
- 加载态：`loading == true` 时 72dp `LoadingIndicator` 与 56dp 图标做 200ms `AnimatedOpacity` 交叉淡入；
  加载不改变形状，也不额外画进度环。
- 交互壳：`Material(color) + InkWell(onTap, onTapDown, onTapUp, onTapCancel)` —— 按下态由指针事件驱动，不靠 `GestureDetector`。

**MAZHA 对应**：`lib/ui/player/stage_v2/ref_player_stage.dart` 的 `_PlayPauseMorph`
（`_side 52` / `_iconSize 36` / `_pausedRadius 16` / `ExpressiveSpringValue(tier: standard)`）。
**判定：改造**。保留「播放=圆、暂停=收窄」语义与弹簧驱动，但把半径从写死的 16 改为
`PlayerHudTokens.primaryPressedCorner`，并补上 BunPod 有而 MAZHA 缺的两点：
① 缓冲时按钮内交叉淡入 `ExpressiveLoadingIndicator`（MAZHA 已有该组件）；
② 形状与图标各自独立过渡，避免「换图标顺便换形状」的耦合。

### 1.2 Seek 按钮 — `lib/features/player/widgets/seek_button.dart`

- 静止 `roundRadius = shortestSide / 2`；按下 `radius = roundRadius + (12 - roundRadius) * t`，`t` 来自 `expressiveSpatialFast`。
- 图标：`Icons.replay_10_rounded` / `forward_10_rounded`，size **28**。
- 底色：`colorScheme.surfaceContainerHighest` —— **有表面材质**，不是裸图标。

**MAZHA 对应**：`_IconButton`（包 `ExpressiveIconButton`，`visualSize: compact ? 40 : 48`）。
**判定：改造（关键差异）**。MAZHA 的 ±10 目前是**裸图标**，BunPod 是**有色表面 + 超椭圆**。
本次给辅助按钮补统一表面（`PlayerHudTokens.assistSurface` 半透明 + 超椭圆 + 按压缩角），
但**不加** BunPod 的 2×2 簇与「下载/收藏」按钮（MAZHA 布局已定，见任务书 §3.1）。

### 1.3 按钮层级（结论）

| 层级 | BunPod 依据 | MAZHA 落地 |
|---|---|---|
| 主 | 播放键：最大尺寸 + 实色 + 圆/收窄 morph | 52dp + `primaryContainer` 系半透明 + morph |
| 辅 | ±10：中等尺寸 + `surfaceContainerHighest` 表面 | 44dp 视觉 + 统一 assist 表面 |
| 工具 | 顶栏/底部：小尺寸、无强底色 | 40dp 视觉 + `toolSurface`（更低透明度） |

## 2. 进度条 — `lib/features/player/widgets/player_progress.dart`

- 热区：`SizedBox(height: 48)`（**48dp**），视觉高度 4–6dp —— 视觉与热区分离。
- 三段：`trackColor: onSurface.withValues(alpha: 0.14)`（未播）、`value` 段（已播，`primary`）、
  `stopIndicatorColor: primary`（当前点）；缓冲由内核 `buffered` 另画（MAZHA 已有）。
- 拖拽反馈：`SingleMotionBuilder(expressiveSpatialFast, value: dragging ? 1 : 0)` 驱动
  `strokeWidth: 4 + 2 * grab`、`stopIndicatorWidth: 4 + 2 * grab`、`amplitude: 3 * (1 - grab)`。
- 触觉分级：`start → light`、`0.0/1.0 → rigid`、跨 1/20 刻度 → `selection`、点按 → `light`。
- 时间文字：`GoogleFonts.unbounded(fontSize 56, w700, letterSpacing -2, tabularFigures)`；
  无拖动显示 `Played` 或 `-剩余`（二者互斥，不并排堆叠）。
- 波浪形状 `WavyLinearProgressIndicator`（`packages/material_wavy_progress_indicator/lib/src/wavy_linear_progress_indicator.dart`，1139 行）
  的参数：`value / color / trackColor / stopIndicatorColor / strokeWidth / stopIndicatorWidth /
  trackGap / amplitude / wavelength / waveSpeed`，常量 `_kFullAmplitudeProgressMin 0.1`、
  `_kFullAmplitudeProgressMax 0.9`、`_kIndeterminateDurationMilliseconds 1800`。

**MAZHA 对应**：`lib/ui/player/stage_v2/ref_progress.dart`（261 行，`RefProgressBar` + `_BarPainter`）。
**判定：改造**。MAZHA 已有三段（轨道 `0x38FFFFFF`、缓冲 `0x5CFFFFFF`、已播放 primary→tertiary 渐变）
与 grab 弹簧、10% 刻度触觉 —— 这三项**保留**。缺口：
① 热区只有 **28dp**，低于 48dp 要求 → 提到 `PlayerHudTokens.progressHitHeight = 48`；
② 三段的色值与高度散落在 `_BarPainter` → 收进 token；
③ 拖动时缺「当前时间/剩余时间」的层级切换 → 拖动时剩余时间降透明度、当前时间升字重。
**不采用**：波浪振幅（`amplitude`）—— 任务书 §3.3 明确「不得使用加载波浪动画代替播放进度」，
MAZHA 的进度是直条 + 渐变，波浪只在 BunPod 的无障碍/风格语境成立，不迁移。

## 3. 视觉系统

- 形状目录：`lib/common/values/shape_values.dart` —— `MaterialShapes.clover4Leaf ↔ cookie7Sided`，
  过渡用 `MaterialShapeBorder.lerpTo(focused, t)`（同一拓扑族内插值，不硬切）。
- 形状循环：`lib/features/versionarte/widgets/morphing_shape_badge.dart` ——
  `RoundedPolygon from → to` + `MaterialSpringMotion.expressiveSpatialDefault()` + `restBetween: 700ms`；
  Reduced Motion 时**停在静息形状**（不呼吸），而不是改成淡入淡出。
- 材质：BunPod 的按钮底是 `surfaceContainerHighest` 实色或 `onSurface` 反色，不做高斯模糊；
  半透明只用于遮罩层。

**MAZHA 对应**：`lib/ui/expressive/expressive_geometry_profile.dart` 的
`ExpressiveShapeCatalog` / `ExpressivePressGeometry` / `ExpressiveControlGeometry`，以及 `lib/ui/shape.dart` 的
`RoundedSuperellipseBorder` 常量。
**判定：采用机制，自建 Token**。MAZHA 已有超椭圆与按压缩角几何（`pressedFrom(rest, level:)`），
缺的是**播放器域内的一组具名常量**（角、尺寸、透明度、时长、触觉等级各一处定义），
本次建 `PlayerHudTokens` 收口；形状拓扑**不引入** clover/cookie（属 BunPod 品牌语言），
沿用 MAZHA 的圆→收窄超椭圆（有真实状态依据：播放=圆，暂停=收窄）。

## 4. 动画与交互

| 机制 | BunPod 实现 | MAZHA 落地 |
|---|---|---|
| 按钮按压缩角 | `expressiveSpatialFast` 驱动半径 | `MotionPressable` + `ExpressivePressGeometry`（已有） |
| 状态过渡（播放/暂停） | `SingleMotionBuilder` 弹簧 | `ExpressiveSpringValue(tier: standard)`（已有） |
| 进度 grab | 弹簧驱动高度/拇指 | `ExpressiveSpringValue(grab)`（已有，本次 token 化） |
| 加载 | 200ms 交叉淡入 `LoadingIndicator` | `ExpressiveLoadingIndicator` + 200ms 交叉淡入（本次补） |
| 触觉 | `Haptics.vibrate(type)` 九档 | `ExpressiveHaptics`（press/selection/toggle/snap）分级映射到 token |
| Reduced Motion | 停在静息形状、取消计时器 | `ExpressiveSpringProfile.durationFor/reduceMotionOf`（已有） |

**弹簧参数对照**（motor 1.1.0）：`expressiveSpatialFast` = damping 0.6 / stiffness 800；
`expressiveSpatialDefault` = 0.8 / 380；`expressiveEffectsFast` = 1 / 3800。
MAZHA 的对应物是 `ExpressiveTokens.spatialFast/spatialDefault/effectsFast`（`ExpressiveSpringProfile` 预设），
**参数体系不同但语义一一对应**，因此不引入 motor 依赖，也不改现有预设。

## 5. 采用 / 改造 / 不采用 一览

| BunPod 机制 | 判定 | 理由 |
|---|---|---|
| 超椭圆形状 + 状态真值表（圆/收窄） | 采用 | MAZHA 已有超椭圆能力，语义与「播放=圆、暂停=收窄」一致 |
| 辅助按钮有表面材质 | 采用 | 修复 MAZHA「±10 裸图标」的层级缺失 |
| 播放键 loading 交叉淡入 | 采用 | 缓冲态现在只能靠进度条判断，按钮应有反馈 |
| 48dp 热区（视觉 4–6dp） | 采用 | 现 28dp 不满足任务书 §3.3/§8 |
| 触觉分级（light/selection/rigid/snap） | 采用（映射到 ExpressiveHaptics） | MAZHA 已有分级 API |
| 波浪振幅 `amplitude` | 不采用 | 任务书禁止波浪冒充播放进度 |
| clover/cookie 品牌形状 | 不采用 | BunPod 品牌语言，且无状态依据 |
| 2×2 控制簇 / 下载·收藏按钮 | 不采用 | 会重排 MAZHA 已定布局（任务书 §3.1 禁止） |
| motor 依赖 | 不采用 | MAZHA 自有 `ExpressiveSpringProfile`，引入等于第二套弹簧体系 |
| GoogleFonts 字体 | 不采用 | 会引入网络字体与品牌差异；MAZHA 用系统 tabular 数字 |

## 6. 复现方式

```powershell
# BunPod
Get-Content C:\pt\bunpod\repo\lib\features\player\widgets\play_button.dart
Get-Content C:\pt\bunpod\repo\lib\features\player\widgets\seek_button.dart
Get-Content C:\pt\bunpod\repo\lib\features\player\widgets\player_progress.dart
Select-String -Path C:\Users\Administrator\AppData\Local\Pub\Cache\hosted\pub.dev\motor-1.1.0\lib\src\motion.dart -Pattern "expressiveSpatialFast|damping|stiffness"

# MAZHA
Select-String -Path lib\ui\player\stage_v2\ref_progress.dart -Pattern "height: 28|_BarPainter|_hapticFor"
```

---

## 附录 R1（P5-4-R1 修订，取代本文早期「不采用」结论）

P5-4 首轮把 clover/cookie 形状、2×2 控制簇、Wave Amplitude 判为「不采用」，理由是当时的任务书禁止「用波浪冒充进度」并把品牌形状视为皮肤。P5-4-R1 重新划界后，结论改动如下（完整依据见 `docs/player/P5_4_R1_SHAPE_AND_ASPECT_MAPPING.md`）：

| 机制 | P5-4 首轮 | R1 修订 | 依据 |
|---|---|---|---|
| clover4Leaf / cookie7Sided | 不采用（视为品牌皮肤） | **采用设计机制**：一族共享静息形状、按压换紧一档、只有真有二态的键换第三枚 | BunPod `shape_values.dart` 的 `cover/coverFocused/coverBorder(t)`；`play_button.dart` 的 radius 三段；`morphing_shape_badge.dart` 的 from→to + restBetween |
| 2×2 控制簇 | 不采用（怕照搬布局） | **采用簇语义与间距**（`_heroGap 8` / `_innerGap 6`），不搬 2×2 的具体功能格 | BunPod `player_controls.dart` |
| Wave Amplitude | 不采用（怕冒充进度） | **采用，但只做拖动反馈**：`amplitude = 3 * grab`，松手归零、停表 | BunPod `player_progress.dart` 的 `amplitude: 3 * (1 - grab)` 与 `strokeWidth: 4 + 2 * grab` |
| motor | 不采用（怕重复依赖） | **本来就在用**（`motor: ^1.1.0`，MIT，P3-2 起），`ExpressiveSpringProfile` 已把 BunPod 同款预设登记成档位 | `pubspec.yaml`、`motor-1.1.0/LICENSE`、`expressive_spring_profile.dart` 档位表 |
| GoogleFonts | 不采用（一句话带过） | **仍不采用，但给出可比证据**：离线静默回退、Unbounded 无 CJK、APK 体积、与既有字阶并行 | `grep google_fonts lib/` = 0；`FontFeature.tabularFigures` 全仓 30+ 处（含 `ref_player_stage.dart:675/691`）；`theme/app_theme.dart:60` |

仍然成立的「不采用」：2×2 里 BunPod 专属的下载/收藏格（MAZHA 无此业务，不得为空按钮凑格）；`RoundedSuperellipseBorder` 类型（`material_ui` 未导出，改用 `ExpressiveShapes` 的 M3 形状 + `clipperOf`）；逐集大号 Unbounded 时间码（见上）。
