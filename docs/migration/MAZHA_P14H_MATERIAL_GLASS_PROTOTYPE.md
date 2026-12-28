# MAZHA-P14-H MaterialGlass 播放器原型与采用边界报告

- 日期：2026-12-29
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 阶段基线：P14-G 最终同步提交 `79d488263f7953c75ba2aa8e6c8e34317b9df929`
- 源码提交：`bd7aa266cc71c0ea62c0a50f8bba21b22d7cd75d` — `feat(p14-h): add opt-in MaterialGlass player prototype`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 原型验收构建：`versionCode 4575`（`--build-number 2575`，独立入口 `lib/dev/material_glass/material_glass_main.dart`，arm64-v8a release，16,234,819 bytes）
- 证据目录：`docs/evidence/p14/`（索引见 `docs/evidence/p14/README.md`）

## 1. 结论

**P14-H：PASS（限定在独立、opt-in 的 MaterialGlass 原型与采用边界；原型通过自动化、Fold6 内/外屏与横竖屏、200% 字号组件测试、亮/暗/高饱和场景、顶 / 底两块玻璃与实色回退验证。未接入生产播放器，真实视频解码、长时热稳定、低端机、真机 TalkBack 与系统大字号未测，见第 8 节）。**

| 验收项 | 结论 | 依据摘要 |
|---|---|---|
| 独立、可回退原型 | PASS | 新增 `lib/dev/material_glass/` 三个文件与独立 `main` 入口；不接 `lib/main.dart`，不改 `lib/ui/player/**`；组件开关关闭或 `forceFallback` 时回退不透明 `SurfaceLevel.block` |
| 单一材质来源 | PASS | `MaterialGlass` 复用既有 `LiquidGlassStyle.tinted(scheme, scheme.surfaceContainerHigh)`（82% 深色表面、既有模糊与描边）；不在按钮/列表项上重复叠玻璃 |
| 两块玻璃面板边界 | PASS | 原型仅顶栏与底栏两块 `MaterialGlass`（默认与列表模式均为 2 个 `LiquidGlass`）；中央合成画面与列表项不叠玻璃；评审面板用不透明 `SurfaceLevel.block` |
| 亮底可读性 | PASS | 由 `menu` 原生发灰改型为 `tinted`；自动对比度断言：玻璃主文字 8.66:1、次文字 6.62:1，实色回退 11.31:1 / 8.64:1；顶部/底部遮罩使用 `scheme.scrim` 42% 渐隐并随安全区与 `textScale` 加高 |
| 窗格与控件可达 | PASS | Fold6 内屏 `707.0×822.9dp` 竖屏 / `822.9×707.0dp` 横屏、外屏 `368.8×905.1dp` 竖屏 / `905.1×368.8dp` 横屏；上一段/播放暂停/下一段/倍速/评审同一行，主要操作 48–56dp 并具语义标签 |
| 交互状态 | PASS | 播放/暂停、进度、倍速循环、上一段/下一段、暗场/亮场/高饱和、播放/列表、标准/高质量/实色回退、系统与面板减少动效；切换即时反映在语义与副标题 |
| 减少动效 | PASS | `MediaQuery.disableAnimations` 与面板 `减少动效` 开关均停掉 16s 常驻合成动画；系统减少动效时面板 Switch 禁用并说明原因；相关 widget 测试 `pumpAndSettle` 通过、无常驻调度帧 |
| 滚动与列表叠加 | PASS | 列表模式 24 条可滚动内容，顶/底栏保持 2 块玻璃，列表滚到栏下仍可读；无额外玻璃卡片 |
| 性能（原型场景） | PASS（限定） | Fold6 内屏 120Hz（refresh 8.333ms）实测 standard/ultra/solid 均约 120.02fps，5.9s 采样窗内无 >16.7ms 或 >33.4ms 间隔；仅合成场景+两块玻璃，不等于真实视频解码性能 |
| 自动化与静态分析 | PASS | P14-H 测试 10/10；相关回归 61/61；定向 analyze 4 文件 No issues；全量 367 条既有 info/warning、0 error |
| P9 保护 | PASS | 提交前与源码推送后 P9 27 文件均 `27 MATCH / 0 DIFF`；未暂存/提交任何 P9/P10 WIP |

## 2. 阶段目标与实现边界

