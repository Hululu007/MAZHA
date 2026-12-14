# P5-4-R1 — BunPod 机制重估 / MAZHA 造型家族 / 比例即点即切

> 阶段：P5-4-R1（基于已推送的 P5-4 `35deb422`）
> 目标：让播放器 13 个常驻控件形成**一套**可辨认的 Expressive 造型家族；画面比例从「弹抽屉」改为**即点即切**。
> 本文记录每一项机制的**真实源码依据 → MAZHA 落点 → 最终取舍 → 对应测试**，不写「参考了 BunPod」这种空话。

---

## 0. 结论速览

| # | 机制 | 本轮结论 | MAZHA 落点 | 测试 |
|---|---|---|---|---|
| 1 | Clover / Cookie 形状 | **采用（设计机制）** | `ref_hud_shapes.dart` + `PlayerHudShapeFrame` | `p5_4_r1` A1–A3、B1–B3 |
| 2 | 2×2 控制簇 | **采用（间距与簇语义，不照搬布局）** | `PlayerHudTokens.clusterHeroGap / clusterInnerGap` | `p5_4_hud` B1–B4（尺寸/热区）+ 真机截图 |
| 3 | Wave Amplitude | **采用（仅拖动交互反馈）** | `ref_progress.dart` 的 `_wave` + `PlayerProgressPainter.wavePhase` | `p5_4_r1` D1–D4 |
| 4 | motor | **已在使用（无需新引入）** | `ExpressiveSpringProfile`（P3-2 起） | 现有弹簧测试 + 本文 §4 取证 |
| 5 | GoogleFonts | **不引入（有可比证据）** | 继续 `AppTextStyle` + `FontFeature.tabularFigures` | `p5_4_r1` C4 守卫 + 本文 §5 对比 |
| 6 | 画面比例即点即切 | **本轮新功能** | `aspect_cycle.dart` + `PlayerStage._cycleAspect` | `p5_4_r1` C1–C4 + 真机前后截图 |

---

## 1. Clover / Cookie：从「排除」改为「采用设计机制」

### 1.1 BunPod 真实依据

| 位置 | 事实 |
|---|---|
| `C:\pt\bunpod\repo\lib\common\values\shape_values.dart` | `ShapeValues.cover = MaterialShapes.clover4Leaf`；`coverFocused = MaterialShapes.cookie7Sided`；`coverBorder(t)` 用 `MaterialShapeBorder.lerpTo(coverFocused, t)` —— **静止是一枚曲边多边形，聚焦/激活换成另一枚**，不是改圆角。 |
| `lib/features/player/widgets/play_button.dart` | `roundRadius = shortestSide / 2`、`pausedRadius = roundRadius * 0.42`、`_pressedRadius = 16`，`SingleMotionBuilder(motion: MaterialSpringMotion.expressiveSpatialFast())` 驱动半径，外层 `ShapeBorderClipper(RoundedSuperellipseBorder)`。 |
| `lib/features/versionarte/widgets/morphing_shape_badge.dart` | `RoundedPolygon from → to`，`expressiveSpatialDefault`，`restBetween: 700ms`；`MediaQuery.disableAnimations` 时停在静息形状。 |

**机制提炼**（与具体形状解耦的部分）：

1. 一族控件共享**同一个静息形状**，尺寸靠缩放而不是靠半径；
2. 按压换一枚**更紧**的形状（视觉"压下去"），释放回静息；
3. **只有真有状态的控件**才换第三枚形状（播放↔暂停、锁定↔未锁）；
4. 形状之间用 `lerp` 插值，不用 `AnimatedContainer` 改圆角；
5. Reduced Motion 直接落终态。

### 1.2 MAZHA 落点

- 新文件 `lib/ui/player/stage_v2/ref_hud_shapes.dart`
  - `PlayerHudShapes.rest = ExpressiveShapes.cookie4Sided`（**家族根形状**，主/辅/工具共用）
  - `PlayerHudShapes.pressed = ExpressiveShapes.clover4Leaf`（按压）
  - `PlayerHudShapes.active = ExpressiveShapes.cookie7Sided`（唯一"有状态"的形状：暂停、锁定选中）
  - `PlayerHudShapes.pill = ExpressiveShapes.pill`（长条成员，比例胶囊专用）
  - `primaryRest(bool playing)` → `playing ? rest : active`
  - `pathOf(shape, size)` → `ExpressiveShapes.scaledPath`（进度条拇指也用同一枚形状）
