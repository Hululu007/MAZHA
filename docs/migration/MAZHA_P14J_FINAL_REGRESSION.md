# MAZHA-P14-J 最终回归与交付报告

- 日期：2026-12-29（设备本地时间）
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 基线（P14-I 同步提交）：`110b37b0f3f0de2be5bafcc227208c828ceaef23`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 最终验收构建：build 2577 / `versionCode 4577`（arm64-v8a release，`19,786,427` bytes，SHA-256 `3530f304e2b564756ce3f2711f8ecff6df69083399de3b733ea91b7f774f329c`）
- 证据：`docs/evidence/p14/`（P14-J 相关文件清单见 `p14j_evidence_manifest.txt`）

## 1. 结论

**P14-J：PASS（限定在 P14/P13/P9/普通源/守卫聚焦回归、静态分析与 Fold6 真机 smoke；全量测试中的 34 个 JS 运行时失败为 Windows 主机缺 `quickjs_c_bridge.dll` 的既有环境限制，不宣称全量通过）。**

P14-A–J 各阶段至此全部完成交付：P14-J 未修改源码、测试或构建配置，仅执行最终回归、构建、真机验收并归档报告/证据。P14/P13/P9/普通源/守卫的 58 个测试文件 636 条用例全部通过；全量 `flutter test --no-pub` 为 `+3140 ~9 -34`，34 个失败全部命中 `quickjs_c_bridge.dll` / `error code: 126`，没有 P14/P13/P9/普通源/守卫失败。全量 `flutter analyze lib --no-pub` 为 367 条存量 warning/info、0 error。build 2577 在 Fold6 内屏（1856×2160，420dpi）与外屏（设备折叠态切换 968×2376）完成 smoke；内屏浏览/搜索/详情/播放（可用直链源）与最终首页恢复完成，logcat 0 Flutter error、0 FATAL、0 overflow。

## 2. 自动化回归

| 项目 | 结果 | 证据 |
|---|---|---|
| P14 相关测试 | 11 个文件纳入回归；全部通过 | `p14j_regression_core_final.log` |
| P13 相关测试 | 8 个 `p13_r3_*` 文件；全部通过 | 同上 |
| P9 相关测试 | 18 个 `p9_*` 文件（含既有 P9 WIP 测试文件，只运行未修改/未提交）；全部通过 | 同上 |
| 普通源 / 聚合相关测试 | 15 个文件；全部通过 | 同上 |
| 守卫 / Expressive 相关测试 | 6 个文件；全部通过 | 同上 |
| **聚焦回归合计** | **58 文件，636/636 通过，REG_EXIT=0** | `p14j_regression_core_final.log` / `.status.txt` |
| 全量 `flutter test --no-pub` | `+3140 ~9 -34`，FULLTEST_EXIT=1；34 个失败全部为 JS 运行时环境失败 | `p14j_fulltest.log` / `.status.txt` / `p14j_fulltest_summary.txt` |
| 全量 `flutter analyze lib --no-pub` | 367 issues（80 warnings、287 info、0 errors），exit 1 仅因存量 warning/info | `p14j_analyze_lib.log` / `.status.txt` / `p14j_analyze_lib_summary.txt` |

执行备注：聚焦回归首次命令误写不存在的 `aggregate_search_type_bucket_test.dart`，正确文件为 `aggregate_type_bucket_test.dart`；更正后 58 文件全跑并通过，仓库无源码或测试改动。全量测试的 34 个失败分属 5 个 JS 运行时文件（`p11_core_p2_transport_test.dart`、`p4_host_dsl_test.dart`、`p4_js_category_filters_test.dart`、`p4_js_http_replay_test.dart`、`p4_js_site_client_test.dart`），均由 `Failed to load dynamic library 'quickjs_c_bridge.dll'` 引起；9 个 skip 为既有跳过项，详见 `p14j_fulltest_summary.txt`。

## 3. 构建

命令：`flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2577 --no-pub`

- `BUILD_EXIT=0`，Gradle `assembleRelease` 278.5s；
- APK：`build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`，`19,786,427` bytes，最后写入 `2026-12-29 02:10:43`；
- SHA-256：`3530f304e2b564756ce3f2711f8ecff6df69083399de3b733ea91b7f774f329c`；
- `aapt dump badging`：`com.m3catvod versionCode='4577' versionName='0.1.0'`；`minSdk 24`、`targetSdk 37`；
- 日志：`p14j_build_2577.log`、`p14j_build_2577.status.txt`；哈希记录：`p14j_apk_sha256.txt`。