依据 `M3CatVod/docs/migration/MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md:177-190,219` 与 `M3CatVod/docs/design-system/` 规范：

1. 上游不存在 MaterialGlass 公开 API，本阶段仅验证 MAZHA 自有命名的播放器玻璃层实验，必须先做独立、可回退原型；
2. 以 MAZHA token、既有玻璃表面与可读性对比度为基准，不复制上游颜色、drawable、圆角或截图；
3. 验证减少动效、文字/图标对比度、滚动与高斯模糊性能成本，不可读或掉帧时保底不透明/低透明表面；
4. 原型可放 `lib/dev/`，使用 opt-in 入口；**不修改 P9 保护的 `lib/ui/player/**`**，不把原型组件接入生产页面或修改生产设置；
5. 把生产采用边界写入报告，必要时留后续阶段；不升级依赖、不引入设备机型/固定 dp 分支、不写无关页面。

实现边界：新增 `lib/dev/material_glass/material_glass.dart`、`material_glass_page.dart`、`material_glass_main.dart`、`test/p14_h_material_glass_test.dart`；同时仅修正 `test/p5_vod_explore_r4_3_test.dart` 两条已漂移的来源角标断言（生产 `SearchView` 源码未改）。设计规范仅在 `MAZHA_DESIGN_TOKENS.md` §10 与 `MAZHA_M3_ADAPTATION.md` D-17 登记原型与偏离。未触碰 `lib/ui/player/**`、`lib/main.dart` 或任何 P9/P10 工作区文件。

## 3. 实现

### 3.1 MaterialGlass 组件

`M3CatVod/lib/dev/material_glass/material_glass.dart`：

- `enum MaterialGlassTier { standard('标准'), ultra('高质量'), solid('实色回退') }`：仅原型评审档位，映射到已有 `LiquidGlassScope`，不写入生产设置。
- `MaterialGlass({super.key, required Widget child, EdgeInsetsGeometry padding = EdgeInsets.zero, double radius = AppCorner.xl, bool forceFallback = false})`。
- 玻璃路径：`LiquidGlass(style: LiquidGlassStyle.tinted(scheme, scheme.surfaceContainerHigh), borderRadius: AppRadius.all(radius), child: ...)`；继续复用 `LiquidGlass` 的模糊、描边与按压逻辑。
- 回退路径：`!LiquidGlassScope.of(context) || forceFallback` 时返回 `Material(color: SurfaceLevel.block.colorOf(scheme), borderRadius: AppRadius.all(radius), clipBehavior: Clip.antiAlias)`，不保留半透明。
- 单一材质来源：一个面板只调用一次 `MaterialGlass`，按钮与列表项不各自叠玻璃。
- 可读性：tinted 的 82% 深色表面色替代原先 `menu` 风格的 63% 深色+1.8× 提亮；后者在亮场合成视频上发灰、白色文字对比不足（见第 6 节改型记录）。

### 3.2 原型页面

`M3CatVod/lib/dev/material_glass/material_glass_page.dart`：

