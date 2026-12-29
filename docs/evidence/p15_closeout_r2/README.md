# P15-CLOSEOUT-R2 证据索引

日期：2026-12-29。基线 `a079554ae78e7ddb986492ce390c403f6a6cd901`。
本轮 R2 代码/自动化测试与 APK 结果如下；Fold6 真机阶段完成 R2-E 的 TalkBack 启图准备后进入安全锁屏，重启后 ADB 变为 `(no serial number) offline`，因此无 R2 真机截图/录屏/性能数据，相关结论为 `BLOCKED`（见 `device_blocker.txt`），不以 R1 证据替代。

| 文件 | 内容 |
|---|---|
| `r2_detail_tests2.log` | B：`p15fr2_detail_tmdb_retry_test.dart` 2 项通过（错误分类 + 重试、Worker 抛错不覆盖失败） |
| `r2_search_filters_test3.log` | D：`p15fr2_search_filters_test.dart` 5 项通过 |
| `r2_reg_detail_search.log` | B+D 新旧相关 5 文件合计 `+22` 通过 |
| `r2_c_travel_test1.log` | C：新增 travel merge 测试 2 项通过 |
| `r2_c_material_glass_test.log` | C：`p14_h_material_glass_test.dart` 10 项通过（真实视频原型改造前） |
| `r2_c_merge_reg3.log` | C：3 文件合计 `+25` 通过（含新增与既有 MaterialGlass 测试） |
| `r2_full_regression1.log` | 14 个 P15/P14 相关测试文件合计 `+85` 通过 |
| `r2_analyze_2.log` | R2 涉及 10 文件 analyze：0 error（原有 warnings/info） |
| `r2_c_merge_analyze3.log` | C 变更 4 文件 analyze：0 error（goo.dart 4 条既有风格 info） |
| `r2_analyze_lib.log` / `.status.txt` | 全量 `flutter analyze --no-pub lib`：366 issues，0 error |
| `build_2598.log` / `.status.txt` / `build_2598.txt` | release 分 ABI 构建成功，arm64 APK SHA-256 见文件 |
| `p9_sha256_p15closeoutr2_now.txt` | P9 27 文件校验结果 |
| `r2_talkback_services_orig.txt` | TalkBack 测试前原始 accessibility services（已恢复） |
| `r2_unlock_try3.png` | 尝试解锁时的三星安全锁屏画面（非产品 UI 证据） |
| `device_blocker.txt` | Fold6 设备阻塞记录、残留设置与恢复入口 |

APK（未安装、未真机验证）：`..\_p14_closure_r1\app-2598-arm64-v8a-release.apk`，
SHA-256 `01054EA3FC64D38054338EE6D0D5B256C07FB4685B8B4A3CBAAEEA340A2E53C4`，build 2598 / versionCode 4598。