P14-J 无代码变更，因此不产生源码提交；构建产物与完整 logcat 留在本机 `_p13`，仓库只归档日志摘要、哈希与截图/XML 证据。

## 4. Fold6 真机验收（build 2577）

采样时间：2026-12-29 02:13–02:17（设备本地时间）。设备状态记录：`p14j_2577_device_state.txt`。

| 维度 | 实测 |
|---|---|
| 内屏 | OPENED（`cmd device_state state 3`），1856×2160 px，420dpi，配置 `sw707dp w707dp h823dp`（707.0×822.9dp），纵向，ROTATION_0 |
| 外屏 | CLOSED（`cmd device_state state 0`，系统折叠态切换，非物理合盖），968×2376 px，420dpi，369×905dp（368.8×905.1dp），纵向，ROTATION_0 |
| Insets（内屏末尾） | statusBars `[0,0][1856,85]`（≈32.4dp）；navigationBars `[0,2121][1856,2160]`（≈14.9dp）；systemGestures 左右各 78px、底部 84px；IME `frame=[0,0][0,0] visible=false` |
| 系统设置 | `font_scale=1.0`，`accelerometer_rotation=1`，`user_rotation=0`，`mInputShown=false`；最终恢复 OPENED 并回主应用首页 |

### 4.1 内屏 smoke 流程

1. **首页**：启动 build 2577，首页正常加载；dock 节点 `点播源 / 发现 / 搜索 / 我的` 可点击。最终恢复截图 `p14j_2577_final_home.png`（封面已加载），初始化截图与 XML 存本机 `_p13`。
2. **搜索**：进入搜索页（历史/热词胶囊），点击历史词「暴雪2026」得到结果页；来源筛选 chip 在 UI 树中为单一语义节点，选中时 `selected=true` 与完整标签/条数同节点（如 `🅱哔哔合集┃弹幕，20 条结果`），证据 `p14j_2577_search.png`、`p14j_2577_search_results.png`、`p14j_2577_search_source_selected.png` 及对应 XML。
3. **详情与 B站条目**：打开 B站来源结果（「2026惊悚《暴雪》…」），详情页显示「播放 / 追剧 / 收藏 / 播出日历 / 查看集数」与来源线路；点击播放出现既有安全校验错误页「播放失败 媒体地址未通过安全校验（invalid url），已停止加载。」——这是该站条目流地址被现有校验拒绝的页面，不是闪退/布局异常；如实保留 `p14j_2577_detail.png`、`p14j_2577_player.png` 及 XML。
4. **可用直链源播放**：返回结果页选择「玩偶哥哥┃4K弹幕，1 条结果」来源 chip（`selected=true`，唯一结果「暴雪2026 · 已完结」）；打开详情并点「立即播放」。播放器显示视频帧，控制层可见返回、顶部菜单、±10 秒、暂停、锁定与选集；时间由 `00:20 / -1:28:21` 前进到 `00:39 / -1:28:01`（约 19 秒），确认实际解码播放而非静态占位。证据：`p14j_2577_detail_woyu.png/.xml`、`p14j_2577_player_woyu.png`、`p14j_2577_player_woyu_controls.png`、`p14j_2577_player_woyu_progress.png` 及对应 XML。
5. **发现**：加载后显示 Hero 主视觉、全部/电影/剧集筛选与「继续观看 8 部还在看」横向卡片；`p14j_2577_discover_loaded.png/.xml`。
6. **我的**：订阅源概览显示 `100% 优秀 连通率`（1 正常连通 / 0 异常不可用 / 0 尚未检测），库与偏好列表完整；`p14j_2577_mine.png/.xml`。
7. **外屏切换**：`cmd device_state state 0` 后外屏 968×2376 上发现页以底部 dock 布局显示，Hero 与继续观看正常；截图 `p14j_2577_outer.png/.xml`。恢复 `state 3` 后启动/返回主应用首页并确认封面加载。
8. **运行日志**：`p14j_2577_logcat.txt` 共 65,204 行（完整日志约 9.8MB 仅留本机）；`p14j_2577_logcat_summary.txt` 记录 `E/flutter=0`、`FATAL=0`、`RenderFlex/RenderBox overflow=0`。

## 5. 八维评分（沿用 P14 UI 评审口径）

**14/16**：自适应 1、无障碍 1，其余 6 项各 2，无 0 分项。P14-J 不新增界面改动，沿用 P14-G/H/I 的组件语义、状态与反馈、动效与一致性验收；本轮补齐了内/外屏真机 smoke 与播放/搜索/详情证据，但未做分屏、硬件键盘焦点与 TalkBack 逐项走查，故自适应与无障碍各保留 1 分。

