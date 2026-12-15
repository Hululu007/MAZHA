# P5-4-R7 视频感知液态玻璃与真实进度 Stops

> 基线：P5-4-R6 提交 `c5f91258e6d99bf9ea3226758a9039f3102d2fa9`。
> 范围：`lib/ui/liquid_glass_capture.dart`、`lib/ui/player/player_timeline_stops.dart`（新增）、配套测试与真机证据；不触碰 P9 WIP、不重设计 R6 已验收控件。
> 结论口径：`PASS / PARTIAL / NOT TESTED / NOT AVAILABLE`。

## 0. 改动文件

| 文件 | 内容 |
|---|---|
| `lib/ui/liquid_glass_capture.dart` | `_Replay._walk` 新增 `TextureLayer` 分支；`_drawTexture()` 用 `SceneBuilder.addTexture` + `Scene.toImageSync` 把外部纹理（视频）栅格化后画进捕获画布；每 pass 共享的 `_textureImages` 在 `_capture()` 收尾 dispose/clear；视频层出现时强制 band 失效（`drawn.add(Object())`）避免沿用旧 atlas；`MAZHA_GLASS_TRACE` 编译期探针（默认关） |
| `lib/ui/player/player_timeline_stops.dart` | 新增 Stops 统一数据结构（`PlayerTimelineStop` / `PlayerStopSource` / `PlayerStopValidity`）与规范化/投影（`normalizePlayerStops` / `resolvePlayerStopPositions` / `playerStopFractions`） |
| `test/p5_4_r7_stops_test.dart` | 新增 9 条（S1–S9）：过滤/去重/排序/越界/未知时长/比例投影/与 `RefProgressBar` 对接 |
| `test/p5_4_r7_glass_capture_test.dart` | 新增 6 条（G1–G6）：TextureLayer 分支、SceneBuilder+toImageSync、缓存清理顺序、`drawn.add(Object())`、探针默认关、异常尺寸安全跳过 |
| `docs/evidence/p5_4_r7/` | 真机截图/录屏/日志摘录/SF 采样与解析脚本（见 §3、§6） |

> 说明：`lib/ui/liquid_glass_capture.dart` 在 `git status` 中与 P9 WIP 无重叠；本轮未改动 `ref_player_stage.dart` / `player_stage.dart` / `MainActivity.kt` 等 P9 载体文件。

## 1. A — 渲染链路审计（含运行时证据）

### 1.1 真实链路

```
Flutter 层
  PlayerView / PlayerStage
    └─ RefPlayerStage                         （lib/ui/player/stage_v2/ref_player_stage.dart）
         ├─ PlayerHudSurface → LiquidGlass    （lib/ui/player/stage_v2/ref_hud_surface.dart）
         │     └─ _LiquidGlassLayer (Layer)   （lib/ui/liquid_glass.dart）
         └─ PlayerVideoSurface                （lib/ui/player/widgets/player_video_surface.dart）
               └─ VideoPlayer(controller)     （package:video_player 2.14.1）
                     └─ VideoPlayerTextureViewState.buildView
                           → Texture(textureId)   （video_player_android 2.12.2，android_video_player.dart:204）
                                 └─ TextureBox → TextureLayer
                                       └─ SceneBuilder.addTexture(textureId, …)
引擎层
  AppFrame（lib/ui/app_frame.dart:66）
    └─ LiquidGlassHost → _LiquidGlassHostLayer.addToScene
          └─ _capture(): _gather → _place → _snapshot(level, members) → _publish
                _snapshot: PictureRecorder + Canvas + _Replay(canvas, drawn, entry).run()
                            → picture.toImageSync(w, h) = atlas
                _publish: pane._captureFrom(pass, atlas, mapping…, style)
                            → FragmentShader.setImageSampler(0, atlas)
```

关键事实：

