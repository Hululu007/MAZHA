# P14 证据索引（P14-A / P14-B / P14-C / P14-D / P14-E / P14-F / P14-G / P14-H / P14-I / P14-J）

采集设备：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）。
采集日期：2026-12-28–2026-12-29（设备本地时间）。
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
| `p14c_2569_inner_top.png` / `.xml` | build 2569 内屏发现首屏：左侧搜索、全部/电影/剧集、Hero、继续观看；无 dock 遮挡 |
| `p14c_2569_inner_search_open.png` | 内屏就地搜索展开：搜索框聚焦、键盘弹出、左侧关闭 |
| `p14c_2569_inner_search_dune.png` / `.xml` | 内屏全部范围搜索 `dune`：12 条电影/剧集混合结果 |
| `p14c_2569_inner_candidates.png` / `.xml` | 内屏发现候选 4 列网格：标题、海报、年份与 TMDB 评分 |
| `p14c_before_inner_search_under_dock.png` | 修复前 build 2568：内屏右侧竖向 dock 遮挡范围条行尾搜索按钮 |
| `p14c_2569_outer_top.png` / `.xml` | build 2569 外屏 368.8dp 首屏：搜索左置、范围条位于 Hero 下且不被底部 dock 遮挡 |
| `p14c_2569_outer_search.png` / `.xml` | 外屏搜索 `dune` 的结果（12 条） |
| `p14c_before_outer_scope_overlap.png` / `.xml` | 修复前 build 2567：外屏底部 dock 与范围条重叠 |
| `p14c_2569_logcat.txt` | 2569 普通 release 真机日志：Flutter error 0、fatal/unhandled 0、Guard player skip 44、PROBE 349 |
| `p14c_build_2569.log` | 2569 arm64 release 构建日志（Gradle 302.1s，18.8MB） |
| `p14c_discover_tests.log` | P14-C 发现页测试 16/16（`00:03 +16: All tests passed!`） |
| `p14c_analyze_targeted.log` | discover_explorer + p14_discover_test 定向分析（No issues found!） |
| `p14c_final_format.log` | P14-C 六文件格式检查（0 changed） |
| `p14c_final_regression.log` | P14-C + 相关回归 43 条通过 |
| `p14c_final_analyze_full.log` | 全量 analyze 输出（366 条存量 info/warning，0 error） |
| `p9_protected_sha256_check_p14c.txt` | P14-C 交付前 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p14c_sync.txt` | P14-C 源码 `9eeb252` 与文档 `847a95c` 提交、推送、三方核对与 P9 27 文件复核记录 |
| `p14d_detail_loaded.png` / `.xml` | build 2570 内屏《沙丘》详情：4 个主操作、换源（166）与「片源与线路」区 |
| `p14d_source_sheet.png` / `.xml` | 点「换源（166）」来源选择面板 |
| `p14d_source_switched.png` / `.xml` | 切源后主按钮变「播放」、选集 1、线路 chips 出现 B站/相关 |
| `p14d_line_switched.png` / `.xml` | 切换「相关」线路后选中态与选集 40 |
| `p14d_outer_detail.png` / `.xml` | Fold6 外屏 368.8dp 详情布局完整显示 |
| `p14d_single_top.png` / `.xml` | 单站源多线路《寒夜怪谈》：仅线路 chips，不显示换源按钮 |
| `p14d_episode_sheet.png` / `.xml` | 「查看集数」打开的「全部集数」sheet（站源/线路标签与剧集） |
| `p14d_logcat.txt` | build 2570 真机日志：2221 行、Flutter error 0、fatal/unhandled 0 |
| `p14d_build_2570.log` / `p14d_build_2570.status.txt` | 2570 arm64 release 构建日志（Gradle 313.3s、18.8MB、BUILD_EXIT=0） |
| `p14d_detail_tests.log` | P14-D 详情测试 7/7（`00:02 +7: All tests passed!`） |
| `p14d_regression.log` | 详情相关回归 57/57 通过 |
| `p14d_adjacent_tests.log` | Expressive / SourceLineSummary 相邻测试 21/21 通过 |
| `p14d_analyze.log` / `p14d_analyze_full.log` | 定向 24 条/全量 366 条存量 issue，0 error |
| `p14d_format_new.log` | 新增文件格式检查（2 files 0 changed；旧文件保持原排版） |
| `p9_protected_sha256_check_p14d.txt` | P14-D 交付前 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p9_protected_sha256_check_p14d_after_push.txt` | P14-D 推送后 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p14d_sync.txt` | P14-D 源码 `5e782ec` 与文档 `974c6ab` 提交、推送、三方核对与 P9 复核记录 |
| `p14e_inner_search_idle.png` / `.xml` | build 2571 内屏搜索空闲页：输入框、最近搜索、本源热词；含既有来源历史 |
| `p14e_inner_search_loading.png` | 输入 `dune` 后 400ms 防抖触发的搜索中状态 |
| `p14e_inner_search_results.png` / `.xml` | 搜索中：筛选行、来源行、进度状态行与 5 列网格（键盘展开） |
| `p14e_inner_all_results.png` / `.xml` | 搜索完成后的全部结果：6 源有结果、筛选与来源计数、5 列网格 |
| `p14e_inner_movie_results.png` / `.xml` | 「电影」筛选空态「当前筛选下没有结果」与「清除筛选」按钮；实时命中缺少可识别 typeName |
| `p14e_inner_other_results.png` / `.xml` | 「其他」范围命中（20 条未知类型结果），清除筛选后的结果页 |
| `p14e_inner_source_ai.png` / `.xml` | 来源 AI剧 选中（selected=true）并按来源过滤，来源语义带结果数 |
| `p14e_inner_hot_results.png` / `.xml` | 热词「寒夜怪谈」搜索：范围保持「其他」，来源重置，17 源有结果 |
| `p14e_inner_submit.png` | 输入 `abcxyz` 并显式提交后的结果页（范围已清除筛选） |
| `p14e_inner_history_final.png` / `.xml` | 退出/重进并清空输入后，最近搜索首项为 `abcxyz` |
| `p14e_inner_detail_open.png` / `.xml` | 从过滤结果打开统一详情页（《怪谈设计师2》） |
| `p14e_inner_back_preserved.png` / `.xml` | 详情返回后保留查询「寒夜怪谈」、范围与 AI剧 来源选中态 |
| `p14e_outer_results.png` / `.xml` | 外屏 368.8×905.1dp：筛选 chips、来源横条、3 列结果；选中来源 chip 在视口外 |
| `p14e_outer_all.png` / `.xml` | 外屏隐藏键盘后的全部结果，6 个范围 chips 与来源行可见 |
| `p14e_outer_source.png` / `.xml` | 外屏切换哔哔合集来源后 selected=true、20 条结果 3 列布局 |
| `p14e_outer_empty.png` / `.xml` | 外屏「电影」筛选空态与清除动作 |
| `p14e_outer_cleared.png` | 外屏清除筛选后恢复结果 |
| `p14e_inner_restored.png` / `.xml` | `cmd device_state state 3` 回内屏后查询与页面状态保留 |
| `p14e_logcat.txt` | build 2571 真机日志 1870 行：11 条 engine frame-time clamping 告警、框架错误/溢出/FATAL 0、PROBE 367 |
| `p14e_build_2571.log` / `p14e_build_2571.status.txt` | 2571 arm64 release 构建（Gradle 278.3s、18.9MB、BUILD_EXIT=0） |
| `p14e_test_final.log` | P14-E 搜索测试 7/7（`00:04 +7: All tests passed!`） |
| `p14e_regression1.log` | 搜索与相关回归 81/81 通过 |
| `p14e_analyze_targeted.log` / `p14e_analyze_full.log` | 定向 1 条既有 info/0 error；全量 366 条存量 info/warning、0 error |
| `p9_protected_sha256_check_p14e.txt` | P14-E 交付前 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p9_protected_sha256_check_p14e_after_push.txt` | P14-E 推送后 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p14e_sync.txt` | P14-E 源码 `20f0cc3` 与文档 `a4747d6` 提交、推送、三方核对与 P9 复核记录 |
| `p14f_home.png` / `.xml` | build 2572 内屏冷启动首页与右侧 dock，当前点播源「玩偶哥哥┃4K弹幕」 |
| `p14f_discover_footer_back.png` / `.xml` | 发现页「电影」范围、US 地区候选列表页脚：4 列网格与「加载更多」按钮 |
| `p14f_loadmore_loading.png` | 点击「加载更多」后页脚加载中状态（正在加载更多…） |
| `p14f_loadmore_loaded.png` / `.xml` | 第 2 页加载完成：新卡片追加、旧卡片保留，无重复 |
| `p14f_loadmore_footer2_back.png` / `.xml` | 第 2 页之后仍显示「加载更多」，分页状态保持 |
| `p14f_mine.png` / `.xml` | 我的页语言/地区两行，初始地区「跟随语言」 |
| `p14f_region_menu.png` / `.xml` | 我的页地区选择菜单（跟随语言与各国家/地区） |
| `p14f_region_us.png` / `.xml` | 地区切换为「美国 (US)」 |
| `p14f_language_menu.png` / `.xml` | 语言选择菜单（English 选项） |
| `p14f_mine_en.png` / `.xml` | English + United States (US) 我的页 |
| `p14f_discover_en_candidates2.png` / `.xml` | 语言/地区切换后的英文发现候选，显示 Load more / Popular movies 等模块 |
| `p14f_mine_restored3.png` / `.xml` | 语言/地区恢复为中文（简体）+ 跟随语言 |
| `p14f_outer_discover.png` / `.xml` | Fold6 外屏 368.8×905.1dp 发现候选 3 列与「加载更多」 |
| `p14f_outer_loadmore_loaded.png` / `.xml` | 外屏加载更多后追加新卡片，旧卡片保留 |
| `p14f_outer_mine.png` / `.xml` | 外屏我的页语言/地区行可见，未被底部 dock 遮挡 |
| `p14f_final_inner.png` | 验收结束恢复内屏（1856×2160）后的页面 |
| `p14f_test2.log` / `p14f_test3.log` | P14-F metadata/候选测试 18/18、地区设置测试 1/1 |
| `p14f_test4.log` | 地区文案迁移后的 P14-F + l10n + 发现页组合 62/62 |
| `p14f_regression1.log` | 相关回归 157 通过 / 5 跳过（缺本机 8899 fixture，无失败） |
| `p14f_analyze_targeted_final.log` / `p14f_analyze_full.log` | 定向 23 条既有 issue / 全量 366 条存量 issue，均 0 error |
| `p14f_format_final.log` | 新增 5 个 P14-F 文件格式检查：0 changed |
| `p14f_build_2572.log` / `p14f_build_2572.status.txt` | 2572 arm64 release 构建：Gradle 287.6s、19,782,611 bytes、BUILD_EXIT=0 |
| `p14f_logcat_summary.txt` | build 2572 真机日志摘要：117,679 行、E/flutter 0、框架/溢出/FATAL 0（完整日志留在本地 `_p13`） |
| `p9_protected_sha256_check_p14f.txt` | P14-F 提交前 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p14f_evidence_manifest.txt` | P14-F 证据文件大小清单 |
| `p9_protected_sha256_check_p14f_after_push.txt` | P14-F 推送后 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p14f_sync.txt` | P14-F 源码 `f54f697` 与文档 `e1be3c4` 提交、推送、三方核对与 P9 复核记录 |
| `p9_protected_sha256_check_p14g_precommit.txt` | P14-G 提交前 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p9_protected_sha256_check_p14g_after_source_push.txt` | P14-G 源码推送后 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p14g_2574_current.png` | build 2574 内屏展开首页（707.0×822.9dp）与右侧 dock |
| `p14g_2574_portrait_kb_after_rotate.png` / `.xml` | 内屏竖屏、横屏往返后的紧凑 Search：查询/焦点/键盘保持，内容抬到 IME 上方 |
| `p14g_2574_landscape_results_kb.png` / `.xml` | 内屏横屏 Search + 键盘 compact 结果加载态（21/32） |
| `p14g_2574_landscape_movie_empty.png` / `.xml` | 内屏横屏 + 键盘，电影范围空筛选标题位于键盘上方 |
| `p14g_2574_landscape_movie_empty_scrolled.png` / `.xml` | 拖动收起键盘后完整空态说明与「清除筛选」 |
| `p14g_2574_landscape_cleared.png` / `.xml` | 清除筛选后恢复搜索结果（紧凑状态保持） |
| `p14g_2574_menu_portrait.png`、`p14g_2574_menu_landscape.png` / `.xml` | 我的页地区 ChoiceMenu 在竖→横旋转后保持打开并跟随新锚点 |
| `p14g_2574_outer_land_discover2.png` / `.xml` | 外屏横屏 905.1×368.8dp Discover：短高度 Hero（约 228.7dp）与范围条首屏可见 |
| `p14g_2574_outer_land_search_idle.png`、`p14g_2574_outer_land_search_kb.png` / `.xml`、`p14g_2574_outer_land_search_after_drag.png` | 外屏横屏 Search：紧凑空闲、键盘弹起与拖动收键盘 |
| `p14g_2574_outer_portrait_home.png`、`p14g_2574_outer_portrait_discover.png` / `.xml` | 外屏竖屏 368.8×905.1dp 首页与 Discover |
| `p14g_2574_outer_test.png` | 外屏横屏我的页与底部 dock 关系 |
| `p14g_test7.log`、`p14g_regression2.log` | P14-G 新增测试 12/12、相关回归 194/194 |
| `p14g_analyze_targeted3.log`、`p14g_analyze_full_final.log` | 定向 2 条既有 info/0 error；全量 367 条存量 issue（80 warning、287 info）/0 error |
| `p14g_build_2574.log` / `p14g_build_2574.status.txt` | build 2574 arm64 release：Gradle 215.2s、19,784,079 bytes、versionCode 4574、BUILD_EXIT=0 |
| `p14g_2574_logcat_summary.txt` | build 2574 真机日志摘要：116,107 行、E/flutter 0、框架/溢出/FATAL 0（完整日志留在本地 `_p13`） |
| `p14g_evidence_manifest.txt` | P14-G 证据文件大小清单 |
| `p9_protected_sha256_check_p14g_after_push.txt` | P14-G 文档推送后 P9 27 文件 SHA-256 复核（27 MATCH / 0 DIFF） |
| `p14g_sync.txt` | P14-G 源码 `6135253` 与文档 `ce2b9c7` 提交、推送、三方核对与 P9 复核记录 |

| `p14h_final2_inner_vivid_standard.png` / `p14h_final2_inner.xml` | P14-H final2 原型：内屏竖屏 707.0×822.9dp、高饱和/标准/播放；5 个操作同排、48–56dp 命中区与语义 |
| `p14h_final2_bright_standard_player.png`、`p14h_final2_bright_ultra_player.png`、`p14h_final2_bright_solid_player.png` | 亮场播放：标准/高质量 tinted 顶底玻璃；实色回退为不透明 `SurfaceLevel.block` |
| `p14h_final2_bright_standard_list.png` / `p14h_final2_list.xml` | 亮场列表模式：24 条可滚动内容，仅顶/底 2 块玻璃，列表项不叠玻璃 |
| `p14h_final2_review_sheet.png` | 评审面板：玻璃档位、场景、内容形态、减少动效与关闭 |
| `p14h_final2_inner_landscape.png` | 内屏横屏 822.9×707.0dp |
| `p14h_final2_outer_portrait.png` / `.xml` | 外屏竖屏 368.8×905.1dp |
| `p14h_final2_outer_landscape.png` / `.xml` | 外屏横屏 905.1×368.8dp：顶/底栏不重叠、5 控件同排；修复前双行底栏约 210dp 的对照 |
| `p14h_final_bright_reduced_motion_player.png` / `p14h_final_reduced_motion.xml` | 候选 tinted 构建（final2 单行控件修复前）：面板减少动效开启、顶栏副标题出现「· 减少动效」；final2 逻辑由 widget 测试覆盖 |
| `p14h_frames_standard.txt` / `.csv`、`p14h_frames_ultra.txt` / `.csv`、`p14h_frames_solid.txt` / `.csv` | 内屏 120Hz 合成场景 SurfaceFlinger 帧间隔采样（standard/ultra/solid，每档约 5.9s） |
| `p14h_measure.ps1` | 帧间隔采样脚本（去重 actualPresentTime、过滤待呈现哨兵并输出 CSV/摘要） |
| `p14h_test6.log` | P14-H 原型测试 10/10 |
| `p14h_regression_final.log` / `p14h_regression_final.status.txt` | P14-H + P14-G + 玻璃捕获 + p5 搜索/发现回归 61/61、exit 0（最终最小测试 diff 后重跑） |
| `p14h_analyze3.log`、`p14h_analyze_full_final.log` / `.status.txt` | 定向 4 文件 No issues；全量 367 条既有 warning/info、0 error |
| `p14h_build_proto_final2.log` / `p14h_build_proto_final2.status.txt` | 独立入口 build 2575 final2：Gradle 81.5s、16,234,819 bytes、BUILD_EXIT=0 |
| `p14h_proto_apk_sha256.txt` | 原型 APK SHA-256（`000acb73…d78db3f`，APK 本体留本地 `_p13`） |
| `p14h_logcat_summary.txt` | 原型运行日志摘要：43,625 行、Flutter error/FATAL/overflow/exception 均 0（完整日志留本地） |
| `p14h_device_state.txt`、`p14h_device_state_final.txt` | 原型验收后/主应用恢复后的 OPENED、1856×2160/420dpi、旋转设置与键盘状态记录 |
| `p14h_prod_restore_build_2575.log` / `.status.txt`、`p14h_restored_main_home.png` | 恢复普通主入口：2574 因 versionCode 降级被拒，2575 构建并安装成功、首页截图确认 |
| `p9_protected_sha256_check_p14h_precommit.txt`、`p9_protected_sha256_check_p14h_after_source_push.txt`、`p9_protected_sha256_check_p14h_after_push.txt` | P14-H 提交前/源码推送后/文档推送后 P9 27 文件 `27 MATCH / 0 DIFF` |
| `p14h_sync.txt` | P14-H 源码 `bd7aa26` 与文档 `940fd01` 提交、推送、三方核对与 P9 复核记录 |
| `p14h_evidence_manifest.txt` | P14-H 证据文件大小清单（38 个 `p14h_*` 文件） |
| `p14i_2576_search.png` / `.xml` | P14-I build 2576 内屏 100% 字号搜索页：历史/热词胶囊 |
| `p14i_2576_search_results.png` / `.xml` | 搜索「暴雪2026」结果页：范围/来源筛选，来源 chip 单节点语义 |
| `p14i_2576_search_source_selected.png` / `.xml` | 选中来源 chip 后 selected=true 且标签/结果数同节点 |
| `p14i_2576_detail.png` / `.xml` | 普通结果详情页：按钮语义「返回/分享/搜索片源/追剧/收藏/播出日历/查看集数」 |
| `p14i_2576_font200_home2.png` / `.xml` | 系统 font_scale=2.0 首页：分类/按钮文字完整、无溢出（首张含 launcher 弹窗的截图未入库） |
| `p14i_2576_font200_search.png` / `.xml` | 200% 字号搜索页：历史/热词 capsule 增高、无裁切 |
| `p14i_2576_font200_results.png` / `.xml` | 200% 字号结果页：范围/来源 chip 增高，来源语义仍为「来源，N 条结果」 |
| `p14i_2576_font200_detail.png` / `.xml` | 200% 字号详情页：标题/简介换行，操作仍约 48dp |
| `p14i_2576_final_home.png` | 验收后恢复 font_scale=1.0 并回首页 |
| `p14i_2576_logcat_summary.txt`、`p14i_2576_device_state.txt` | 真机日志摘要（70,012 行、E/flutter 0、FATAL/溢出 0）与最终设备状态 |
| `p14i_test4.log`、`p14i_guards_fix1.log` | P14-I 新增测试 11/11、守卫修复 6 文件 72/72 |
| `p14i_regression3.log` / `p14i_regression3.status.txt` | 聚焦回归 22 文件 298/298、REG_EXIT=0 |
| `p14i_analyze3.log`、`p14i_analyze_full.log` / `.status.txt` | 定向 6 项 No issues；全量 367 条存量 warning/info、0 error |
| `p14i_build_2576.log` / `.status.txt`、`p14i_apk_sha256.txt` | build 2576 arm64 release：Gradle 386.9s、19,786,427 bytes、versionCode 4576、SHA-256 `71fd6a7f…0f1e75` |
| `p14i_fulltest_final.log` / `.status.txt`、`p14i_fulltest_summary.txt` | 全量测试 `+3140 ~9 -34`；34 个失败全为 Windows 缺 `quickjs_c_bridge.dll` 的 5 个 JS 运行时测试文件；摘要同时列明 P14-I/回归/守卫通过数 |
| `p9_protected_sha256_check_p14i_precommit.txt`、`p9_protected_sha256_check_p14i_after_source_push.txt`、`p9_protected_sha256_check_p14i_after_push.txt` | P14-I 提交前 / 源码推送后 / 文档证据推送后 P9 27 文件 `27 MATCH / 0 DIFF` |
| `p14i_evidence_manifest.txt` | P14-I 相关证据文件大小清单（37 个文件：34 个 `p14i_*` 含 sync/manifest + 3 个 P9 校验） |
| `p14i_sync.txt` | 文档/证据提交 `6a185cd`、两段推送区间、推送后三方核对与 P9 27 文件复核记录 |
| `p14j_2577_search.png` / `.xml`、`p14j_2577_search_results.png` / `.xml` | P14-J build 2577 搜索历史/结果页：100% 字号、来源筛选单节点语义 |
| `p14j_2577_search_source_selected.png` / `.xml`、`p14j_2577_search_woyu_selected.png` / `.xml` | 来源筛选选中态：标签/条数与 `selected=true` 位于同一语义节点；玩偶哥哥唯一结果 |
| `p14j_2577_detail.png` / `.xml`、`p14j_2577_detail_woyu.png` / `.xml` | B站来源条目详情与玩偶哥哥直链源详情（播放/追剧/收藏/播出日历/查看集数） |
| `p14j_2577_player.png` / `.xml` | B站条目播放：既有安全校验错误页「媒体地址未通过安全校验（invalid url）」如实留存 |
| `p14j_2577_player_woyu.png` / `.xml`、`p14j_2577_player_woyu_controls.png` / `.xml`、`p14j_2577_player_woyu_progress.png` / `.xml` | 玩偶哥哥直链源播放器帧、控制层（00:20 / -1:28:21）与进度 00:39 / -1:28:01 |
| `p14j_2577_discover_loaded.png` / `.xml`、`p14j_2577_mine.png` / `.xml` | 发现页 Hero/筛选/继续观看；我的页订阅源 100% 与设置列表 |
| `p14j_2577_outer.png` / `.xml` | 设备折叠态外屏 968×2376（368.8×905.1dp）发现页底部 dock 布局 |
| `p14j_2577_final_home.png` / `.xml` | 恢复内屏 OPENED、默认字号与主应用首页（封面已加载） |
| `p14j_2577_logcat_summary.txt`、`p14j_2577_device_state.txt` | 真机日志摘要（65,204 行，E/flutter 0、FATAL 0、overflow 0）与设备状态/insets/采样时间（完整 logcat 约 9.8MB 仅留本机） |
| `p14j_regression_core_final.log` / `.status.txt` | 最终聚焦回归 58 文件 636/636、REG_EXIT=0（P14 11 + P13 8 + P9 18 + 普通源 15 + 守卫 6） |
| `p14j_fulltest.log` / `.status.txt`、`p14j_fulltest_summary.txt` | 全量测试 `+3140 ~9 -34`；34 个失败全为 Windows 缺 `quickjs_c_bridge.dll` 的 5 个 JS 运行时测试文件；9 个既有跳过 |
| `p14j_analyze_lib.log` / `.status.txt`、`p14j_analyze_lib_summary.txt` | 全量 `flutter analyze lib --no-pub`：367 issues（80 warnings、287 info、0 errors） |
| `p14j_build_2577.log` / `.status.txt`、`p14j_apk_sha256.txt` | build 2577 arm64 release：Gradle 278.5s、19,786,427 bytes、versionCode 4577、SHA-256 `3530f304…74f329c` |
| `p9_protected_sha256_check_p14j_precommit.txt`、`p9_protected_sha256_check_p14j_after_push.txt` | P14-J 提交前与文档/证据推送后 P9 27 文件 `27 MATCH / 0 DIFF` |
| `p14j_evidence_manifest.txt` | P14-J 证据文件大小清单（45 个文件：43 个 `p14j_*` 含 sync/manifest + 2 个 P9 校验） |
| `p14j_sync.txt` | 文档/证据提交 `3a21277`、推送 `110b37b..3a21277`、推送后三方核对与 P9 27 文件复核记录 |

P14-A 细节见 `../../migration/MAZHA_P14_UNIFIED_UI_LUMORA_MIGRATION.md`，P14-B 审计见 `../../migration/MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md`，P14-C 迁移见 `../../migration/MAZHA_P14C_DISCOVER_MIGRATION.md`，P14-D 迁移见 `../../migration/MAZHA_P14D_DETAIL_MIGRATION.md`，P14-E 迁移见 `../../migration/MAZHA_P14E_SEARCH_MIGRATION.md`，P14-F 迁移见 `../../migration/MAZHA_P14F_METADATA_MIGRATION.md`，P14-G 迁移见 `../../migration/MAZHA_P14G_ADAPTIVE_MIGRATION.md`，P14-H 迁移见 `../../migration/MAZHA_P14H_MATERIAL_GLASS_PROTOTYPE.md`，P14-I 迁移见 `../../migration/MAZHA_P14I_GLOBAL_UI_UNIFICATION.md`，P14-J 报告见 `../../migration/MAZHA_P14J_FINAL_REGRESSION.md`。
