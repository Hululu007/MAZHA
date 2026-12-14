# P5-4-B/C MAZHA 播放器 HUD 设计规范

> 依据：`docs/player/P5_4_BUNPOD_SOURCE_RESEARCH.md`（机制）＋ `docs/design-system/MAZHA_DESIGN_TOKENS.md`（唯一 Token 权威）。
> 本规范只覆盖**播放器 HUD 常驻可见控件**；设置面板内部、字幕面板内部、播放业务与手势行为一律不动。

## 1. 布局契约（不可变更）

```
┌───────────────────────────────────────────────────────────┐
│ [关闭]                               [自适应▾] [比例] [齿轮] │  ← 顶栏
│                                                            │
│                       −10s   ▶/⏸   +10s                    │  ← 中央 transport
│                                                            │
│  [Logo]                                                    │  ← 视频左上角（有 logo 时）
│  [时间] ━━━━━━━●━━━━━━━━━━━━━━━━━━━━━━ [剩余]              │  ← 进度行
│  [锁定]                        [字幕]        [音轨]         │  ← 底部动作
└───────────────────────────────────────────────────────────┘
```

- 位置、行列关系、控件数量、半折叠/展开横屏分支**不变**。
- 不新增 NavigationRail、不恢复音量键、不把功能塞回 HUD、不恢复更多面板已删重复项。
- 锁定时按 `RefHudChrome` 真值表：只留解锁键 + 「已锁定 · 点按左下角解锁」提示。
- 顶栏继续 `MediaQuery.paddingOf(context).top`，不写死设备高度。

## 2. Token（`lib/ui/player/stage_v2/ref_hud_tokens.dart`）

所有值来自 `ExpressiveTokens` / `ExpressivePressGeometry`，HUD 只做**具名别名**，不产生新裸值。
命名以 `PlayerHudTokens.` 引用，测试对「HUD 内不得出现裸魔法数」做源码守卫。

### 2.1 形状

| Token | 值 | 来源 / 语义 |
|---|---|---|
| `primaryRestCorner` | `cornerFull`（1000） | 播放态：圆 |
| `primaryPausedCorner` | `cornerMd`（16） | 暂停态：收窄超椭圆 |
| `primaryPressedCorner` | `ExpressivePressGeometry.pressedFrom(cornerFull, level: light)` | 按下 |
| `assistRestCorner` | `cornerFull` | ±10 静止：圆 |
| `assistPressedCorner` | `pressedFrom(cornerFull, level: light)` | ±10 按下 |
| `toolRestCorner` | `cornerFull` | 顶栏/底部工具键 |
| `toolPressedCorner` | `pressedFrom(cornerFull, level: light)` | |
| `pillCorner` | `cornerSm`（8） | 画面比例胶囊（保持既有形状） |

### 2.2 尺寸（视觉 ≠ 热区）

| Token | 值 | 说明 |
|---|---|---|
| `primaryVisualSize` | 52 | 播放键视觉直径（不变） |
| `primaryIconSize` | 36 | 播放/暂停图标 |
| `primaryHitSize` | `minTapTarget`（48） | 最小热区 |
| `assistVisualSize` | 44 | ±10 表面直径（原裸图标 22 → 有表面后 44） |
| `assistIconSize` | 24 | ±10 图标 |
| `toolVisualSize` | 40 | 顶栏/底部（compact） |
| `toolVisualSizeRegular` | 48 | 顶栏（非 compact） |
| `toolIconSize` | 22 | |
| `aspectPillHeight` | 28 | 比例胶囊高度（不变） |
| `progressHitHeight` | `minTapTarget`（48） | **本次由 28 提升** |
| `progressTrackHeight` | 3 | 未抓取轨道 |
| `progressGrabTrackHeight` | 6 | 抓取态轨道 |
| `progressThumbRadius` | 6 | 抓取态拇指 |
| `timeFontSize` | 11 | 时间文字（不变） |
| `timeFontSizeActive` | 12 | 拖动中的当前时间（升一级） |