1. **视频是外部纹理**：`video_player_android` 默认 `viewType = textureView`（`android_video_player.dart:70`、`:112-115`），`buildViewWithOptions` 返回 `Texture(textureId: textureId)`（`:204`）；Flutter 侧对应 `TextureLayer`，不是 `PictureLayer`。
2. **玻璃的"背景"来自自绘 atlas**：`_LiquidGlassHostLayer._capture()` 在 `addToScene` 时遍历 layer 树抓取玻璃背后的内容，经 `_Replay` 重放后 `toImageSync` 成图，再由 `_captureFrom` 的 `FragmentShader`（`shaders/liquid_glass.frag`）以 `uTexture = atlas` 做折射/色散/模糊。
3. **根因（运行时 + 源码双证）**：`_Replay._walk`（`lib/ui/liquid_glass_capture.dart:953-989`，R6 基线）的 `switch` 只处理 `_LiquidGlassLayer` / `PictureLayer` / `_LiquidGlassVeilLayer` / `ContainerLayer`，**没有 `TextureLayer` 分支**；`_gather` 也只递归 `ContainerLayer`。`toImageSync` 只能栅格化记录到 Canvas 的 Picture，无法把 GPU 外部纹理编进图集 → atlas 不含视频，玻璃着色器采到的是空/静态内容。
4. **修复后的运行时证据**（Release 2476，`--dart-define=MAZHA_GLASS_TRACE=true`）：
   - 拖动保持 HUD 期间 `adb logcat -s flutter:I` 1.2s 窗口内 `GLASS_TEX captured` **376 行、fail 0**（约每 8ms 一对：`id=4 size=232x99` 与 `id=4 size=1856x789`）；
   - HUD 自动隐藏后 3s 窗口内捕获 **0 行**（隐藏态不产生采样开销）；
   - 截图 `r7_01_hud_glass_high.png` / `r7_06_high_frame_mandalay.png` 中玻璃内可辨认视频里的 `mandalay PICTURES` 标志与色块；
   - 摘录见 `docs/evidence/p5_4_r7/glass_trace_excerpt.txt`。

## 2. B — 三条路径比较与技术决策

| 路径 | 做法 | 实际验证 | 结论 |
|---|---|---|---|
| ① Flutter TextureLayer 合成（**实现**） | `_Replay._walk` 遇 `TextureLayer` → `SceneBuilder.addTexture(textureId, width, height, freeze, filterQuality)` → `scene.toImageSync(w,h)` → `drawImageRect` 画进捕获画布 | 真机 Release 2476：`GLASS_TEX captured` 每帧（约 8ms 一对）、fail 0，玻璃内显示视频（§3）；HUD 隐藏不采样；纹理 id 来自 `texture.textureId`，每 pass 缓存并在 `_capture` 收尾 `dispose`+`clear` | **采用** |
| ② Impeller / BackdropFilter / `ImageFilter.shader` | 用 `BackdropFilter` + `ui.ImageFilter.shader` 直接对真实后景采样 | 现有 `liquid_glass.dart` 是"多窗格共享 atlas + 自定义 Layer + 自有 fragment shader"架构，`uSize + uTexture` 的 shader 签名虽与 `ImageFilter.shader` 约定兼容，但要改成 backdrop 过滤需重写采集/遮罩/镜片形状链路，且无法沿用多 pane 共享 atlas | 未采用（架构改动大、无证据优于 ①） |
| ③ Android 原生 PixelCopy / 现有原生桥 | 复用 `FrameThumbBridge`（160px PNG）/ `ScrubPlayerBridge`（P9 WIP） | 两者都是缩略图/预览尺寸（160px、480×270），非全分辨率实时帧；`ScrubPlayerBridge` 属 P9 WIP（禁止触碰）；高频截图延迟与资源不可接受 | 未采用 |

**实现边界（诚实记录）**：

- `_drawTexture` 只在捕获 pass 内调用 `toImageSync` 栅格化，图像以 `(textureId, width, height)` 为键在**单次 pass 内**缓存共享；`_capture()` 对 `levels` 循环结束后统一 `image.dispose()` + `_textureImages.clear()`。
- 每帧对含视频的 band 强制失效（`drawn.add(Object())`），不复用上一帧 atlas，避免旧帧残留。
- 失败路径：空矩形、宽高越界（>4096）或 `toImageSync` 抛错时跳过并记录 `GLASS_TEX fail`（本轮真机采样中 fail=0）。
- 精确的"视频帧 → 玻璃采样"毫秒级延迟未仪器化；本轮以同帧捕获结构 + 录屏/双帧截图证明内容同步（见 §3、§6 限制）。

## 3. C — 三档玻璃真实视频对照（同一视频、同一控制组）

设备：SM-W9025（Galaxy Z Fold6），Android 15，内屏 1856×2160 @420dpi 120Hz，展开态（OPENED）。主题：橙色；播放《鬼影战士》第 1 集（网盘/直链 HLS，via 秒播）。

