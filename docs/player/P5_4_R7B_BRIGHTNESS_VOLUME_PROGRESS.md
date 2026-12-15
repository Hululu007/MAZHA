# P5-4-R7 第二阶段：亮度 / 音量系统集成与 M3 Ticked Progress Bar

> 日期：2026-12-15 ｜ 范围：播放器竖滑手势 HUD、系统亮度/音量 API、进度条生产形态
> 结论用语：PASS / PARTIAL / BLOCKED / NOT TESTED / UI_ONLY / CORE_ONLY

## 0. 改动文件

| 文件 | 类型 | 说明 |
|---|---|---|
| `pubspec.yaml` / `pubspec.lock` | 改 | 新增 `screen_brightness: ^2.1.12`、`flutter_volume_controller: ^2.0.2` |
| `lib/ui/player/controller/screen_brightness.dart` | 重写 | 由旧原生桥改为 `screen_brightness` 窗口级 application 亮度；`LatestValueWriter` 合并写入；`read/set/flush/restore` |
| `lib/ui/player/controller/latest_value_writer.dart` | 新增 | 单飞 + 最新值合并的异步写入器（最多 1 个在飞写入，期间只保留最新待写值） |
| `lib/ui/player/controller/system_volume.dart` | 新增 | `SystemVolumeController` 封装 `flutter_volume_controller`（系统媒体音量、外部监听、读回、释放） |
| `lib/ui/player/controller/player_level_gesture.dart` | 新增 | 纯状态机 `PlayerLevelGesture`：半屏归属、300dp 满量程、过冲 ±10、边界触觉只触发一次 |
| `lib/ui/player/player_view.dart` | 改（+2 行） | 新控制器 import（stage 为 part 文件，类型需在此可见） |
| `lib/ui/player/stage_v2/ref_hud_tokens.dart` | 重写 | R7 token：进度条 20dp 轨道 / 4→5 手柄 / 2.2 圆点 / 气泡；滑块 56×196 / 16 轨道 / 0.40→0.52 手柄 |
| `lib/ui/player/stage_v2/ref_level_slider.dart` | 重写 | 竖向分体滑块（gapped）+ 横向手柄 + 拖动百分比气泡 + 过冲 + inset 图标井 |
| `lib/ui/player/stage_v2/ref_progress.dart` | 重写 | M3 Ticked Progress：分段圆端轨道、竖柄、缓冲裁剪、Stops 圆点、拖拽时间气泡；tapUp 单次 seek；拖动只 preview |
| `lib/ui/player/widgets/player_stage.dart` | 改 | 接入 `SystemVolumeController` + `PlayerLevelGesture`；HUD 传 `dragging/overscroll`；dispose 清理；`onPositionChanged` 异常保护；亮度还原提前 |
| `test/p5_4_r1/r3/r4/r5/r6_*_test.dart` | 改 | 旧 token / wavePhase / thumbRadius 断言适配为新设计（语义不削弱） |
| `test/p5_4_r7_gesture_level_test.dart` | 新增 | 23 条：A 状态机、B 亮度通道、C 系统音量通道、D 进度条交互、E 滑块反馈 |
| `docs/design-system/MAZHA_M3_ADAPTATION.md` | 改 | §3 偏离登记新增 D-7（手势 HUD 滑块 / ticked progress） |
| `docs/evidence/p5_4_r7b/` | 新增 | Fold6 真机截图 ×7 + `device_acceptance.txt` 读数 |

---

## 1. A — 屏幕亮度：窗口级 application 亮度（PASS）