- 枚举：`MaterialGlassScene { night('暗场'), bright('亮场'), vivid('高饱和') }`、`MaterialGlassContentMode { player('播放'), list('列表') }`。
- `MaterialGlassPrototypePage({required ValueNotifier<MaterialGlassTier> tier})`：State 混入 `SingleTickerProviderStateMixin`；`_ambient` 为 16s 循环 `AnimationController`；初始 `scene=vivid`、`mode=player`、`playing=true`、`progress=0.28`、倍速循环 `1.0×/1.25×/1.5×/2.0×/0.75×`。
- 布局三层：底层为 `CustomPaint(key: 'material-glass-synthetic-video')` 合成场景或 24 条 `_EpisodeList(key: 'material-glass-episode-list')`；中层 `IgnorePointer(_EdgeScrim)`；上层 `SafeArea > Padding(12,8,12,12) > Column[TopBar, Spacer, BottomDeck]`。
- 顶栏 `key: 'material-glass-top-bar'`：图标、标题「MaterialGlass 播放器原型」、副标题「合成样片 · 场景 · 档位[ · 减少动效]」，文字使用 `scheme.onSurface`。
- 底栏 `key: 'material-glass-bottom-deck'`：进度语义「播放进度」/百分比，时间 `capture × 1440` 换算，填充 `scheme.primary`；5 个同排控件：上一段 `key: 'material-glass-previous'`（48dp）、播放/暂停 `key: 'material-glass-play-pause'`（56dp、`scheme.primary` 背景）、下一段 `key: 'material-glass-next'`（48dp）、倍速 `key: 'material-glass-rate'`（48dp 最小，语义「倍速 X」）、评审 `key: 'material-glass-review-button'`（语义「打开评审面板」）。
- 控件语义：`_RoundControl` / `_TextControl` / `_OptionButton` 使用 `Semantics(button: true, label: ..., onTap: ..., excludeSemantics: true)` 并保持 ≥48dp 命中区；文本控件用 `Center(widthFactor: 1)` 让宽度贴合内容，避免 Wrap 中撑满整行。
- 评审面板：统一入口 `showExpressiveSheet`（P14-I 起；此前为直接 `showModalBottomSheet`，`isScrollControlled: true`）、`SurfaceLevel.block` 不透明底，最大高度 82% 屏高；`_ReviewSheet` 提供玻璃档位 `material-glass-tier-<name>`、场景 `material-glass-scene-<name>`、形态 `material-glass-mode-<name>`、减少动效 Switch `material-glass-reduce-motion`（系统减少动效时禁用并显示「系统已开启减少动效」）与关闭 `material-glass-review-close`。sheet 内用 `Flexible(ListView(shrinkWrap: true))` 防小高度溢出。
- 减少动效：`didChangeDependencies` 通过统一入口 `ExpressiveSpringProfile.reduceMotionOf(context)` 读取（P14-I 起；此前为直接 `MediaQuery.maybeDisableAnimationsOf(context)`）；`_motionAllowed => _playing && _mode == player && !_systemReduceMotion && !_reducedMotion`；本地 `MediaQuery.disableAnimations` + `MazhaSystemOverlayRegion(forceDark: true)` 同步给系统 overlay 区域。
- 边缘遮罩：顶/底高度 `safe + 110/210 × clamp(textScale, 1, 2)`，`scheme.scrim` 42% 渐隐；底/顶栏与亮场视频叠加时提供可读性底座。
- 列表模式：24 条示例项，顶部留白 `safe + 112 × clamp(textScale,1,2)`、底部 `safe + 224 × clamp`，避免被固定栏遮挡；无列表项玻璃。
- 合成场景：`_ScenePainter` 只用 `ColorScheme` 派生色与白色分层，不复制上游源码/截图/资源；高饱和场景用于暴露玻璃可读性风险。
- 列表/播放的页面内按钮不承载真实播放器解码或网络请求，仅原型状态机。

### 3.3 独立入口

`M3CatVod/lib/dev/material_glass/material_glass_main.dart`：

- `void main() { WidgetsFlutterBinding.ensureInitialized(); SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge); runApp(const MaterialGlassPrototypeApp()); }`。
- 主题：`resolveColorScheme(brightness: Brightness.dark, seed: Color(kDefaultPrimaryColor), style: ColorStyle.vivid, pureBlack: true)` + `buildAppTheme`；不新增主题令牌。
- `MaterialApp.builder` 内用 `ValueListenableBuilder<MaterialGlassTier>` 将档位映射为 `LiquidGlassScope(enabled: tier != solid, quality: tier == ultra ? ultra : standard)`，并包 `LiquidGlassHost(enabled: enabled)`；`home` 为 `MaterialGlassPrototypePage(tier: _tier)`。
- 不在 `lib/main.dart` 注册，不作为普通发布入口；验收构建使用 `--target=lib/dev/material_glass/material_glass_main.dart`。

### 3.4 测试

`M3CatVod/test/p14_h_material_glass_test.dart`（10 条）：

