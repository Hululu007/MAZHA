# P15 证据索引

P15 目标：MaterialGlass 组件生产化与 Discover / Details / Search 页面固定悬浮层接入。最终验收 APK 为 build 2593（versionCode 4593），安装于 Fold6 `SM-W9025`（Android 15，420dpi）。

## 1. 设备与环境

| 项 | 值 |
|---|---|
| 设备 | SM-W9025（Galaxy Z Fold6） |
| 内屏 | 1856×2160 px = 707.0×822.9 dp，`cmd device_state state 3` |
| 外屏 | 968×2376 px = 368.8×905.1 dp，`cmd device_state state 0`（DeviceStateManager 真实外屏面板，非物理合盖） |
| APK | build 2593，19,816,059 bytes，SHA-256 `66A03FB2BE92F029D84D9028BAA7220B7164996725E1E65F657AFB89F9A08F63` |
| 安装版本 | `versionCode=4593`，`minSdk=24`，`targetSdk=37` |
| 字号测试 | 系统 `font_scale=2.0` 截图后已恢复 `1.0`（`device_matrix.txt`） |
| 玻璃开关测试 | Theme Center：高质量 → 关闭（实色回退截图）→ 高质量恢复（2026-12-29 14:09–14:10，`device_matrix.txt`） |
| 工具路径 | `D:\dev\flutter\bin\flutter.bat`、`D:\dev\android-sdk\platform-tools\adb.exe` |

## 2. 端侧截图（全部位于本目录）

| 文件 | 场景 | 验收点 |
|---|---|---|
| `p15_final_discover.png` | 内屏 Discover 常态 | FAB 位于垂直 dock 左侧，不与 dock/继续观看栏遮挡 |
| `p15_final_fab_open.png` | FAB 展开 | 3 个玻璃 pill：元数据设置/刷新推荐/搜索影视；玻璃圆角与安全边距正常 |
| `p15_final_searchbar.png` | Discover 搜索态（软键盘打开） | 玻璃搜索栏位于状态栏时钟/图标下方，无重叠（修复后）；搜索框聚焦 |
| `p15_final_modules.png` | Discover 滚动到模块区 | 本周趋势/热门动漫/豆瓣热门电影真实模块卡片可读、FAB 仍可见 |
| `p15_final_radial.png` | 长按 TMDB 模块卡「哆啦A梦」 | 径向菜单打开：scrim、中心 lens 与环形操作项；真实卡片锚点 |
| `p15_final_radial_cancel.png` | 径向菜单外离环点击 | 菜单已关闭、返回模块列表，未误触发动作 |
| `p15_final_detail2.png` | 详情页（哆啦A梦）加载完成 | 左上返回、右上分享为 MaterialGlass 圆形玻璃按钮，位于海报上层 |
| `p15_final_play.png` | 点击播放后播放器控制层 | 真实视频画面 + 玻璃 HUD：返回、顶部工具栏、中央 ±10/暂停、底部锁定/选集，时间 00:01 / -32:42 |
| `p15_final_player1.png`、`p15_final_player2.png` | 播放器自动隐藏控制条后 | Bilibili 水印、字幕与连续变化画面；证明真实播放而非静态 UI |
| `p15_final_search_page.png` | 内屏 Search 标签页 | 玻璃搜索输入框、最近搜索/本原热词、垂直 dock |
| `p15_final_outer_search.png` | 外屏 Search | 368.8dp 宽：搜索栏/热词换行，底部横向 dock 正常 |
| `p15_final_outer_discover.png` | 外屏 Discover | 三列模块网格、底部横向 dock、FAB 位于 dock 上方 |
| `p15_final_outer_fab.png` | 外屏 FAB 展开 | 菜单 3 项完整显示、无裁切 |
| `p15_final_font200_discover.png` | 内屏 200% 字号 Discover | 标题/标签/排版放大，scope chips 与 FAB 可用，无崩溃 |
| `p15_theme_off.png` | Theme Center「液态玻璃」选择关闭 | 关闭项蓝色勾选，证明玻璃开关真实切换 |
| `p15_glassoff_discover.png` | 玻璃关闭后的 Discover（内屏） | 右侧 dock 与底部 FAB 回退为实色表面，卡片/继续观看布局不变 |
| `p15_glassoff_fab.png` | 玻璃关闭后的 FAB 快捷菜单 | 3 项胶囊为实色回退表面，菜单可展开、无裁切 |
| `p15_theme_restored.png` | 验收结束后恢复「高质量」 | 高质量项重新勾选，未把设备留在关闭态 |