- `PlayerHudShapeFrame`：`Listener`（只观察不抢手势）→ `ExpressiveSpringValue(tier: light)` 驱动
  `rest →(lerp stateTo, stateT)→(lerp pressed, p)` → `ClipPath(ExpressiveShapes.clipperOf(border))`。
- 形状资产来自 MAZHA 自带的 `lib/ui/expressive/expressive_shape.dart`（`ExpressiveShapes` 34 枚 + `morphOf/borderOf/lerp/clipperOf`），**没有复制 BunPod 代码**，也没有引入品牌资源；`cookie4Sided / cookie7Sided / clover4Leaf` 是 M3 形状目录里的公共图形。

**为什么不是「每个按钮一枚随机造型」**：所有常驻按钮都走 `rest`，只靠尺寸（52 / 44 / 40）与表面透明度（0.20 / 0.14 / 0.10）分层；第三枚形状只给两个真有二态的主键。这样中央三键放在一起是"同一家族的三个尺寸"，而不是三个软件拼在一起。

### 1.3 对应测试

- `test/p5_4_r1_shapes_aspect_test.dart` `A1`（四成员互不相同、主键按状态切换）、`A2`（同尺寸下周长确实不同 → 不是同一枚换名字）、`A3`（`pathOf` 落在方框内且中心可见）。
- `B1`（按下 → 按压形状，松手 → 根形状，用 `ClipPath.clipper.getClip()` 实测周长）、`B2`（选中态 = 激活形状且仍可点）、`B3`（减少动效直接终态）。

---

## 2. 2×2 控制簇：采用「簇语义」，不制造空按钮

### 2.1 BunPod 真实依据（`lib/features/player/widgets/player_controls.dart`）

```dart
static const double _heroGap = 8;
static const double _innerGap = 6;
final double heroSide = (maxWidth - _heroGap) / 2;   // 主键占半宽
```

主线（播放/暂停）占一格，右侧 2×2 放 ±10s 与下载/收藏 —— 主键与辅助键之间只有 **8dp**，辅助键之间 **6dp**。

### 2.2 MAZHA 决策

- 保留 MAZHA 现有布局（中央 `−10 / 播放 / +10`），**不新增按钮**。
- 但把三键间距从散开的 `34dp` 改成 `clusterHeroGap = 8`（主键与辅键）、并新增 `clusterInnerGap = 6` 供胶囊与簇之间的呼吸。
- 含义：主键 + 两个辅助键现在读起来是**一个簇**（同一家族、同一间距体系），而不是三个独立图标。
- 未采用：2×2 里那两个 BunPod 专属功能（下载/收藏）—— MAZHA 播放器没有这两个业务，强行凑满 4 格就是空按钮，任务书 §三 明确禁止。

### 2.3 证据

- `PlayerHudTokens.clusterHeroGap = 8` / `clusterInnerGap = 6`；`ref_player_stage.dart` 中央簇两处 `const SizedBox(width: PlayerHudTokens.clusterHeroGap)`。
- 真机：`docs/evidence/p5_4_r1/` 内屏 HUD 截图（三键成簇）。

---

## 3. Wave Amplitude：只做拖动反馈，不做假进度

### 3.1 BunPod 真实依据（`lib/features/player/widgets/player_progress.dart`）

```dart
WavyLinearProgressIndicator(
  value: value,
  strokeWidth: 4 + 2 * grab,
  stopIndicatorWidth: 4 + 2 * grab,
  amplitude: 3 * (1 - grab),      // 抓得越紧，波浪越平
  trackColor: scheme.onSurface.withValues(alpha: 0.14),
)
```

即：**波浪是拖动状态的函数**（`grab` 弹簧 0→1），静止时幅度归零、粗细回到 4dp。

### 3.2 MAZHA 落点（`lib/ui/player/stage_v2/ref_progress.dart`）

- `_RefProgressBarState` 持有 `AnimationController _wave`（`progressWavePeriod = 620ms`）。
- `onHorizontalDragStart` 且启用时：`_wave.repeat()`；`onHorizontalDragEnd`：`_wave.stop(); _wave.value = 0;`
- build：**只有拖动时才挂 `AnimatedBuilder`**，静止态直接 `_paint(wavePhase: 0)` —— 连订阅都不存在，不存在"空闲时波形空转"。
- `PlayerProgressPainter.amplitude = progressWaveAmplitude(3) * grab`，`amplitude > 0.02` 才画波形（`_waveRibbon`，按 `amp * sin(2π(x/λ − phase))` 采样上下边，步长 2dp，`clipRect` 到已播段）。
- 已播/缓冲/未播仍来自真实入参：`fraction = position / duration`、`bufferedFraction = buffered / duration`，绘制顺序不变（轨道 → 缓冲 → 已播）。
- 拇指改用家族形状（`PlayerHudShapes.pathOf(rest)`），与按钮同族。