## 6. 已知限制与未测项

- **全量测试**：34 个 JS 运行时失败由 Windows 缺 `quickjs_c_bridge.dll`（error code 126）导致，5 个 JS 测试文件无法在本机全绿；本轮没有跳过或改写测试来掩盖，P14-J 结论限定为聚焦回归 + 已知环境失败记录。
- **无障碍深入项**：TalkBack 逐项走查、硬件键盘焦点遍历、外屏/分屏 200% 字号未在 P14-J 真机执行；P14-I 已有内屏 200% 首页/搜索/结果/详情与 widget 测试覆盖。既有浮动 dock 在 200% 长热词场景可能遮住部分右侧内容（P9 保护范围外未改）。
- **播放样本**：B站来源条目因流地址未通过安全校验显示错误页；已用「玩偶哥哥」直链源验证播放/进度/控制层，但未覆盖所有站源、登录态、弹幕与热切换。
- **外屏切换方式**：通过 `cmd device_state state 0/3` 切换真实外屏面板，非物理合盖；外屏仅复核发现页布局，不替代 P14-G/H 的全矩阵。
- **原型与债务**：P14-H MaterialGlass 仍为 opt-in 开发原型，未进入生产播放器；P9/P10 的 25 项既有工作区文件保持未暂存、未提交。

## 7. 证据、保护与同步

- **基线**：`110b37b0f3f0de2be5bafcc227208c828ceaef23`（P14-I 同步提交）；工作区仅余既有 25 项 P9/P10 WIP。
- **P9 保护**：提交前复核 27 个保护文件为 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14j_precommit.txt`）；文档/证据推送后再次复核为 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14j_after_push.txt`）。
- **证据**：`docs/evidence/p14/` 下 P14-J 相关文件包括 28 个截图/XML、完整设备状态与日志摘要、回归/全量测试/analyze/构建日志与状态、APK 哈希、P9 校验、`p14j_evidence_manifest.txt`；完整 logcat 与 APK 不入库。初始 manifest 为 43 个文件（41 个 `p14j_*` + 1 个 P9 校验 + manifest 自身）；同步提交再纳入 `p14j_sync.txt` 与 `p9_protected_sha256_check_p14j_after_push.txt` 后为 45 个（43 个 `p14j_*` + 2 个 P9 校验）。
- **提交与推送**：P14-J 无源码提交；文档/证据提交 `3a212772db96f8fb66ea700d9dbf93311556687e`（`docs(p14-j): add final regression report and evidence`，46 个文件：3 个文档 + 43 个证据），已推送 `origin/main`（`110b37b..3a21277`）；推送后三方核对 HEAD=origin/main=git ls-remote=`3a212772db96f8fb66ea700d9dbf93311556687e`。随后以 `docs(p14-j): record sync verification` 记录同步、P9 复核与 manifest 更新，最终核对字段见 `p14j_sync.txt` 与主报告 §10。

## 8. MAZHA-P14 交付收尾

P14-A Guard/Spider 统一交互展示层、P14-B 上游源码与许可证审计、P14-C Discover、P14-D 详情、P14-E 搜索、P14-F 元数据与候选、P14-G Fold 内外屏自适应、P14-H MaterialGlass 原型、P14-I 共享控件语义/字号统一与 P14-J 最终回归均已交付并推送。未闭合债务：Windows `quickjs_c_bridge.dll` 环境下的 JS 全量测试、真机 TalkBack/硬件键盘/外屏 200% 深度无障碍走查，以及部分站源流地址验证与网络依赖；这些限制已在各阶段报告与本报告如实记录。

- 阶段报告链：`MAZHA_P14_UNIFIED_UI_LUMORA_MIGRATION.md`（总报告）、`MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md`、`MAZHA_P14C_DISCOVER_MIGRATION.md`、`MAZHA_P14D_DETAIL_MIGRATION.md`、`MAZHA_P14E_SEARCH_MIGRATION.md`、`MAZHA_P14F_METADATA_MIGRATION.md`、`MAZHA_P14G_ADAPTIVE_MIGRATION.md`、`MAZHA_P14H_MATERIAL_GLASS_PROTOTYPE.md`、`MAZHA_P14I_GLOBAL_UI_UNIFICATION.md`、本报告。
- 证据索引：`docs/evidence/p14/README.md`。