1. `MaterialGlass` 仅在 scope 开启且未回退时是 `LiquidGlass`；scope 关闭或 `forceFallback` 为不透明 `SurfaceLevel.block`；
2. 默认播放器只有顶栏/底栏两块玻璃、操作 ≥48dp、精确语义标签（暂停/播放、打开评审面板）、播放切换与倍速循环；
3. 宽矮窗口（905.1×368.8dp）顶/底栏不重叠，5 个操作同排可达，底栏高度 <140dp；
4. 评审面板标准/高质量/实色回退同步全局 scope，回退后无 `LiquidGlass`；
5. 场景/内容形态切换、列表可滚动且仍仅两块玻璃；
6. 系统减少动效下动画静止、`pumpAndSettle` 成功、无常驻调度帧；
7. 面板减少动效开关停止动画并反映到顶栏；
8. 200% 字号 × 5 个视口（320×640、368.8×905.1、707×822.9、822.9×707、905.1×368.8）页面与评审面板均无溢出；
9. 对比度：实色回退主/次文字 ≥7:1 / ≥4.5:1，玻璃主文字 ≥4.5:1（测试实际输出 11.306656 / 8.641603 / 8.664895，玻璃次文字 6.622522 仅信息输出，已改为 onSurface 后同时满足 ≥4.5:1）；
10. 源码隔离：原型不导入生产播放器目录，`lib/main.dart` 不含 `material_glass`，组件使用既有 `LiquidGlassScope.of` / `LiquidGlassStyle.tinted` / `SurfaceLevel.block`。

## 4. 交互与状态

| 状态 | 行为 | 验证 |
|---|---|---|
| 播放/暂停 | 主按钮切 `pause/play` 图标与语义「暂停/播放」；暂停停止合成动画 | widget 第 2 条；真机语义与按钮操作 |
| 上一段/下一段 | 进度 ±8%（28%→20% 已实测），时间 label 与语义值更新 | 真机；widget 默认状态 |
| 倍速 | 1.0×→1.25×→1.5×→2.0×→0.75× 循环，语义「倍速 X」 | widget 第 2 条；真机 |
| 玻璃档位 | 标准 / 高质量 / 实色回退；映射 `LiquidGlassScope.enabled/quality`；回退回不透明 block | widget 第 4 条；真机三档截图 |
| 场景/内容形态 | 暗场/亮场/高饱和；播放/列表；列表保持两块玻璃并可滚动 | widget 第 5 条；真机亮场列表截图 |
| 减少动效 | 系统 `disableAnimations` 或面板开关停掉 16s 动画；开关禁用时有原因 | widget 第 6、7 条；候选构建真机切换 |
| 窗格变化 | 内屏竖/横、外屏竖/横顶/底栏不重叠、控件不换行溢出；`Center(widthFactor:1)` 避免单行占满 | widget 第 3、8 条；真机四窗口截图 |
| 实色回退 | scope 关闭或 `forceFallback` 时 `Material` block 背景，无 `LiquidGlass` | widget 第 1、4 条；真机实色回退截图 |

## 5. 自动化与静态分析

- 新增 P14-H 测试：`flutter test test\p14_h_material_glass_test.dart --no-pub` → `+10: All tests passed!`（`..\_p13\p14h_test6.log`，`TEST_EXIT=0`）。
- 最终相关回归（6 文件：P14-H、P14-G、p5_4_r7_glass_capture、p5_vod_explore_r4_3、p14_discover、p14_search）→ `+61: All tests passed!`（`..\_p13\p14h_regression_final2.log`，`REGRESSION_EXIT=0`）；证据副本 `docs/evidence/p14/p14h_regression_final.log`。
- 定向 analyze（3 个原型源文件 + 新测试）→ `No issues found!`（`..\_p13\p14h_analyze3.log`）。
- 全量 `flutter analyze lib test\p14_h_material_glass_test.dart --no-pub` → `367 issues found`（80 warning、287 info、0 error，均为存量；exit 1 由 warning/info 导致；`..\_p13\p14h_analyze_full_final.log`）。
- 格式：对新增 4 个文件执行 `dart format`；`p5_vod_explore_r4_3_test.dart` 保持基线格式最小改动，避免无关格式化噪声。
- P9 保护：提交前 `27 MATCH / 0 DIFF`（`docs/evidence/p14/p9_protected_sha256_check_p14h_precommit.txt`）；源码推送后 `27 MATCH / 0 DIFF`（`docs/evidence/p14/p9_protected_sha256_check_p14h_after_source_push.txt`）。
- 旧测试说明：`p5_vod_explore_r4_3_test.dart` 旧断言期望来源角标 12/0，但 HEAD 的 `SearchView` 已按当前筛选范围内实际命中数计算角标（该用例命中 1）；只改测试期望与注解，未改生产 SearchView。此变化在 P14-H 修改前已存在于 HEAD；P14-G 回归清单未包含该测试，故 P14-H 首次回归时暴露。

