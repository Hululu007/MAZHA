# P15-FINAL-R1 证据索引

任务：MaterialGlass 视频/玻璃层审查 + Lumora Discover / Details / Search 差距审查与修复。
基线：`5cccbd7c7507a424d2910502455e44f1a97e3e43`（P15 交付）。
实现提交：`95eaabd55fe470def0e6b5b4507b104a62000107`。
验收 APK：build 2596（versionCode 4596），SHA-256 `22325BDEBCDF23E6BCAFB64749B01D752C68CB950E86FBBFBD65EC2D19D3143A`；Fold6 `SM-W9025`，内屏 1856×2160 px = 707.0×822.9 dp，外屏 968×2376 px = 368.8×905.1 dp，Android 15，420dpi，USB 供电。

## 1. 构建与测试

| 文件 | 内容 |
|---|---|
| `build_2596.txt` | build 2596 大小/时间/SHA-256、versionCode、基线/提交 |
| `test_summary.txt` | 定向/回归/分析结论摘要 |
| `p15fix_tests2.log` | 定向 3 个测试文件 `+11: All tests passed!` |
| `p15finalr1_regression1.log` | 9 个 P15/页面测试文件 `+67: All tests passed!` |
| `p15fix_analyze2.log` | 3 个改动文件 analyze：2 条既有 unused-import warning、0 error |
| `p15fr1_analyze_lib.log` / `.status.txt` | 全 `lib` analyze：365 条既有 info/warning，`ERROR_COUNT=0` |
| `p15fr1_glass_capture_regression.log` / `.status.txt` | TextureLayer 捕获 G1–G6 + P15 MaterialGlass + P14-CLOSURE-R1 HUD 共 24 条通过，`TEST_EXIT=0` |
| `p9_sha256_p15fr1_now.txt` | P9 27 文件 SHA-256 复核：`P9_MATCH=27`、`P9_DIFF=0`、`P9_MISSING=0` |

## 2. 真机截图（build 2596，内屏除注明外）

| 文件 | 场景 | 验收点 |
|---|---|---|
| `p15_2596_filters.png` | Discover 顶部 | 年份「2024」、类型「科幻」均为蓝色选中态；状态栏/FAB/dock 正常 |
| `p15_2596_filtered_clean.png` | 筛选后的发现候选 | TMDB 候选网格正常加载，卡片均标 2024，无「TMDB 请求异常」 |
| `p15_2595_unfiltered_candidates.png` | 未筛选候选（2595 历史截图） | 无筛选时 TMDB 候选正常回退加载（4 列、含 TMDB 分） |
| `p15_2596_search_open.png` | Search 标签页空闲态 | 玻璃搜索输入框、最近搜索、本原热词、dock |
| `p15_2596_search_results.png` | Search 输入 `dune` | 真实来源聚合结果（7 源有结果/18 无结果/1 失败/2 未知/4 需授权），封面与分组可见 |
| `p15_2596_search_longpress.png` | 长按搜索结果卡 | 共享径向菜单打开（信息/搜索同名/重新搜索 3 项） |
| `p15_2596_search_radial_detail.png` | 点径向「信息/详情」 | 进入统一详情页（来源标题、播放键、选集），无锚点渲染异常 |
| `p15fr1_play_start2.png` | 详情→继续观看 | B 站真实 VOD 全屏播放（沙丘系列解说合集） |
| `p15fr1_play_hud.png` | 30 分钟结束点击画面 | 真实视频 + 玻璃 HUD，11:14 / -01:08，暂停图标（播放态） |
| `p15fr1_stability_end.png` | 30 分钟结束 | 仍有真实视频画面更新（未退出/未崩溃） |
| `p15fr1_font200_home.png`、`p15fr1_font200_discover.png`、`p15fr1_font200_discover2.png` | 200% 字号（内屏） | 主页与 Discover 可读可操作；中间一张有微信通知横幅遮挡，`discover2` 为干净重拍 |
| `p15fr1_reduce_motion_discover.png`、`p15fr1_reduce_motion_fab.png` | 减少动效（系统动画缩放 0，内屏） | Discover 与 3 项 FAB 菜单可用 |
| `p15fr1_outer_home.png`、`p15fr1_outer_discover.png`、`p15fr1_outer_search.png` | 外屏 968×2376（state 0，真实外屏面板） | 横向 dock、Discover 筛选条/FAB、Search 玻璃输入可视；外屏 Discover 截图时 hero 仍在加载 |
| `p15fr1_outer_home.xml`、`p15fr1_outer_search.xml` | 外屏节点转储 | 底部 dock 节点中心坐标与 Search 节点（见 `p15fr1_layout_notes.txt`） |
| `p15fr1_halfopen.png` | `cmd device_state state 2` | 仍为 1856×2160 全宽 Search，无物理铰链分栏几何（BLOCKED） |
| `p15fr1_split.png`、`p15fr1_split2.png` | 分屏尝试 | 应用 bounds 仍全屏；Settings 仍全屏，无真实并排分屏（BLOCKED） |
| `p15fr1_landscape_home.png`、`p15fr1_landscape_discover.png` | 横屏 2160×1856 | 主页/Discover 正常渲染，无崩溃 |
| `p15fr1_a11y_search.png`、`p15fr1_a11y.xml`、`p15fr1_a11y_summary.txt` | Search 结果语义树 | 59 nodes、36 clickable、15 long-clickable 结果卡；摘要含长按/选中证据 |
| `p15fr1_talkback_home.png`、`p15fr1_talkback_home2.png`、`p15fr1_talkback_home3.png`、`p15fr1_talkback_notes.txt` | TalkBack 启用尝试 | 系统进入首次培训/锁屏，未完成 MAZHA 内 TalkBack 验证（BLOCKED）；截图不是应用朗读证据 |