### 2.3 材质与颜色

| Token | 值 | 说明 |
|---|---|---|
| `primarySurface` | `0x33FFFFFF` | 播放键底（现状保留） |
| `assistSurface` | `0x24FFFFFF` | ±10 表面（新增，弱于主键） |
| `toolSurface` | `0x1AFFFFFF` | 顶栏/底部工具键（更弱） |
| `pillSurface` | `0x33FFFFFF` | 比例胶囊（现状保留） |
| `hudForeground` | `0xF2FFFFFF` | 常驻图标/文字 |
| `hudForegroundMuted` | `0xB3FFFFFF` | 次要文字（剩余时间、提示） |
| `progressTrack` | `0x38FFFFFF` | 未播放 |
| `progressBuffered` | `0x5CFFFFFF` | 缓冲 |
| `progressActiveFrom/To` | `colorScheme.primary → tertiary` | 已播放（M3 动态色，产品既定） |
| `hudShadow` | 无 | 不引入投影，避免视频上出现灰雾 |

**颜色来源规则**（不得违反）：
1. 已播放段 = `colorScheme.primary → tertiary`（动态色），随 `RefPalette` 主题变化；
2. 有 Logo 时 `RefPalette` 用 Logo 取色，无 Logo 时回退海报色相，**不得随机生成**；
3. 无 Logo **不得**显示假 Logo；Logo 与进度条 **1/3 比例**关系不变；
4. 控制层保持深色策略（`0x000000` 之上叠加半透明白），不做浅色玻璃。

## 3. 按钮系统

| 控件 | 层级 | 形状 | 底 | 图标 | 状态 |
|---|---|---|---|---|---|
| 播放/暂停 | 主 | 圆 ↔ 收窄超椭圆（弹簧） | `primarySurface` | 36 | 播放 / 暂停 / 缓冲（loading 交叉淡入） / 禁用 |
| −10 / +10 | 辅 | 圆 ↔ 压缩（弹簧） | `assistSurface` | 22 | 可用 / 按下 / 禁用（命中边界） |
| 关闭 | 工具 | 圆 | `toolSurface` | 22 | 可用 / 按下 |
| 画面比例胶囊 | 工具（带文字） | `cornerSm` 胶囊 | `pillSurface` | — | 文本随比例更新 |
| 画面比例键 / 设置 | 工具 | 圆 | `toolSurface` | 22 | 可用 / 按下 |
| 锁定 / 解锁 | 工具 | 圆 | `toolSurface` | 22 | 未锁 / 已锁（图标 + 语义切换） |
| 字幕 / 音轨 | 工具 | 圆 | `toolSurface` | 22 | 可用 / 按下 |

统一规则：
- 形状变化**必须有状态依据**：按下（压缩）、播放/暂停（圆 vs 收窄）、锁定（图标语义）；不得只换图标颜色冒充 Expressive。
- 视觉尺寸与热区分离：所有控件热区 ≥ `minTapTarget`（48dp），用 `SizedBox` 包住视觉。
- 图标统一 22（工具/辅）/36（主），线宽一致（`RefGlyph` 既有实现），对齐到像素中心。
- 层级顺序固定：主 > 辅 > 工具；不得出现「部分胶囊部分圆」的无依据混用（比例胶囊因承载文字而保留胶囊，属唯一例外并在此登记）。

## 4. 进度条系统

三段必须**同时可见且可区分**：

| 段 | 画法 | Token | 语义 |
|---|---|---|---|
| 未播放 | 3dp（抓取 6dp）半透明条 | `progressTrack` | 片长剩余 |
| 缓冲 | 叠加在未播放之上，4dp 起 | `progressBuffered` | 内核 `buffered`，**只有 `bw > fw + 0.5` 才画**（不伪造） |
| 已播放 | primary→tertiary 渐变 | `progressActiveFrom/To` | 当前播放位置 |