- `ScreenBrightness`（abstract final class）走插件 `screen_brightness` 的 **application 亮度**（Android：`WindowManager.LayoutParams.screenBrightness`，不影响系统设置）。
- 写入合并：`LatestValueWriter<double>` 把竖滑过程中的高频 set 压成「最多 1 个在飞 + 只保留最新待写值」，`writeCount/pending` 可观测。
- `read()`：读不到或平台异常（MissingPluginException / PlatformException）返回 `null`，不伪造；值域 clamp 0..1，NaN/Inf 视为无效。
- `set(v)`：clamp 0.01..1（下限保留 1% 避免全黑不可操作）。
- `restore()`：先 `flush()` 未完成写入，再 `resetApplicationScreenBrightness()` 清除窗口覆盖；全路径 catch 兜底。
- 真机读数（Fold6）：滑前 `mScreenBrightnessOverrideFromWindowManager=NaN`；左半屏上滑后 `=0.5414566`，窗口 `mAttrs sbrt=0.5414566`；退出播放器后 `=NaN` 且窗口无 `sbrt`。
- 需求对照：亮度改用真实系统 API 而非本地变量 ✓；退出还原 ✓（见 §10 的修复）。

## 2. B — 音量：系统媒体音量（PASS）

- `SystemVolumeController` 封装 `flutter_volume_controller`：默认 `AudioStream.music` 读/写（`getVolume` / `setVolume`），即 Android 媒体音量流（STREAM_MUSIC）。
- `attach()`：幂等；`updateShowSystemUI(false)`；读初值；读成功才挂 `addListener(... emitOnStart:false)`，外部变化（物理键/系统面板）经 `onExternalChange` 回传，去抖 `1e-4`。
- `set(v)`：本地先更新 `value`（HUD 即时响应），再经 `LatestValueWriter` 提交 `setVolume`。
- `refresh()`：回读平台真值（Android 端 `(max*volume).toInt()` floor 量化，滑完回读校正 HUD 百分比）。
- `dispose()`：`_disposed=true` → `flush()` → 取消监听 → `removeListener()` → `updateShowSystemUI(true)`。
- 平台缺失（`getVolume` 返回 null）：`available=false`，不挂监听，不伪造。
- 真机读数（Fold6）：滑前 `cmd media_session volume --stream 3 --get` = `volume is 0 in range [0..15]`；右半屏上滑后 = `volume is 3 in range [0..15]`；退出后保持 3。
- 播放器增益 `_facade.setVolume` 只保留给后台/前台静音（lifecycle），不再被手势调用；legacy `_openMore` 的音量面板也改走 `_systemVolume?.set(next)`。

## 3. C — 竖向手势仲裁（PASS）

- 归属在 **drag start** 决定：`details.localPosition.dx < width / 2` → 亮度；否则音量；整个手势期间不变（`PlayerLevelGesture.begin` 后只在 `update` 里消费 dy）。
- `deltaDp = -(details.primaryDelta ?? 0)`：上滑增大、下滑减小。
- 300dp 对应 0→1 满量程；亮度下限 0.01，音量下限 0.0。
- 过冲：超出 [min,1] 的部分换算回 dp 并 clamp ±10dp（`levelOverscrollMax`），回弹时手柄跟随过冲位移。
- 边界触觉：仅当边界档位（0 正常 / +1 顶 / −1 底）发生变化时返回 `boundaryHaptic=true`，由 stage 调 `ExpressiveHaptics.play(ExpressiveHapticLevel.snap)`；一次手势在同一端只触发一次，离开再回来可再次触发。
- 横向手势（进度条 / 旧横滑）不变；stage 处于 `_ready` 才响应竖滑。
- 源码守卫（测试 r4 G3）：`onVerticalDragStart` 片段必须含半屏判断、`ScreenBrightness.set(`、`_systemVolume?.set(`，且**不含** `_facade.setVolume(`。

## 4. D — 竖向分体滑块 HUD（PASS）