| 档位 | 证据 | 观察 |
|---|---|---|
| 关闭 | `r7_05_hud_glass_off.png` | 中央控制组为 M3 实色容器（中段 `primary` 实色，左右段 `surfaceContainerHighest`），无玻璃采样 |
| 标准 | `r7_04_hud_glass_standard_drag.png`、`r7_standard_drag_12s.mp4` | 玻璃内显示后方视频的模糊色彩（人脸/背景可辨），无明显色散 |
| 高质量 | `r7_01_hud_glass_high.png`、`r7_02_hud_glass_high_drag_a.png`、`r7_03_hud_glass_high_drag_b.png`、`r7_06_high_frame_mandalay.png`、`r7_07_high_drag_recording_f5.png`、`r7_high_drag_16s.mp4`、`r7_high_play_15s.mp4` | 玻璃内显示视频画面并带折射/色散（`mandalay PICTURES` 标志被拉出光晕/色散条纹）；与标准档相比折射更完整 |

**动态同步证据**：

- 拖动保持（`DOWN 900 1945 → MOVE 920 → MOVE 960`，HUD 因 `onSeekDragChanged` 取消自动隐藏）期间连拍两张：`r7_02` 与 `r7_03` 的视频画面（人物角度、字幕"身体试图排斥它时你会开始冒汗"→"这就像是超级强化版的氰化物"）不同，玻璃内的颜色/明暗随视频变化；
- 16s 录屏 `r7_high_drag_16s.mp4` 期间 HUD 持续可见、玻璃内画面随视频变化（抽帧 `r7_07_...f5.png`）；
- 15s 录屏 `r7_high_play_15s.mp4` 中 HUD 显示后 3s 自动隐藏（`GLASS_TEX` 日志同窗口消失），说明采样只在玻璃可见时发生。

**局限**：截图/录屏为离散抽帧，未对每一帧做像素级连续性统计；"无黑块/无闪烁"为对以上证据的抽样观察，不是逐帧全量证明。

## 4. D — Stops 数据源审计（结论：NOT AVAILABLE）

| 候选数据源 | 位置 / 字段 | 审计结论 |
|---|---|---|
| 影视源元数据（vod_play_from / vod_play_url） | `lib/catvod/catvod_models.dart:111-149` | 线路 `$$$` + 集数 `#` 列表，只有**集数**，没有集内时间点 |
| `PlayerContent` | `lib/catvod/catvod_models.dart:486-539`（parse/url/header/playUrl/jx/transport） | 无章节/时间轴字段；`playUrl` 只是地址回退（`catvod_repository.dart:1105`、`player_view.dart:1018`），`jx` 只是解析器标记（`player_view.dart:1037`） |
| 续播进度 | `watch_progress.dart`（positionMs/durationMs/ratio） | 仅记录断点，不是章节 |
| 直播列表 | `lib/catvod/live/live_parser.dart`（`#EXTM3U/#EXTINF/#EXTVLCOPT`） | 直播频道清单，不是集内 Stops |
| FongMi 章节能力 | `docs/PLAYER_FONGMI_587_AUDIT.md`（`MediaChapter` / `getCurrentMediaChapters` / `selectChapter`） | 依赖 Media3 内核；当前播放内核为 video_player（`Texture`），无章节 API |
| 播放源分段 / 片段索引 | 全仓 grep（chapter/tocList/segmentMark/timelineMark/stops） | 生产代码无实现 |
| 原型占位 | `lib/dev/player_proto/proto_widgets.dart`（`chapters: List<double>`） | 仅开发原型，不参与发布，不得作为数据源 |
| HLS/DASH 章节元数据 | 现有解析链路（`MAZHA_HLS_PROBE` 等仅探测档位） | 无解析实现 |

**结论**：当前 MAZHA 生产播放数据链路**没有任何可用的集内章节/时间轴标记/播放源分段数据源** —— Stops 生产数据 = **NOT AVAILABLE**。不得用集数列表冒充、不得把缓冲点当章节、不得随机生成。

## 5. E — Stops 统一模型与接入结果（PARTIAL）

新增 `lib/ui/player/player_timeline_stops.dart`：