**禁止项执行情况**：没有用波浪表示"加载中"；没有用波浪伪造缓冲；静止时无波形（D1 断言 `wavePhase == 0` 且 `transientCallbackCount == 0`）；没有新增高频重绘（波形只在拖动期间存在）。

### 3.3 对应测试

`D1`（静止无波形、无 ticker）、`D2`（拖动相位推进 → 松手归零并停表）、`D3`（禁用不响应）、`D4`（`fraction 0.25` / `bufferedFraction 0.75` 仍来自入参）。

---

## 4. motor：**已经在用**，本轮不新增依赖

### 4.1 取证

| 项 | 事实 | 出处 |
|---|---|---|
| 版本 | `motor: ^1.1.0`（当前解析 1.1.0） | `M3CatVod/pubspec.yaml` |
| 许可证 | MIT（Copyright 2024 Tim Lehmann） | `motor-1.1.0/LICENSE` |
| 环境 | `sdk >=3.5.0 <4.0.0`、`flutter >=3.32.0` | `motor-1.1.0/pubspec.yaml` |
| 已用位置 | `expressive_motion.dart` / `expressive_sheet.dart` / `expressive_spring.dart` / `expressive_spring_profile.dart` / `expressive_tokens.dart`（5 个文件 + 其依赖链） | `grep package:motor/` |
| 与 BunPod 的关系 | BunPod 的 `expressiveSpatialFast` 在 MAZHA 里就是 `ExpressiveSpringProfile.light`，同一条 `MaterialSpringMotion` 预设（0.6 / 800） | `expressive_spring_profile.dart` 档位表 |

### 4.2 结论

- **不新增依赖**：motor 自 P3-2 起就是 MAZHA 的弹簧实现，BunPod 用的同一套 M3 预设也已在 MAZHA 档位表里登记（light 0.6/800、standard 0.9/1400、emphasis 0.8/380、immersive 0.9/700 + effects 三档）。
- 本轮形状 morph 直接复用 `ExpressiveSpringValue(tier: light)`，没有引入 `SingleMotionBuilder`（MAZHA 自己的封装已经等价，还额外处理了 Reduce Motion）。
- 因此「BunPod 一致」不需要增加一个依赖，**已有实现更合适**（多一层 Reduce Motion/档位语义）。

---

## 5. GoogleFonts：不引入，但给出可比证据

### 5.1 BunPod 用法

`lib/features/player/widgets/player_progress.dart`：`GoogleFonts.unbounded(fontSize: 56, w700, letterSpacing: -2, tabularFigures)` —— 用于**逐集大号时间码**。

### 5.2 MAZHA 现状

- 依赖里**没有** `google_fonts`（`grep google_fonts lib/` = 0；`pubspec.yaml` 无该条）。
- 时间/数字等宽靠 `FontFeature.tabularFigures()`，全仓 30+ 处在用，播放器里就有 `ref_player_stage.dart:675`、`:691`（HUD 已播/剩余时间）与 `player_bottom_controls.dart:205/229`。
- 字体族可通过 `AppAppearance.fontFamily` 配置（`app.dart:73/78`、`theme/app_theme.dart:60`），默认走系统字体。

### 5.3 三条不采用的实测理由

1. **离线可用性**：`google_fonts` 默认运行时从 Google 拉字体文件，拉不到就静默回退 —— 播放器 HUD 时间文字会出现"首帧系统字体、随后跳变"，与任务书"不允许局部偷偷引入不同字体"冲突。
2. **中文覆盖**：Unbounded 无 CJK 字形，中文标题/时间混排必然回退到系统中文字体，等于没统一，还要额外配 fallback。
3. **体积与一致性**：把 Unbounded 打包进 assets 会给 APK 增加体积，且与 MAZHA 已有的 `AppTextStyle` 字阶体系并行，等于第二套字阶。