- `PlayerLevelSlider({kind, value, dragging, overscroll})`：`Semantics(label: '屏幕亮度 N%' / '音量 N%', excludeSemantics: true)` → `PlayerHudSurface(pill:false)` → 56×196。
- 画法（`PlayerLevelSliderPainter`）：轨道 16dp 宽，上下两段（上段未激活 / 下段已激活）在 6dp 缝隙处断开，上下端大圆角 8 / 靠缝小圆角 6；底部 40dp 圆形「井」+ 20dp inset 图标（`iconFor`：亮度 ≤5% / ≥95% / 中间三态，音量 0 / <50% / ≥50%）。
- 手柄：横向条，非拖动 0.40×宽、4dp 高；拖动 0.52×宽、5dp 高（`dragging` 直接传入，不引入动画 ticker）。
- 顶部百分比气泡：高 26、圆角 10、水平 padding 8，`AnimatedOpacity + AnimatedScale(0.9→1)`；**常驻树**（非拖动 `opacity: 0`），避免首帧闪入；reduce motion 下时长 `Duration.zero`。
- 位置：亮度靠左 24dp、音量靠右 24dp、距顶 120dp（stage build）；`IgnorePointer` 不吞手势。
- 真机证据：`r7b_05_brightness.png`、`r7b_06_volume.png`。

## 5. E — M3 Ticked Progress Bar 生产接入（PASS）

`RefProgressBar` 重写（无 Ticker / AnimationController / wavePhase），对外契约不变：

- 命中：外层 `SizedBox(height: 56)`（`progressHitHeight`，≥48dp）；`GestureDetector(behavior: opaque)`。
- 点击：`onTapUp` 计算目标时间并**立即单次** `onSeek`；不进入 dragging，不发 preview/dragging 回调；首尾 5% 内为 snap 触觉，否则 selection。
- 拖动：`onHorizontalDragStart` → `_start`（只 preview：`onPreviewChanged(target)` / `onDraggingChanged(true)`）；`onHorizontalDragUpdate` 更新 `_localPreview` 与 preview 回调（带 20 刻度 selection/snap 触觉）；`onHorizontalDragEnd` → `_end(commit:true)`：清状态、`onDraggingChanged(false)`、`onPreviewChanged(null)`、**一次** `onSeek(target)`；`onHorizontalDragCancel` → `_end(commit:false)` 不 seek。
- `didUpdateWidget`：拖动中 `enabled=false` 或 `duration<=0` → `_end(commit:false)`（不提交）。
- 视觉（`PlayerProgressPainter`，画布高 56）：
  - 轨道高 20dp，两端半圆 10dp；靠手柄一侧为小圆角 6dp（已播段左大右小 / 未播段左小右大）。
  - 手柄：竖向条（宽 4dp→5dp 随 grab 插值，高 = 轨道高 + 上下各 3dp→5dp overhang，圆角半宽）。
  - 手柄与轨道之间留 gap（6dp→2dp 随 grab 收缩），played 段与 unplayed 段分别避让。
  - 缓冲：在未播段 RRect 内裁剪绘制（`clipRRect`）。
  - Stops 圆点：`stops` 过滤 `(0, duration)` 排序后绘制；已播/未播两种颜色；距端部 `h*0.45 + stopInset(6)` 内不画；过密（间距 < 2r+2）跳过。
  - 气泡：`bubbleVisible = _dragging`，高 30、圆角 12、水平 padding 8、12sp w600 tabular 数字，内容 `formatPlayerDuration(_shown)`（mm:ss / h:mm:ss），贴住手柄上方 6dp 并夹在可用宽度内。
  - 颜色全部来自 `ColorScheme` / `PlayerHudTokens`（测试 r6 B1 守卫：不得出现 LinearGradient / SweepGradient / RadialGradient / accentEnd）。
  - 抓取态：`ExpressiveSpringValue(value: _dragging ? 1 : 0)` 驱动 `grab`（0..1），静止为 0；无持续动画。
- 时间标签：`formatPlayerDuration` 与 HUD 左右时间一致。

## 6. F — Stops（章节刻度）真实数据现状（PARTIAL）