```dart
enum PlayerStopSource { chapter, marker, external }
enum PlayerStopValidity { valid, invalid }

class PlayerTimelineStop {
  final String id;            // 稳定标识（去重/跳转）
  final Duration position;    // 相对本集起点的播放时间
  final String title;         // 可选标题（无标题为空串）
  final PlayerStopSource source;
  final PlayerStopValidity validity;
}

List<PlayerTimelineStop> normalizePlayerStops(Iterable<PlayerTimelineStop> raw, {required Duration duration});
List<Duration> resolvePlayerStopPositions(Iterable<PlayerTimelineStop> raw, {required Duration duration});
List<double> playerStopFractions(Iterable<PlayerTimelineStop> raw, {required Duration duration});
```

规范化规则（明确、可测）：

1. 总时长未知（`<= 0`）→ 返回空；
2. 丢弃 `validity == invalid`、id 为空、`position <= 0`、`position >= duration`；
3. 重复时间点：同一时间只保留**输入顺序第一条**（稳定、可预测）；
4. 结果按时间升序；
5. 来源与可选标题原样保留（供后续章节面板/跳转使用）。

与进度条的衔接（不改 R6 渲染）：

- 进度条只做几何映射：`RefProgressBar.stops` 接受规范化后的 `List<Duration>`；`build` 再映射 `s / duration` 给 painter；`progressStopInset = 12dp` 内的点不画，位于手柄之下，不遮挡手柄、不影响点击/拖动（R6 测试 B2/B4/B5/B6 已覆盖）。
- 无数据时 `stops` 为 `const <Duration>[]`，进度条按普通进度条渲染（S9 测试验证）。
- **生产链路未接入**：因为没有真实数据源（§4），`RefPlayerStage` / 播放器不会凭空构造 Stops；模型与解析器已就绪并有单测，**E 标 PARTIAL**（数据源 NOT AVAILABLE）。

## 6. F — 性能与资源（实测）

### 6.1 方法

- **SurfaceFlinger 呈现间隔**：`dumpsys SurfaceFlinger --latency 'SurfaceView[com.m3catvod/com.m3catvod.MainActivity]@0(BLAST)#…'` 每 160ms 采样一次，共 22 次；按显示帧时间戳去重后计算相邻间隔分布（`C:\pt\p5_4_r7\f_sf_r7.ps1` / `parse_sf.py`，原始样本 `docs/evidence/p5_4_r7/sf_s1.txt`、`sf_s2.txt`）。
- **纹理采样频率**：`adb logcat -d -s flutter:I | grep GLASS_TEX`（Release 2476 带 `MAZHA_GLASS_TRACE=true`）。
- **内存**：`adb shell dumpsys meminfo com.m3catvod | grep 'TOTAL PSS'`。

### 6.2 结果

| 状态 | 采样 | 呈现间隔 (ms) | 备注 |
|---|---|---|---|
| HUD 隐藏（播放中，高质量玻璃） | `sf_s1.txt`：333 帧 / 10.91s，刷新周期 8.33ms | 中位 33.33 · p90 41.66 · p95 49.99 · p99 64.07 · 最大 91.66 | 无玻璃动画驱动，呈现随视频帧率；`GLASS_TEX` 捕获 0 次/3s |
| HUD 显示（拖动保持，高质量玻璃） | `sf_s2.txt`：910 帧 / 8.0s，刷新周期 8.33ms | 中位 8.33 · p90 8.33 · p95 8.33 · p99 33.33 · 最大 41.66 | >16.68ms 13 帧 (1.4%)；>33.34ms 7 帧 (0.8%) |
| 纹理采样 | 1.2s 窗口 | 376 次 `captured`（约 188 帧 × 2 张图：232×99、1856×789） | `fail` 0；1 次 pass 共享缓存、收尾 dispose |
| 内存 PSS | HUD 隐藏 → 拖动显示 | 928,511 KB → 934,916 KB（+6.4 MB） | Graphics 551,376 KB（含视频缓冲，未做前后差分） |

### 6.3 限制（不得当结论用）

- `dumpsys gfxinfo` 对 Flutter（Skia/Impeller 自绘 + SurfaceView）无有效 HWUI 帧数据（R5 已确认），**Flutter build/raster 帧耗时本轮未取得**；
- **GPU 逐帧耗时未测**（设备非 root，未接入 Perfetto/GPU 计数器）；SF 间隔只是显示端呈现节奏，不能替代 GPU 耗时；
- 视频帧 → 玻璃采样的**毫秒级延迟未直接仪器化**；只能确认同帧捕获结构与录屏/双帧中内容同步；
- 采样窗口短（8–11s）、单设备（Fold6）、单视频，结论不外推到其它分辨率/码率；
- 未测退出播放器/切视频时的资源释放（仅验证了 HUD 隐藏不采样与每 pass 清理路径）。

