# P11 普通 Release 真机验收（Fold6）

## 1. 安装与版本

- 包来源：`_p11/mazha-p11-release.apk`（仓库外构建产物副本），`flutter build apk --release --build-number 2528`，非 sweeper 包（未传 `M3_COMPAT_SWEEP`）。
- 大小：42,061,579 B；SHA-256：`67703ADD5595CDBF446F4EBD70C1850E8876A623BB852C906C56EB49DA3B42E5`。
- 安装：`adb install -r` 成功；保留既有订阅、配置和观看数据（未执行 clear）。
- 设备：Samsung Galaxy Z Fold6 `SM-W9025`，Android 15 / API 35，应用 versionCode 2528、versionName 0.1.0。详见 `release_apk_build.txt`。

## 2. 展开态 UI 与播放

1. 冷启动进入首页，当前源初始为爱刷；点顶部当前源区域打开“切换播放源”面板，面板显示共 49 个站点。
2. 选择 `MTV1`（易听┃音乐），首页加载 6 个分类；点“高清MV”分类，页面显示“已加载 30 部”。
3. 打开第一条 MV 详情，点“继续观看 · 第1集”开始播放。

播放日志摘录（`release_playback_log.txt`，域名已脱敏）：

- `ExoPlayerImpl Init ... [AndroidXMedia3/1.9.2]`，视频解码器 `c2.qti.avc.decoder`，音视频异步 MediaCodec 均创建成功。
- `PLAYER init ok dur=0:03:56.600000 size=1916x1080 aspect=1.7740740740740741`。
- `t2s pos=35885`、`t4s pos=37689`、`t6s pos=39687`、`t8s pos=41686`，均 `init=true playing=true buffering=false`，进度持续增长。
- 截图：`screenshots/release_play_inner.jpg`（1856×2160，播放画面正常）。

## 3. Fold6 内外屏切换

- 播放中执行系统折叠态切换：`adb shell cmd device_state state 0`，`wm size` 为 968×2376；`dumpsys activity` 的 `topResumedActivity` 为 `com.m3catvod/.MainActivity`；外屏截图 `screenshots/release_play_outer.jpg`（2376×968，视频正常显示）。
- 执行 `adb shell cmd device_state state 3` 回到展开态，`wm size` 为 1856×2160。切换瞬间 t26s 出现一次 `playing=false vol=0.0`，t28s 恢复 `playing=true`，`pos=61623` 继续递增（`release_fold_log.txt`）。
- 全程无应用 `FATAL EXCEPTION`、无 ANR。
- 说明：这是系统 DeviceStateManager 的真实外屏/内屏切换，不是人工物理合盖；仅验证了 MTV1 一条普通 Release 播放样本，云盘账号授权下的真实直链未在本步骤中验收。

## 4. 证据文件

- `release_apk_build.txt`
- `release_playback_log.txt`
- `release_fold_log.txt`
- `screenshots/release_play_inner.jpg`
- `screenshots/release_play_outer.jpg`