- 现状：`RefPlayerStage` / `RefProgressBar` 已支持 `stops: List<Duration>`，stage 传入的仍是空列表（没有真实章节/时间轴数据源）。
- 本轮**未编造**任何章节数据；接口、圆点绘制、过滤/排序/密度去重逻辑已由单测覆盖（r6 B2–B5、B6 等）。
- 复核条件：接入真实章节/片头片尾/关键点数据源后，在 stage 组装 `stops` 并补真机截图。

## 7. G — 触觉与 Reduce Motion（PASS）

- 进度拖动刻度触觉：`_ticks = 20`；刻度变化时首尾（≤1/20 或 ≥19/20）`snap`，其余 `selection`；点击同样有 snap/selection。
- 亮度/音量边界：进入 100% / 0% 时 `ExpressiveHaptics.play(ExpressiveHapticLevel.snap)` 一次。
- Reduce Motion：`ExpressiveSpringValue` 读 `ExpressiveSpringProfile.reduceMotionOf(context)`，走临界阻尼短时长路径（不是跳变）；滑块气泡 `AnimatedOpacity/AnimatedScale` 时长取 `ExpressiveSpringProfile.durationFor(context)`（reduce 时 `Duration.zero`）。测试 E3 断言 reduce 下 `AnimatedOpacity.duration == Duration.zero`。

## 8. H — 无障碍（PASS / PARTIAL）

- 进度条：`Semantics(label: '播放进度', value: formatPlayerDuration(_shown))`；命中 56dp ≥ 48dp。
- 滑块：`Semantics(label: '屏幕亮度 N%' / '音量 N%', excludeSemantics: true)`。
- 图标井 40dp、HUD 整块 56×196 固定尺寸，不随文字缩放撑破（百分比 12sp w600 tabular）。
- TalkBack 文字交互与焦点顺序真机未测（PARTIAL / NOT TESTED，见遗留）。

## 9. I — 退出清理与「幽灵播放」修复（PASS）

发现于 build 2477 的 Fold6 真机验收：**BACK 退出播放器后窗口亮度覆盖未还原**（sbrt 残留 0.651 / 0.656 / 0.946 / 1.0；force-stop 才清）。

- 定位过程（build 2478 诊断版，临时打印 `R7DBG`）：
  - 把 `ScreenBrightness.restore()` 提到 `dispose()` 开头并加打印后，`restore enter → restore flushed → restore reset ok` 全部出现，退出后 override 变为 NaN → 还原链路本身可用。
  - 但随后日志出现 `Bad state: No ProviderScope found`（`ProviderScope.containerOf` ← `ConsumerStatefulElement.read`），且 BACK 后 `PLAYER state` 仍在输出 → **幽灵播放**。
  - 根因：`PlayerStageState.dispose()` 中调用 `widget.onPositionChanged(...)`，该回调在 `player_view.dart` 里调用 `ref.read(...)`（savePosition / watchHistory.upsert）；路由销毁时 ProviderScope 已不可用而抛错，其后的 `_facade.dispose()`、`_systemVolume?.dispose()` 等清理被跳过；旧版 `restore()` 位于 dispose 末尾，同样被跳过。
- 最终修复（build 2479）：
  1. `dispose()` 最开头（`_watchToken++` 之后）先 `unawaited(ScreenBrightness.restore());`。
  2. `widget.onPositionChanged(...)` 包 try/catch：`catch (e) { debugPrint('PLAYER dispose onPositionChanged skipped: $e'); }`，确保后续清理不被跳过（进度已由周期保存覆盖）。
  3. `ScreenBrightness.restore()` 增加 `catch (_)` 兜底。
- 验证（Fold6，build 2479）：退出后 override=NaN、窗口无 `sbrt`、无 com.m3catvod 活跃 media_session、系统音量保持 3；无 ProviderScope 异常日志。

## 10. J — 自动化测试（PASS，本机既有失败单列）

