# P10-H 最终普通 Release — Fold6 真机验收

## 构建

- 命令：`flutter build apk --release --build-number 2525`（不带 `M3_COMPAT_SWEEP` 定义）
- 构建作业：`pwsh-a498425e21e444a2`，`BUILD_EXIT=0`；Gradle `assembleRelease` 2712.4 s
- APK：`M3CatVod/build/app/outputs/flutter-apk/app-release.apk`
- 大小：41,953,647 B（40.0 MB）
- mtime：2026-12-24 15:54:23
- SHA-256：`a622a6ef989120659a265fe79c2a1d3676d6a4ae821bb50d8fcb9a83bfb17f8d`
- 副本：`_p10h/release_final.apk`（同 SHA-256）

## 安装

- 设备：Samsung Galaxy Z Fold6 `SM-W9025`，Android 15 / API 35
- `adb install -r` 成功；保留应用真实订阅、配置与历史数据
- versionCode 2525 / versionName 0.1.0；`lastUpdateTime=2026-12-24 15:59:19`
- 启动：`am start -n com.m3catvod/.MainActivity`，`topResumedActivity=com.m3catvod/.MainActivity`

## 双屏

- 内屏（`cmd device_state state 3`，OPENED）：1856×2160；主页/点播源入口/底部导航正常显示。截图 `final_fold6_inner_1856x2160.jpg`。
- 外屏（`cmd device_state state 0`，CLOSED）：968×2376；同一 `MainActivity` 仍在最前，界面重排为窄屏竖版、底部导航，无截断/崩溃。截图 `final_fold6_outer_968x2376.jpg`。
- 验收后切回 `cmd device_state state 3`。

## 最终 Release 真实起播（生产路径，不经 sweep harness）

- 在点播源选择器（共 49 个站点）中选择 `MTV1`；首页加载成功。
- 进入「高清MV」分类（页面显示已加载 30 部），打开首条内容，点击「播放」。
- 实际起播 + 位置持续递增，日志（节选，详见 `final_release_playback_log.txt`）：
  - `PLAYER init ok dur=0:03:56.600000 size=1916x1080 aspect=1.7740740740740741`
  - `PLAYER state[t2s] pos=1589 ... playing=true ...`
  - `PLAYER state[t8s] pos=7474 ... playing=true ...`
  - `PLAYER state[t16s] pos=15485 ... playing=true ...`
  - `PLAYER state[t22s] pos=21476 ... playing=true ...`
- 解码：`MediaCodec [c2.qti.avc.decoder] setting surface generation ...`；`ResourceManagerService` 报告 1916×1080 硬件视频解码。
- 日志中播放地址 host 已替换为 `<redacted>`；验收期间无应用 FATAL/ANR。
- 播放画面截图：`final_fold6_final_release_playback_mtv1.jpg`。

## 备注

- 该验收使用最终普通 Release 包（非带 `M3_COMPAT_SWEEP` 的 R7 harness），走用户真实 UI 路径完成，验证最终交付包本身可启动、双屏正常、真实源可起播。
- R7 全 49 站数据与逐站判定见 `compatibility_matrix.md`、`site_test_matrix.json`、`site_verdicts.json`。