交互：
- 热区 48dp（上下各扩，视觉仍居中对齐），点按 seek、水平拖动 scrub、松手 spring 回归；
- 抓取态：轨道 3→6dp、拇指出现（半径 6 + 内点）、时间文字「当前位置」升字重/字号；
- 触觉：抓取起点 `press`，跨 10% 刻度 `selection`，两端 `snap`，松手 `press`；
- 拖动预览：保留现有 `ScrubPreviewController` 能力；**HLS 取不到帧时不显示预览**（不画假缩略图）；
- 不得把常规进度变成循环动画；缓冲值来自 `PlayerSnapshot.buffered`，无数据时不画缓冲段。

时间文字：
- 左侧已播放、右侧剩余（`-` 前缀），`tabular` 数字，11sp / w500；拖动中左侧 12sp / w600；
- 字体来自主题，不引入 GoogleFonts。

## 5. 动画

| 场景 | 弹簧 | 备注 |
|---|---|---|
| 播放/暂停形状 | `spatialDefault`（emphasis） | 现状保留 |
| 按压缩角 | `spatialFast`（light） | 与 `MotionPressable` 一致 |
| 进度抓取 | `spatialFast` | 高度/拇指同步 |
| 图标切换（字形） | `durationFast` 淡入淡出 | 现状保留 |
| 缓冲交叉淡入 | 200ms `AnimatedOpacity` | 新增，与 BunPod 一致 |
| 控制层显隐 | `durationMedium` 淡入 + 位移 | 现状保留 |

- Reduced Motion：所有弹簧退化为 `durationInstant`/无位移，形状保持静息态（不做呼吸动画）；
- 每帧不重建整棵树：HUD 用 `AnimatedBuilder` 只包受影响的子树，进度用 `CustomPaint` + `shouldRepaint` 字段比较；
- 播放中不得因 HUD 动画触发视频纹理重建（视频层与 HUD 层分离，HUD `RepaintBoundary`）。

## 6. 无障碍

- 每个可点控件有 `Semantics` 标签（含状态：播放/暂停、已锁定、当前比例）；
- 热区 ≥48dp；焦点顺序：顶栏 → 中央 → 进度 → 底部；
- 对比度：图标/文字在深色蒙层上 ≥ 4.5:1（`0xF2FFFFFF` on 黑）；
- 字体放大：HUD 使用固定像素尺寸（视频场景），但比例胶囊与提示文本允许 `textScaler` 上限 1.3，超出时截断而非溢出；
- TalkBack：读「播放/暂停」按钮时附带当前状态与缓冲提示。

## 7. 测试矩阵（实现前先写）

| 组 | 用例 |
|---|---|
| 形状 | 播放=圆、暂停=收窄、按下=压缩且松手回弹；Reduced Motion 直接落位 |
| 层级 | 主键尺寸 > 辅 > 工具；辅助按钮有表面（`assistSurface`） |
| 加载 | `buffering=true` 时播放键内出现 loading，且不改变形状 |
| 进度三段 | 未播/缓冲/已播同时存在；`buffered=0` 时不画缓冲；已播不越界 |
| 抓取 | 拖动时轨道变高、拇指出现、时间升重；松手回归 |
| 热区 | 进度热区 48dp；按钮热区 ≥48dp |
| 颜色 | 已播放用 primary→tertiary；无 Logo 用海报色；不随机 |
| 触觉 | 抓取/刻度/两端/松手四类分级 |
| 锁定 | 锁定后仅解锁键与提示；其他区域不可点 |
| Insets | 顶栏 `padding.top` 生效；非沉浸时可见 |
| 守卫 | 设置面板/字幕面板内部未被改动；更多面板无重复入口 |
| 性能 | HUD 不被整屏重建（`RepaintBoundary` + `shouldRepaint`） |