| 套件 | 结果 |
|---|---|
| `flutter test --no-pub test/p5_4_r7_gesture_level_test.dart`（新，23 条） | **23 passed** |
| 适配后的相关 10 个测试文件（r1/r3/r4/r5/r6/r7_gesture_level/r7_stops/p5_2_motion/p8_5_player_rules/p5_3_4_alpha_ui） | **175 passed** |
| `flutter test --no-pub`（全仓） | **+2620 ~9 −29**；29 条 [E] 全部为 `Failed to load dynamic library 'quickjs_c_bridge.dll'`（flutter_js QuickJS FFI，Windows 测试宿主机缺 DLL，涉及 p4_host_dsl_test / p4_js_* 既有用例，与本阶段改动无关），日志 `C:\pt\p5_4_r7\full_test_final.log` |

适配要点（语义保留，设计变更导致的断言更新）：

- `p5_4_r6_hud_test.dart`：B6 → `progressTrackHeight==20`、`progressStopRadius==2.2`、`progressStopInset==6`、命中高度 `56≥48`、`painter.trackHeight==progressTrackHeight`；C1 → `levelHandleWidthFactor 0.40→0.52`、`levelHandleHeight 4`；C4 → 断言 `dragging==false`、`overscroll==0`（移除已删除的 `thumbRadius`）；H3 源码守卫改为 `levelHandleWidthFactor/levelHandleHeight`。
- `p5_4_r4_hud_test.dart` G3：改为断言竖滑块含半屏判断、`ScreenBrightness.set(`、`_systemVolume?.set(`，且**不含** `_facade.setVolume(`；并断言 `player_level_gesture.dart` 含 `dx < width / 2`。
- `p5_4_r3_hud_test.dart`：A4 改为 M3 Tick 进度条 token 断言；G1 `trackHeight==progressTrackHeight`；G3 改写为「抓取态只在拖动时存在（静止 grab=0，气泡随之出现）」。
- `p5_4_r1_shapes_aspect_test.dart` / `p5_4_r5_motion_test.dart`：去掉 wavePhase，改读 painter 的 `grab/bubbleVisible` + 弹簧收敛断言 + 静止时 `transientCallbackCount==0`。

新测试覆盖（`test/p5_4_r7_gesture_level_test.dart`，用 MethodChannel/EventChannel mock 测插件通道）：

- A1–A5：半屏归属一次定死、300dp 满量程与下限、过冲 clamp ±10、边界触觉只一次、未 begin 不变、end 清理、begin 越界钳制。
- B1–B3：application 亮度读取与平台失败返回 null；高频写入合并（最多 1 在飞 + 最新值）；restore 先 flush 再 reset 的顺序。
- C1–C5：attach 读音量 + 挂监听；写入合并与刷新；外部事件回调与重复值去重；dispose 取消监听且后续 set 不写；平台缺失不伪造。
- D1–D6：tapUp 单次 seek；拖动只 preview 松手一次 seek；cancel 不提交；拖动中 disabled 不提交且气泡消失；气泡常驻但仅拖动可见 + 颜色角色；禁用/零时长不 seek。
- E1–E3：拖动气泡可见 + 过冲位移钳制；非拖动 opacity 0；负向过冲；reduce motion 时长归零。

已知限制：

- 真机 `input motionevent CANCEL` 在已接受的拖动中，Flutter `DragGestureRecognizer` 走的是 `onEnd`（提交 seek）而非 `onCancel`（commit=false）——这是框架行为；widget 层 cancel 语义由 D3 直接调用 `onHorizontalDragCancel` 验证。真机「拖动系统取消不提交 seek」不成立（记录为 NOT TESTED / 框架限制，不影响正常拖动主路径）。

## 11. K — 静态分析（PASS）

- `flutter analyze --no-pub lib` → **417 issues，0 error**（106 warning / 311 info，均为既有问题；日志 `C:\pt\p5_4_r7\analyze_lib_final.log`）。exit 1 源于既有 warning/info 非零退出，验收口径为「无 error」。
- 本阶段涉及文件无 error；唯一由本轮引入的测试冗余 import 已删。