## 3. 日志证据

> `*.log` 完整日志位于本地本目录，但被 `.gitignore:3` 的 `*.log` 规则忽略、不入库；入库证据为 `test_summary.txt`、各 `.status.txt` 与截图。下表同时保留本地完整日志名以便复现。

| 文件 | 说明 |
|---|---|
| `p15_tests_final4.log` / `.status.txt` | 9 个相关测试文件回归，`+75: All tests passed!`，`TEST_EXIT=0` |
| `p15_test_threshold.log` / `.status.txt` | P15 组件+集成 18 条（含快速释放阈值）测试通过 |
| `p15_hud_regression_final.log` | P5.4 HUD / MaterialGlass 回归 6 文件 `+124: All tests passed!` |
| `p15_analyze_12.log` / `.status.txt` | 定向 analyzer：19 条既有 info/warning，0 error（退出码 1 来自 intent/存量 lint） |
| `build_2593.log` / `build_2593.status.txt` | release arm64 构建日志与 APK 元数据/SHA-256 |
| `p9_sha256_p15_now.txt` / `.status.txt` | P9 27 文件 SHA 对比：P9_MATCH=27，P9_DIFF=0 |
| `device_matrix.txt` | 设备、版本、字号恢复与播放摘要 |
| `perf_summary.txt` / `perf_latency_fabopen2.txt` | SurfaceFlinger 补充采样：Discover FAB 展开动画 122 帧 / 1.108s，呈现延迟 avg 16.04ms、max 21.70ms，帧间隔 p50 8.33ms、max 41.66ms；仅单次动画观测 |

## 4. 真机操作记录（复现要点）

1. `adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` → `Success`，`versionCode=4593`。
2. 展开态：`input keyevent KEYCODE_WAKEUP`、`wm dismiss-keyguard`、`cmd device_state state 3`，启动 `com.m3catvod/.MainActivity`。
3. 点击 vertical dock 的「发现」（约 device 1710,1390）；FAB 约在 (1502,2018)。
4. 搜索项点击后输入 `Harry` 验证 TMDB 搜索；键盘弹出时截图确认状态栏避让。
5. 关闭搜索，用 `input keyevent 20`（DPAD_DOWN）滚动（内屏 Discover 上 adb 触摸 swipe 未滚动，DPAD 可滚动；这是输入注入边界，已写入报告）。
6. 长按模块卡「哆啦A梦」(193,935) 900ms 打开径向菜单；点击角落 (60,1940) 离环取消。
7. 点击模块卡进入详情；点击「播放」进入真实播放，控制条约 2 秒自动隐藏。
8. 外屏：`cmd device_state state 0`；Search/Discover/FAB 截图；恢复 `cmd device_state state 3`。
9. 200% 字号：`settings put system font_scale 2.0` → 重启应用 → Discover 截图 → `settings put system font_scale 1.0` 恢复。
10. 玻璃关闭回退：我的 → 右上外观图标（约 device 1755,181）→ Theme Center「液态玻璃」→ 关闭（预览约 x233,y773 → device 约 363,1204）→ 返回 Discover 截图 → 点 FAB (1502,2018) 截图菜单 → 重开应用回 Theme Center 点「高质量」（device 约 1494,1204）并截图恢复确认。

## 5. 未覆盖 / NOT TESTED

- 分屏窗口、铰链/多窗口切换。
- 低端/旧版 Android 硬件设备的真实性能与回退（Fold6 上玻璃关闭→实色→恢复已按 §2/§4 验证；组件测试覆盖 `forceFallback`/`LiquidGlassScope(enabled:false)`）。
- TalkBack 系统开关、减少动效系统开关（widget 测试覆盖语义/Reduce Motion）。
- 低刷新率/长时热/视频播放帧率/连续滚动性能未采样；仅补充了单次 Discover FAB 展开动画的 SurfaceFlinger 帧采样（见 `perf_summary.txt`，PARTIAL）。`dumpsys gfxinfo com.m3catvod` 对 Flutter 返回 `Total frames rendered: 0`，未采用为性能结论。