## 6. 构建与真机验收

### 6.1 原型构建

- 命令：`flutter build apk --release --target=lib\dev\material_glass\material_glass_main.dart --split-per-abi --target-platform android-arm64 --build-number 2575 --no-pub`
- 最终 final2：`BUILD_EXIT=0`；Gradle `assembleRelease` 81.5s；APK 16,234,819 bytes，`LastWriteTime=2026-12-29 00:58:24`；`versionCode=4575`、`versionName=0.1.0`、`minSdk=24`、`targetSdk=37`。
- 证据：`docs/evidence/p14/p14h_build_proto_final2.log`、`p14h_build_proto_final2.status.txt`、`p14h_proto_apk_sha256.txt`（APK SHA-256 `000acb73825e188575e1e313b3582f16ce70a518e44be7191f6bf7119d78db3f`）；APK 留在本地 `_p13`，不入库。
- 改型前构建 2575（menu 风格）与改型后（tinted 风格，16,234,859 bytes）仅作为发现亮场低对比与修复记录，最终验收以 final2（单行控件修复后，16,234,819 bytes）为准；旧截图不纳入验收。

### 6.2 设备窗口矩阵、折叠状态与 insets

真机 Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，`RFCX61NMQQM`），采样 2026-12-29（设备本地，Asia/Shanghai），`wm density=420`（2.625 px/dp）。折叠用 `cmd device_state state 0`（CLOSED，外屏）与 `state 3`（OPENED，内屏），外屏为系统折叠态面板而非物理合盖；横屏用 `settings put system accelerometer_rotation 0; user_rotation 1` 强制，验收后恢复 `accelerometer_rotation=1; user_rotation=0`。

| 窗口状态 | 物理尺寸 / dp | 方向 | 折叠状态 | insets | 验证摘要 |
|---|---|---|---|---|---|
| 内屏展开 | 1856×2160px / 707.0×822.9dp | 竖屏 | OPENED（state 3） | statusBars 85px≈32.4dp；navigationBars 39px≈14.9dp；ime hidden；systemGestures 左 78px / 底 84px（`dumpsys window displays`） | 默认高饱和/标准/播放（`p14h_final2_inner_vivid_standard.png`）；亮场标准/高质量/实色/列表（`p14h_final2_bright_*.png`）；评审面板（`p14h_final2_review_sheet.png`） |
| 内屏展开 | 2160×1856px / 822.9×707.0dp | 横屏 | OPENED（state 3） | insets 由 `MediaQuery` 读取；本次未单独记录像素值 | 横屏播放器截图 `p14h_final2_inner_landscape.png` |
| 外屏折叠态 | 968×2376px / 368.8×905.1dp | 竖屏 | CLOSED（state 0） | 本次未单独采样 | 竖屏播放器截图 `p14h_final2_outer_portrait.png/.xml` |
| 外屏折叠态 | 2376×968px / 905.1×368.8dp | 横屏 | CLOSED（state 0） | 本次未单独采样；高度 368.8dp | 横屏 5 控件同排、顶/底栏不重叠，截图 `p14h_final2_outer_landscape.png/.xml`；按钮语义 bounds 上一段[861,730][987,856]、暂停[998,719][1145,866]、下一段[1155,730][1281,856]、倍速[1292,730][1443,856]、评审[1454,730][1603,856] |

说明：未将任何设备尺寸/dp 写入生产分支；原型只读取窗口约束与 `MediaQuery`。内屏 insets 为单次采样，外屏未单独采样故不声称具体数值。

刷新率采样：`dumpsys display` 内屏采样时 `mActiveModeId=1`、`mActiveRenderFrameRate=120.00001`，支持 120/96/60/48/30/24/10Hz；`SurfaceFlinger --latency` 首行 refresh period `8333333 ns`（8.333ms）。采样时间约 2026-12-29 01:02–01:04。P14-G 静态画面时曾采到 modeId=6/24Hz；本阶段为动画运行态，以本阶段采样为准。

### 6.3 final2 截图与布局结果

