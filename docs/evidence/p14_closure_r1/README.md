# P14-CLOSURE-R1 证据索引

采集日期：2026-12-29（Asia/Shanghai）。设备：Galaxy Z Fold6 `SM-W9025`（`RFCX61NMQQM`），Android 15；内屏 1856×2160 / 420dpi，外屏 968×2376；折叠态通过 `cmd device_state state 0/3` 切换。

| 类别 | 文件 | 说明 |
|---|---|---|
| 基线与保护 | `p9_sha256_before.txt` | 开工 27 个 P9 保护文件 SHA-256 快照；收口复核 `P9_DIFF=0` |
| 基线与保护 | `p9p10_wip_before.patch`、`p9p10_wip_stat_before.txt` | 开工既有 P9/P10 WIP 备份（未暂存/未提交） |
| 基线 | `build_2577_baseline.txt` | 任务开始前 build 2577 基线 |
| 构建 | `build_2583.log/.status.txt`、`build_2584.log/.status.txt`、`build_2585.log/.status.txt`、`build_2586.log/.status.txt` | D 诊断/修复、C 生产 MaterialGlass 的 Release arm64 构建 |
| 测试 | `test_d_and_interaction.log`、`test_p13_group.log`、`test_c_material_glass.log`、`test_full_2586.log/.status.txt` | D/交互定向 39、P13 组 71、C 组 124、全量 `+3187 ~9` 通过 |
| 测试环境 | `quickjs_tests_with_test_config.log/.status.txt` | Windows QuickJS DLL 配置后 5 个 JS 文件 +44 通过 |
| 分析 | `analyze_c_material_glass.log/.status.txt`、`analyze_full_2586.log/.status.txt` | C 定向 0 issue；全量 526 issues（414 info + 112 warning，0 error），exit 1 为存量告警 |
| B Guard QR/chooser | `p14r1_chooser2.png`、`p14r1_choice_closed.png`、`p14r1_quark_qr.png`、`p14r1_quark_accel.png`、`p14r1_uc_qr3.png`、`p14r1_baidu_qr3.png`、`p14r1_aliyun_qr.png` | 统一「站源验证」面板、三选项选择器、夸克登录/加速、UC、百度、阿里 QR |
| B 官方授权 | `p14r1_pan_quark_official.png`、`p14r1_pan_baidu_official.png`、`p14r1_pan_uc_official.png` | 官方 PanLoginCenter 抽屉，与 Guard 站源验证分离 |
| D B 站失败链路 | `p14r1_2583_bili_player.log`、`p14r1_2584_bili_player.log`、`p14r1_2584_bili_player.log`、`p14r1_2584_bili_player.png` | 2583 校验失败 `blocked address 127.0.0.0/8`；2584 进入本地代理后 `PROXY request do=bili ... status=400` |
| D B 站修复成功 | `p14r1_2585_bili_player.log`、`p14r1_2585_bili_player.png`、`p14r1_2585_bili_controls1.png`、`p14r1_2585_bili_controls2.png` | 修复后真实播放，`guard proxy loader ready`、`PLAYER init ok dur=2:29:10 size=853x480`；00:26→00:33 进度 |
| C 真实视频/HUD | `p14r1_c_2586_bili_playing.png`、`p14r1_c_2586_hud_inner.png`、`p14r1_c_2586_bili_player.log` | MaterialGlass 生产 HUD 在真实 B 站视频上的画面与控制条 |
| C 交互 | `p14r1_c_2586_paused2.png`、`skip10.png`、`before_back.png`、`after_back.png`、`more.png`、`more2.png`、`subtitle.png`、`audio.png`、`aspect.png`、`episodes2.png`、`locked.png`、`unlocked.png` | 暂停、±10s、更多/速度、字幕、音轨、比例、选集、锁屏/解锁 |
| C 屏幕/回退 | `p14r1_c_2586_outer_hud.png`、`inner_return.png`、`appearance.png`、`glass_off_player.png`、`glass_restored.png` | 外屏横屏+内屏恢复、外观三档、关闭玻璃回退（#898A8E）与恢复高质量（#B4B5B9） |
| F 回归 | `p14r1_c_2586_wogg_results.png`、`wogg_detail.png`、`wogg_player.png`、`wogg_player.log` | 玩偶哥哥普通 Guard 源真实播放成功（1920×1080，1:28:41） |
| F 普通源上游失败 | `p14r1_c_2586_regular_player2.png`、`regular_full.log`、`regular_line2_after.png` | 荐片 VIP 线路 `do=m3u8` 上游 IOException/502、SocketTimeout；不作为本次改造回归 PASS |
| C 性能 | `perf_2586_surface_latency_raw.txt`、`perf_2586_temp.txt`、`perf_2586_battery.txt`、`perf_2586_meminfo.txt`、`perf_2585_gfxinfo.txt` | SurfaceFlinger 127 帧/3.04s（中位 24.69ms）；37.7℃/PSS 689.6MB；gfxinfo 对 Flutter Vulkan 为 0 帧，不可用 |

缺失/限制：Android 15 以外版本、低端机长时间热/功耗/GPU、TalkBack/200% 字号、网盘真实播放本轮未测；普通源荐片仅得到上游超时，未用 mock 冒充播放成功。完整说明见 `../../migration/MAZHA_P14_CLOSURE_R1.md`。