## 12. L — 真机验收（Galaxy Z Fold6 / SM-W9025 / RFCX61NMQQM）— PASS（除标注项）

设备：SM-W9025，内屏 1856×2160 px @420dpi（2.625x，707×822.9dp），竖屏，全长屏沉浸。APK：build 2479（40,610,536 B，versionCode 2479，minSdk 24 / targetSdk 37）。

| 项 | 操作 | 实测结果 | 证据 |
|---|---|---|---|
| 进入播放器 | 首页→记录→「新闻女王2国语」标题 | HUD 显示，新 M3 Ticked 进度条；override=NaN | `r7b_01_history.png`、`r7b_02_player_hud.png` |
| 进度拖动预览 | HUD→DOWN(700,1945)→MOVE→900 | 气泡 `21:27`，左 21:27 / 右 −22:31，手柄落点 21:27 | `r7b_03_progress_drag.png` |
| 松手提交 | UP(900,1945) | `缓冲中...`，时间 `21:27 / −22:31`；退出后记录页 `50% / 22:05 / 43:58` | `r7b_04_seek_committed.png`、`r7b_07_after_back.png` |
| 亮度竖滑（左） | `input swipe 350 1350 350 1100 400` | 左上滑块 HUD（~54%）；`mScreenBrightnessOverrideFromWindowManager=0.5414566`、window `sbrt=0.5414566`；系统设置未由应用写入 | `r7b_05_brightness.png`、`device_acceptance.txt` |
| 音量竖滑（右） | `input swipe 1500 1350 1500 1150 400` | 右上滑块 HUD（~20%）；`media_session volume --stream 3 --get`：0 → **3**（[0..15]） | `r7b_06_volume.png` |
| 退出与还原 | `KEYCODE_BACK` → 等 4.5s | override=`NaN`、窗口无 `sbrt`；系统音量保持 3；无活跃 media_session；无 ProviderScope 异常日志 | `r7b_07_after_back.png`、`device_acceptance.txt` |

未测 / 限制：TalkBack 真机交互、物理按键/系统音量面板触发的外部监听返回值（仅单测覆盖）、Stops 真实章节数据（无数据源，PARTIAL）、Reduce Motion 真机逐帧（单测覆盖，UI 侧 NOT TESTED）。

## 13. M — 交付、偏离与保护

- 偏离登记：`MAZHA_M3_ADAPTATION.md` §3 新增 **D-7**（竖向分体滑块 + M3TickedProgressBar 变体及理由/复核条件）。
- 提交规则：两次显式提交（代码 / 文档与证据），不包含任何 P9 工作区改动；`lib/ui/player/widgets/player_stage.dart` 的 3 个 P9 hunk（`ScrubPreviewController.chained`、`onScrubPreview` setState、`onHorizontalDragStart` 设 `_seekPreview`）通过 hunk 隔离排除，工作树保留 P9 WIP 原样。
- 代码提交：`dca45ebbc388f35448280e7e3e62683f2caf5727` — `feat(player): wire system brightness/volume gestures and M3 ticked progress bar`（17 files，+1906 / −403；player_stage 以过滤掉 P9 三个 hunk 的干净 blob 暂存）。文档与证据：本文件所在提交（`docs(player): record p5-4-r7-b brightness/volume/progress acceptance`）。
- 推送与三方核对：见 push 后的最终报告（本地 HEAD = origin/main = `git ls-remote origin refs/heads/main`），并在推送前后复核 P9 清单 27 条 SHA。
- 遗留（未进入本轮）：P5-3-4 遗留；P5-3-4-β/γ/δ；P5-6 锁定态真机；P5-3-2 TalkBack；真机切集失败路径；长集数截断；字体放大；P5-2 动画逐帧与触觉矩阵；P8.1 资源释放；R1 遗留。