- `p14h_final2_inner_vivid_standard.png`：内屏竖屏，高饱和/标准/播放，5 个操作同排，底栏高度显著缩短（修复前倍速与评审各占一行，底栏约 210dp）；截图内按钮 bounds 见 §4 的 XML 记录。
- `p14h_final2_bright_standard_player.png` / `p14h_final2_bright_ultra_player.png` / `p14h_final2_bright_solid_player.png`：亮场播放；tinted 顶/底栏为深色玻璃，主/次文字与时间可读；实色回退为 `SurfaceLevel.block` 黑底，无半透明。
- `p14h_final2_bright_standard_list.png`：亮场列表，24 条列表可滚动，仅顶/底两块玻璃，列表项不叠玻璃。
- `p14h_final2_review_sheet.png`：评审面板，档位/场景/形态按钮、减少动效 Switch 与关闭；sheet 最大 82% 屏高并可滚动。
- `p14h_final2_outer_landscape.png`：外屏 905.1×368.8dp，顶栏与单行底栏之间留出明显视频区，5 个控件语义完整；`p14h_final2_outer_portrait.png` 与 `p14h_final2_inner_landscape.png` 完成其余方向。
- 改型前证据（不计入 final2 验收）：`p14h_final_bright_standard_player.png` 等曾显示 menu 玻璃亮场发灰；`p14h_final_bright_reduced_motion_player.png` 与 `p14h_final_reduced_motion.xml` 记录候选构建（单行控件修复前）的减少动效真机验证，副标题出现「· 减少动效」；final2 的减少动效由第 5 节 widget 测试覆盖（代码逻辑未变）。

### 6.4 真机交互核对

1. 打开评审面板，切「高质量」「实色回退」「标准」，关闭后副标题相应显示「高质量」「实色回退」「标准」；实色回退截图确认顶/底栏为不透明黑底。
2. 切亮场、列表、播放与高饱和；列表可滚动；亮场文字/时间/图标清晰；高饱和下 tinted 顶/底栏仍可读。
3. 上一段使进度语义由 28%→20%；倍速由 1.0×→1.25×；暂停后按钮语义由「暂停」变「播放」，再次点击恢复。
4. 候选 tinted 构建上验证面板「减少动效」开关：打开后顶栏副标题出现「· 减少动效」，关闭后恢复；系统减少动效由 widget 测试覆盖。
5. 内/外屏横竖切换后控件保持单行、无布局溢出；手势条区域与底栏之间无重叠；返回后主应用恢复（见 6.6）。

### 6.5 性能采样（原型合成场景）

- 方法：`_p13\p14h_measure.ps1` 监控 Flutter 的 `SurfaceView[com.m3catvod/com.m3catvod.MainActivity]@0(BLAST)#30769`，每 160ms 取 `dumpsys SurfaceFlinger --latency`，对 `actualPresentTime` 去重、过滤 `Int64.MaxValue` 待呈现哨兵，统计相邻呈现间隔；每个档位 5s 采样、dumpsys 17–18 次，帧窗口约 5.87–5.94s。原始输出见 `docs/evidence/p14/p14h_frames_{standard,ultra,solid}.{txt,csv}` 与 `p14h_measure.ps1`。
- 结果（内屏 120Hz，竖屏，vivid/player/playing，系统动画与原型合成动画开启）：

| 档位 | 帧/间隔 | 平均 FPS | avg/p50 | p95/p99 | max | >16.7ms | >33.4ms |
|---|---|---|---|---|---|---|---|
| standard 玻璃 | 707 / 706 | 120.02 | 8.332 / 8.332ms | 8.333 / 8.333ms | 8.582ms | 0 | 0 |
| high-quality（ultra）玻璃 | 714 / 713 | 120.02 | 8.332 / 8.332ms | 8.332 / 8.333ms | 8.333ms | 0 | 0 |
| 实色回退 | 705 / 704 | 120.02 | 8.332 / 8.332ms | 8.333 / 8.333ms | 8.333ms | 0 | 0 |

边界：这是合成绘制场景与两块玻璃面板在本台 Fold6 内屏 120Hz 模式下的呈现间隔，不含真实视频解码、网络缓冲、多窗口、低端 GPU、长时间发热降频或系统后台负载；不能外推到生产播放器性能。三档在该窗口内均无超过 16.7ms 的呈现间隔，但不足以作为生产采用门槛的唯一依据。

### 6.6 日志、设备恢复与清理

