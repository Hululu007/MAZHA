# P14 证据索引（P14-A / P14-B）

采集设备：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）。
采集日期：2026-12-28（设备本地时间）。
内屏：1856×2160 px / 420dpi / 707.0×822.9dp（展开态）；外屏：968×2376 px / 368.8×905.1dp（`cmd device_state state 0` 折叠态，非物理合盖）。
截图命令：`adb shell screencap -p -d <display-handle> /sdcard/x.png`（内屏 handle `4630946165277524611`，外屏 `4630947194243491972`）。

| 文件 | 内容 |
|---|---|
| `p14_2562_accel.png` | Guard 夸克「再扫一次加速」二维码的 MAZHA 统一「站源验证」面板（build 2562） |
| `p14_2562_closed.png` | 关闭 Guard 面板后回到首页 |
| `p14_2562_ui.xml` | 对应 UI 语义树（站源验证、加速文案、二维码、关闭） |
| `p14_guard_2562_excerpt.log` | build 2562 关键日志：Toast router、Toast suppressed、loop stopped、mode=accelerate、dismissed/closed |
| `p14_2564_panel.png` / `p14_2564_filled.png` / `p14_2564_refreshed.png` | SpiderHost QA 表单首轮：展示、填写、校验刷新（build 2564） |
| `p14_2564_ui.xml` / `p14_2564_ui2.xml` / `p14_2564_ui3.xml` | 2564 表单/选择/刷新状态 UI XML |
| `p14_2564.log` | 2564 日志（含 `done ok=false error=SpiderHostException`，暴露 QA 夹具返回空串问题） |
| `p14_2565_panel.png` / `p14_2565_filled.png` / `p14_2565_verified.png` / `p14_2565_done.png` | build 2565 完整 Spider 流程：展示→填写→校验刷新→完成回首页 |
| `p14_2565.log` | 2565 日志：shown → refreshed ×2 → done ok=true → dismissed |
| `p14_2565_cancel.png` / `p14_2565_cancel.log` | 头部关闭取消：dismiss done ok=true + dismissed |
| `p14_2565_outer.png` / `p14_2565_outer.xml` / `p14_2565_outer.log` | 外屏 968×2376 紧凑底部面板、关闭事件；对应 display handle `4630947194243491972` |
| `p14_2566_after.png` | 普通发布构建 2566 自动探针结束后的首页，无弹窗/二维码/Toast |
| `p14_2566_probe_excerpt.log` | 2566 探针摘要：49 站、343/343 记录、无 Guard interaction/重建；46 次 Guard 跳过见完整日志 |
| `p14_2566_live.log` | 2566 正式构建启动到探针结束的 logcat（`M3CatVod flutter`） |
| `p14_analyze_full.log` | 全量 `flutter analyze lib --no-pub` 输出（366 条存量 info/warning，0 error） |
| `p14_build_2565.log` | 2565 QA release 构建日志 |
| `p14_tests_final.log` | 最终 P14 测试：`00:02 +14: All tests passed!`（site 6 + spider 8） |
| `p9_protected_sha256_check.txt` | P9 27 文件相对 P13-R3 最终快照的 SHA-256 校验（27 MATCH / 0 DIFF） |
| `p14b_upstream_audit.txt` | P14-B 上游 Lumora 快照：仓库、HEAD、LICENSE 哈希、文件计数、Manifest/颜色证据、候选筛选与采用边界 |
| `p14b_sync.txt` | P14-B 文档提交 `b40d738`、推送、三方核对与 P9 27 文件复核记录 |

P14-A 细节见 `../../migration/MAZHA_P14_UNIFIED_UI_LUMORA_MIGRATION.md`，P14-B 审计见 `../../migration/MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md`。