## 7. G — R6 真机遗留

| 项目 | 结果 | 说明 |
|---|---|---|
| 外屏竖屏 | **NOT TESTED** | 本轮设备固定展开态；未做物理折叠 |
| 半折叠真实姿态 | **NOT TESTED** | 无法物理折叠；按 R7 要求不以 `cmd device_state` 覆盖冒充 |
| 展开横屏 | **NOT TESTED** | 未取得稳定旋转后的播放取证 |
| Reduced Motion 完整动效 | **NOT TESTED**（R5 已做部分：RM 下波形停转 0 像素差） | 本轮未重复真机对照 |
| TalkBack 基础操作与语义 | **NOT TESTED** | 本轮未启用 TalkBack 实测 |

R6 已通过项未回退：中央三连胶囊、纯色粗型 Slider、Size L inset-icon 滑块、Connected 工具栏、Vertical menu with gap、按压轮廓裁剪（本轮录屏/截图中 HUD 正常）。

## 8. H — 自动化与构建

| 项目 | 结果 |
|---|---|
| 新增测试 | `test/p5_4_r7_stops_test.dart` 9 条 + `test/p5_4_r7_glass_capture_test.dart` 6 条 = **15 passed** |
| 全量测试 | `flutter test --concurrency=1 --no-pub`：**2626 passed / 9 skipped / 0 failed** |
| 静态分析 | `flutter analyze lib --no-pub`：419 issues，**0 error**（exit 1 因既有 warning/info） |
| Release APK | build 2476：40,584,412 B；SHA-256 `EC741030D749E698DFE126193FDF1B347AFEF7943D9231356527442CD834B501`；`adb install -r` 成功，versionCode 2476（Fold6 实测播放、录屏与截图均来自该包） |
| 真机实播 | 通过：进入播放器、视频播放、HUD 显示、拖动保持、三档切换、纹理捕获日志 |

## 9. Git 与 P9 保护

- R7 提交：`75336ef21b5de900cdc95f5499c162d6b7a2cea3`（`feat(player): sample video texture into liquid glass and add timeline stops model`，21 files，+6553/−1）。
- 推送：`git push origin main` → `c5f9125..75336ef  main -> main`；三方 SHA 一致：HEAD = origin/main = `git ls-remote origin refs/heads/main` = `75336ef21b5de900cdc95f5499c162d6b7a2cea3`，ahead/behind 0/0。
- P9 复核（`C:\pt\p4_3\verify_p9.ps1`）：`files=27 same=24 diff=3`（MainActivity.kt / ref_player_stage.dart / player_stage.dart = 原有 P9 WIP），`worktreeStatusLines=23`（与开工一致），`aheadBehind=0 0`。R7 未触碰任何 P9 文件。
- 暂存方式：显式 `git add -- <21 个 R7 文件>`，未使用 `git add -A` / `git add .`；未使用 reset / clean / rebase / checkout / 强推。
- 注：APK 2476 构建于 `player_timeline_stops.dart` 新增之前；该文件当前只有测试引用，无生产 import（未接入 Stage），因此 APK 行为与最终提交一致。

## 10. 验收矩阵

| 项 | 结论 | 依据 |
|---|---|---|
| A 渲染链路审计 | **PASS** | §1：链路图 + 运行时 logcat 证据（捕获/未捕获对照） |
| B TextureLayer 视频采样修复 | **PASS** | §2：采用路径①并真机验证（内容、生命周期、每帧失效、fail=0）；延迟无毫秒测量见 §6 限制 |
| C 三档玻璃真实视频对照 | **PASS** | §3：关闭/标准/高质量截图 + 动态录屏 + 双帧差异 + 纹理日志 |
| D Stops 数据源审计 | **NOT AVAILABLE** | §4：生产链路无任何章节/时间轴数据源 |
| E Stops 真实接入 | **PARTIAL** | §5：统一模型+规范化+单测完成；无数据源，生产未接入（不伪造） |
| F 性能与资源 | **PARTIAL** | §6：SF 呈现间隔、采样频率、内存有数据；GPU 帧耗时/精确延迟未测 |
| G R6 真机遗留 | **NOT TESTED** | §7：物理多形态/Reduced Motion/TalkBack 未测 |
| H 自动化与构建 | **PASS** | §8 |
| 总矩阵 | — | 见上；未进入 β |