## 8. 明确不做

- 不重排布局、不加控制簇、不恢复音量键；
- 不改设置面板与字幕面板内部；
- 不引入 motor / GoogleFonts / 波浪进度；
- 不伪造缓冲、进度、预览帧、Logo；
- 不升级 Flutter SDK 或既有依赖；
- 不把 HUD 改成浅色玻璃（控制层保持深色）。

---

## 11. R1 修订（P5-4-R1）

### 11.1 形状家族（取代「半径 morph」）

| 成员 | 图形 | 用在哪 | 说明 |
|---|---|---|---|
| `PlayerHudShapes.rest` | `cookie4Sided` | 全部常驻按钮的静息态 | **家族根形状**，主/辅/工具只差尺寸与表面透明度 |
| `PlayerHudShapes.pressed` | `clover4Leaf` | 任意按钮按下 | 比静息更紧，表达"压下去" |
| `PlayerHudShapes.active` | `cookie7Sided` | 播放键暂停态、锁定键选中 | 只有**真有二态**的控件才用第三枚 |
| `PlayerHudShapes.pill` | `pill` | 画面比例胶囊 | 唯一长条成员，圆角取半高 |

层级（尺寸 | 表面透明度 | 图标）：

| 层级 | 视觉尺寸 | 图标 | 表面 | 触觉 |
|---|---|---|---|---|
| `primary`（播放/暂停） | 52 | 36 | `primarySurface 0x33FFFFFF` | `press` |
| `assist`（±10s） | 44 | 24 | `assistSurface 0x24FFFFFF` | `selection` |
| `tool`（关闭/比例/设置/锁定/字幕/音轨） | 40（常规 48） | 22 | `toolSurface 0x1AFFFFFF` | `selection`（选中 `toggle`） |

热区恒 `minTapTarget = 48`；形状变化必须由**真实状态**驱动（暂停/选中/按下），不做装饰性 morph。

### 11.2 簇间距

- 中央簇：主键与辅助键 `clusterHeroGap = 8`，辅助键之间 `clusterInnerGap = 6`（BunPod `_heroGap/_innerGap`）。
- 比例胶囊右边距 `clusterInnerGap`，与工具键同簇。

### 11.3 进度条三段 + 拖动波形

- 绘制顺序：轨道（`progressTrack`）→ 缓冲（`progressBuffered`）→ 已播（`palette.primary → tertiary` 渐变）→ 拇指（家族形状）。
- 波形：**只在拖动时存在**。`amplitude = progressWaveAmplitude(3) × grab`，`wavelength 18`，`period 620ms`，`amplitude ≤ 0.02` 不画；松手 `stop + value = 0`。
- 静止态不挂 `AnimatedBuilder`（零订阅、零 ticker）。
- 拇指：`PlayerHudShapes.pathOf(rest, Size(progressThumbSize))` + 内圈小圆，与按钮同族。

### 11.4 画面比例 = 即点即切（取代面板）

- 交互：点胶囊或点比例键 → 立刻切到**下一个**模式；顺序 `自适应 → 16:9 → 4:3 → 充满 → 自适应`（`aspect_cycle.dart`）。
- 禁止：弹抽屉/菜单/底部面板；只改标签不改画面；锁定态放行。
- 反馈：胶囊标签实时跟随 `facade.aspectMode`；失败时保持原状态并如实记录（`player.p52/p129` 口径仍适用于其它面板）。
- 语义：胶囊 `Semantics(button: true)`，标签「画面比例 {当前}，点按切换下一个」；比例键「切换画面比例（当前 {当前}）」。

### 11.5 时间文字

- 已播：`timeFontSize 11`，拖动时 `timeFontSizeActive 12 / w600`；剩余：`hudForegroundMuted`；两者均 `tabularFigures`。
- 不引入第三方字体（离线/中文/体积原因，见 mapping 文档 §5）。