- 原型最终运行日志 `_p13\p14h_logcat.txt`（本次启动至收尾，未入库）43,625 行：`E/flutter=0`、`FATAL=0`、`RenderFlex/RenderBox overflow/build error` 匹配 0、`EXCEPTION=0`；摘要见 `docs/evidence/p14/p14h_logcat_summary.txt`。
- 原型运行后恢复主应用：先以 `--build-number 2574` 重建普通主入口（`versionCode 4574`，`p14h_prod_restore_build_2574.log`）安装时，被已装原型 `4575` 以 `INSTALL_FAILED_VERSION_DOWNGRADE` 拒绝；随后以 `--build-number 2575`（`versionCode 4575`）重建普通主入口并安装成功（`p14h_prod_restore_build_2575.log/.status.txt`，19,784,079 bytes，Gradle 94.5s，BUILD_EXIT=0）。启动截图 `p14h_restored_main_home.png` 确认回到主应用首页。此恢复构建仅用于设备清理与后续阶段；不改变 P14-G 验收构建 2574 的结论。
- 最终设备状态（`p14h_device_state.txt`、`p14h_device_state_final.txt`）：OPENED(state 3)、1856×2160/420dpi、`accelerometer_rotation=1`、`user_rotation=0`、`mInputShown=false`；已安装普通主应用 `versionCode=4575`。原型 APK 与生产恢复包均为 4575，但入口不同，截图/启动命令可区分。

## 7. UI 评审（八维，满分 16）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 原型目标明确：在合成画面上验证顶/底两块玻璃、档位/回退与评审控制；评审面板集中暴露实验变量 |
| 信息层次 | 2/2 | 中央视频/列表保持主内容，顶栏标识、底栏操作分层清晰；亮/暗/高饱和下边缘遮罩与 tinted 表面保证阅读层级 |
| 组件语义 | 2/2 | 玻璃组件与 `Material` 回退存在明确语义分支；操作均为可点按钮并带精确 `Semantics` 标签；评审面板为模态 sheet |
| Token 纪律 | 2/2 | 全部颜色/字阶/圆角/间距/时长来自 MAZHA token 与既有 `ColorScheme`、`SurfaceLevel`、`ExpressiveTokens`；新增原型参数登记在 `MAZHA_DESIGN_TOKENS.md` §10 与 `MAZHA_M3_ADAPTATION.md` D-17 |
| 自适应 | 1/2 | Fold6 内/外屏与横竖、宽矮窗口、单行控件与 200% 字号组件测试通过；分屏/自由窗口、半折叠、平板大宽度与真机系统字号缩放未测 |
| 状态与反馈 | 2/2 | 播放/暂停、进度、倍速、场景、形态、档位、回退与减少动效均有即时视觉/语义反馈；系统减少动效时禁用本地开关并给出原因 |
| 无障碍 | 1/2 | 48–56dp 命中区、语义标签、WCAG 对比度与 200% 字号组件测试通过；真机 TalkBack 全流程与真实系统大字号未测 |
| Expressive 克制 | 2/2 | 只有顶/底两块玻璃与必要遮罩，中央内容不叠玻璃；实色回退明确；合成场景用于压力测试而非装饰堆叠 |
| **合计** | **14/16** | 无 0 分项；本阶段定位为 opt-in 原型而非可直接发布的生产播放器 |

## 8. 已知限制与未测项