**因此**：时间码继续用 `PlayerHudTokens.timeFontSize(11) / timeFontSizeActive(12)` + `tabularFigures` + `hudForeground / hudForegroundMuted`，与按钮同族但更轻 —— 层级靠字号/色阶/等宽数字解决，而不是换字体。

---

## 6. 画面比例：即点即切（本轮 P0 功能改动）

### 6.1 真实业务链路

| 环节 | 事实 |
|---|---|
| 枚举 | `PlayerAspectMode { auto, ratio16x9, ratio4x3, fill }`（`controller/player_facade.dart`） |
| 生效 | `PlayerFacade.setAspectMode(mode)` → 内核真实改比例 |
| 回读 | `PlayerFacade.aspectMode`（`ValueListenable`） |
| 标签 | `PlayerStage._aspectLabels = ['自适应','16:9','4:3','充满']` |

### 6.2 实现

- 新文件 `lib/ui/player/stage_v2/aspect_cycle.dart`：
  - `kPlayerAspectCycle = [auto, ratio16x9, ratio4x3, fill]`（**顺序只定义一次**）
  - `nextAspectMode(current, {order})` → 末尾回到开头；`current` 不在表里时回到第一档（不抛异常、不吞点击）
- `PlayerStage._cycleAspect()`：
  1. `!mounted || _locked` → 直接返回（**锁定态不能用比例入口绕过 HUD 锁**）；
  2. `_aspectCycling` 置位 → 快速连点合并为一次（不会两次回读互相覆盖）；
  3. 读**当前真实值** `_facade.aspectMode.value` → `nextAspectMode` → `_applyAspectMode(target)`（内部 `setAspectMode` + 回读 `aspectMode.value == target` 确认）；
  4. 记 `SOURCE_03_B player.aspectCycle from=… to=… confirmed=…`。
- HUD：**胶囊本身可点**（`PlayerAspectPill(onTap: onAspect)`，语义标签「画面比例 {当前}，点按切换下一个」），比例键同样接 `onAspect`，标签「切换画面比例（当前 {当前}）」。
- 不再弹任何面板：`showPlayerAspectPanel(` 在舞台内出现 **0** 次（`player_view.dart` 也移除了该 import）。`player_aspect_panel.dart` 文件与 A1–A7 测试**保留**（组件仍在，未被 HUD 入口调用）。

### 6.3 为什么胶囊和按钮不再冲突

两者都调用**同一个** `onAspect` → 同一条 `_cycleAspect()`，不存在"一个开面板、一个切档"的两套行为；状态源只有 `_facade.aspectMode` 一个。

### 6.4 测试

`C1`（四档顺序与末尾回到开头）、`C2`（走满一圈回原点）、`C3`（未知/单档不越界）、`C4`（舞台用同一顺序表 + 不再出现面板调用 + 保留 `_aspectCycling` 与 `_locked`）。
真机：切换前后截图（`docs/evidence/p5_4_r1/`）证明**画面真实变化**，不只是文字变化。

---

## 7. 未采用项与原因（明确清单）

| 项 | 不采用原因 |
|---|---|
| BunPod 2×2 里的「下载 / 收藏」格 | MAZHA 播放器无此业务，凑格就是空按钮 |
| `RoundedSuperellipseBorder` 直接搬用 | MAZHA `material_ui` 未导出该类型；改用 `ExpressiveShapes` 的 M3 形状 + `clipperOf`，语义等价且可测 |
| 逐集大号 Unbounded 时间码 | 见 §5（离线/中文/体积/第二套字阶） |
| 波浪表示加载或缓冲 | 任务书禁止；加载仍由 `PlayerPlayButton` 的 `ExpressiveLoadingIndicator` 交叉淡入表达 |
| 新增 motor 依赖 | 已存在（§4） |
| 把形状做成"每键一个随机造型" | 破坏家族一致性（§1.2） |

---

## 8. 与既有决定的关系

- **不推翻** P5-4 的 Token 体系（`PlayerHudTokens`）与按钮层级（52 / 44 / 40，热区 48）。
- **替换** P5-4 的「圆角半径 morph」为「M3 形状 morph」：`PlayerPlayButton.cornerFor` 已删除，形状真值表移到 `PlayerHudShapes`。
- **保持** R1（锁定）的 `RefHudChrome` 真值表与顶栏 Insets 安全区：比例切换在锁定时被 `_locked` 短路。
- **保持** 设置面板与字幕面板内部不变（本轮未触碰）。