## 3. 30 分钟稳定播放（已完成）

| 文件 | 内容 |
|---|---|
| `p15fr1_stability_meta.txt` | 采样起点、设备/构建、结束标记（DONE） |
| `p15fr1_stability.ps1` | 采样脚本（每 60 秒，31 点） |
| `p15fr1_stability.csv` | 31 个采样点原始数据 |
| `p15fr1_stability_summary.txt` | 汇总统计 |
| `p15fr1_play_hud.png`、`p15fr1_stability_end.png` | 结束时真实视频/HUD 截图 |

摘要：2026-12-29 18:07:56 → 18:37:57；31 点全部成功，31 点 top activity 为 `com.m3catvod/.MainActivity` 且 Awake。电池 99%→99%（USB 供电），温度 31.0–31.9°C（平均 31.43）。PSS 首 661,104 / 平均 675,431 / 峰值 694,517 / 末 679,622 KB。SurfaceFlinger 每点 126–127 帧，估算合成帧率 29.9–40.5 fps（平均 36.45）；呈现延迟每点均值 12.51–13.69 ms，最大单点峰值 23.51 ms；帧间隔每点均值 24.66–33.39 ms，最大间隔 83.32 ms；>33 ms 间隔每点 41–93 次。
说明：SurfaceFlinger 层节奏是合成帧提交/呈现延迟，不是视频解码 FPS 或 GPU 帧时间；视频内容为角色扮演/解说等偏静态画面，compositor 帧数低于 120 Hz。USB 供电下电量不作续航结论，温度只作热稳定旁证。未对自动切集计数，不能推断切集次数。

## 4. 无障碍/自适应检查结论

- 200% 字号：PASS（截图/可操作；测试后恢复 1.0）。
- 减少动效：功能 PASS；静态截图不证明动效时序，widget 测试覆盖吸附路径（测试后恢复 1/1/1）。
- 外屏：PASS（state 0 真实外屏面板，368.8×905.1 dp；非物理合盖）。
- 横屏：PASS（user_rotation=1，2160×1856；测试后恢复）。
- 语义树：静态 PASS（Button content-desc/selected/long-clickable），不代替 TalkBack 实测。
- 半折叠/铰链、真实分屏、TalkBack 实机朗读：BLOCKED（详见 `MAZHA_P15_FINAL_R1.md` §6、`p15fr1_layout_notes.txt`、`p15fr1_talkback_notes.txt`）。
- 设备设置恢复：font_scale=1.0、动画缩放 1/1/1、user_rotation=0、accelerometer_rotation=1、screen_off_timeout=30000、stay_on_while_plugged_in=0、device_state=3；结束时设备留在锁屏，应用已 force-stop。

## 5. 约束

- 只暂存 P15-FINAL-R1 自有文件；P9/P10 WIP 不暂存、不清理。
- `.log` 文件被 `.gitignore:3` 忽略，本目录日志用显式 `git add -f` 纳入；原始设备日志/CSV 同时保留在 `..\_p14_closure_r1\`。
- 严格 XML 解析 `p15fr1_a11y.xml` 会因 Flutter content-desc 中的字面引号失败，因此另存 `p15fr1_a11y_summary.txt`（正则计数）；两者均保留。