1. **未接入真实播放**：原型是独立 `lib/dev` 入口，使用合成画面/列表与页面状态机，未接 ExoPlayer、真实片源、字幕、缓冲、投屏或画中画；不修改生产播放器 `lib/ui/player/**`。
2. **性能范围有限**：仅在本台 Fold6 内屏 120Hz 测试 3 个约 5.9s 窗口的合成场景；无长时发热/降频、低端机、120Hz 外屏、真实视频解码、录屏/多窗口或后台负载测试；不能据此保证生产帧率。
3. **可读性**：对比度按主题色计算并在亮/暗/高饱和合成截图人工核对；未系统采集真实视频所有亮度/色彩分布，也未覆盖极端 HDR/高亮纯白画面；如调整 tinted 透明度需重新验证对比度。
4. **真机无障碍**：未在真机启用 TalkBack 全流程朗读；未在真机设置 130%/200% 系统字号（仅 `TextScaler.linear(2.0)` widget 测试与 5 个视口）；原型文案固定中文，未做多语言，仅作为开发用原型。
5. **窗口与形态**：只验证 Fold6 展开/折叠面板（`cmd device_state`，非物理合盖）的竖/横与宽矮视口；未验证分屏/自由窗口、半折叠姿态、平板/桌面大宽度、外接显示器；未单独采样外屏 insets。
6. **控制栏策略**：原型为评审需要始终显示顶/底栏，未实现生产播放器的自动隐藏/手势唤出；外屏横屏已从约 210dp 双行底栏收紧为单行约 <140dp（测试断言），但采用前仍应评估自动隐藏与更紧凑控制。
7. **减少动效真机证据**：final2 只改了文本控件宽度约束；真实设备的面板「减少动效」切换在候选 tinted 构建上验证（截图为修复前布局），最终代码由 widget 测试覆盖。未验证系统级「移除动画」在原型运行中的整链路（仅有 `MediaQuery.disableAnimations` 测试）。
8. **未测项**：真实视频拖动/缓冲中切换玻璃档位、内存占用峰值、GPU/功耗、颜色准确度、动态模糊残影、列表大数量滚动性能、Bidi/RTL 等。
9. **分析存量**：全量 analyze 367 条既有 info/warning；新增原型文件定向 analyze 无问题、无新增 error，不清理存量。
10. **未推送的 P9/P10 WIP**：工作区既有 25 项 P9/P10 WIP 原样保留、未暂存/提交；本阶段不改动它们。

## 9. 证据与提交

- 源码提交：`bd7aa266cc71c0ea62c0a50f8bba21b22d7cd75d` — `feat(p14-h): add opt-in MaterialGlass player prototype`，显式暂存 5 个文件：新增 `lib/dev/material_glass/material_glass.dart`、`material_glass_page.dart`、`material_glass_main.dart`、`test/p14_h_material_glass_test.dart`，以及 `test/p5_vod_explore_r4_3_test.dart`（7 insertions/6 deletions 的断言漂移修正）。未包含任何 P9/P10 文件、未包含 `lib/main.dart` 或 `lib/ui/player/**`。
- P9 保护：提交前 27 MATCH / 0 DIFF（`docs/evidence/p14/p9_protected_sha256_check_p14h_precommit.txt`）；源码推送后 27 MATCH / 0 DIFF（`docs/evidence/p14/p9_protected_sha256_check_p14h_after_source_push.txt`）。
- 证据索引：`docs/evidence/p14/README.md`；`docs/evidence/p14/p14h_*` 共 38 个文件（png/xml/csv/txt/ps1/log/status/manifest，共 6,875,042 bytes）；P9 校验文件 `p9_protected_sha256_check_p14h_*.txt` 共 3 个（precommit / after_source_push / after_push）；完整 logcat/APK 仅保留本地 `_p13`，不入库。证据清单 `p14h_evidence_manifest.txt`。
- 关键证据：`p14h_test6.log`（10/10）、`p14h_regression_final.log`（61/61）、`p14h_analyze3.log`（定向 No issues）、`p14h_analyze_full_final.log`（367 条/0 error）、`p14h_build_proto_final2.log`、`p14h_frames_{standard,ultra,solid}.txt`、`p14h_logcat_summary.txt`、`p14h_device_state.txt`、`p14h_prod_restore_build_2575.log`、`p14h_restored_main_home.png`。
- 文档与证据提交：`940fd01b6b280f65278d16036cb92b71b52c88fd` — `docs(p14-h): add MaterialGlass prototype report and evidence`，显式暂存 45 个文件（5 个文档 + 40 个证据；日志用 `git add -f`），推送 `origin/main`（`bd7aa26..940fd01`）；推送后三方核对 `HEAD = origin/main = git ls-remote = 940fd01b6b280f65278d16036cb92b71b52c88fd`，P9 27 文件 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14h_after_push.txt`）；记录见 `docs/evidence/p14/p14h_sync.txt`（其同步提交随后推送，最终 HEAD 以交付记录为准）。
- 采用边界：本次验收仅支持“独立 opt-in 原型已验证”；生产采用需另行满足第 8 节的真实播放性能、长时热稳定、低端机、TalkBack/系统字号、分屏/半折叠与自动隐藏控制栏等条件，并在修改生产播放器前按 P9 保护流程逐 hunk 处理。
