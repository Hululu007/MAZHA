# P10-B 真机与构建证据索引

设备：Samsung Galaxy Z Fold6（SM-W9025），Android 15，420dpi。
测时状态：展开态（内屏），`wm size` 1856×2160 px（707.0×822.9 dp）。
安装包版本：versionName 0.1.0；APK 2500 为 B1–B4 首轮构建，APK 2501 为 HLS 代理路由修复后构建。

| 文件 | 说明 |
|---|---|
| `before_2500_home.png` | 安装 2500 前，旧包上的观看记录页（多喜一家人 第1集 42%，光影源）。 |
| `after_2500_search_guangying_filtered.png` | 聚合搜索「多喜」并筛选「光影｜不卡」源结果，出现《多喜一家人》。 |
| `after_2500_guangying_detail.png` | 光影源《多喜一家人》详情（34 集，继续观看·第1集）。 |
| `after_2500_guangying_play_8s.png` | APK 2500 起播失败：黑屏 00:00（HLS 清单误走 do=segment，Media3 后续 do=- 返回 400）。 |
| `after_2501_launch.png` | 安装 APK 2501 后启动首页（比特｜不卡，当前源提示无分类内容属该源行为）。 |
| `after_2501_history.png` | APK 2501 上的观看记录页（多喜一家人 第1集 光影）。 |
| `after_2501_history_play_10s.png` | APK 2501 从观看记录起播 10s 的真实视频画面 + 字幕。 |

## 日志路径与说明

- 设备端诊断文件：`/sdcard/Android/data/com.m3catvod/files/playback_diag.jsonl`、`source_03_b.log`。
- 2501 起播 diag：`media_type_detected kind=hls by=transport hint=hls`；`hls_variant_received bytes=23179 segments=953 ms=1327`；`player_initialized ms=4389 dur_ms=2856440 width=1920 height=1080`；分段 200/ts。
- 2501 logcat：`PROXY hls status=200 in=23179 out=131209 ... segment=953`、`PROXY request do=m3u8 ... status=200`，随后 `do=segment` 200。
- 原始 JSONL/log 含内部 URL、站点 host 与剧集 id，仅留存于设备/本地临时目录，未纳入仓库。
