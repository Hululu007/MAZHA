# MAZHA-P14-I 全局共享控件语义与字号自适应统一报告

- 日期：2026-12-29
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 阶段基线：P14-H 最终同步提交 `3adbff0ea90361ff748b8529254a7e77e396d92a`
- 源码提交：`a9cdc28e7806c764162ec2123cd68b1b4c87b5f8` — `feat(p14-i): unify shared expressive semantics and text scaling`
- 文档/证据提交：`6a185cdf6511417e71e3a0ff242f0f0dab66185c` — `docs(p14-i): add global UI unification report and evidence`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`）
- 普通主入口验收构建：`versionCode 4576`（`--build-number 2576`，arm64-v8a release）
- 证据目录：`docs/evidence/p14/`（索引见 `docs/evidence/p14/README.md`）

## 1. 结论

**P14-I：PASS（限定在共享 Expressive 控件的语义、字号与焦点统一，以及与 P14-H 原型/守卫清理；11 条新增测试、22 文件/298 条回归、全量静态分析 0 error、Fold6 100% 与系统 200% 字号真机通过。全量测试还有 34 个 JS 运行时用例因 Windows 缺少 `quickjs_c_bridge.dll` 失败，与本次 Dart UI 改动无关但如实保留记录；真机 TalkBack、硬件键盘焦点与 34 个 JS 失败未补齐，见第 8 节）。**

| 验收项 | 结论 | 依据摘要 |
|---|---|---|
| 共享按钮单一语义 | PASS | `ExpressiveButton` 与旧 `ExpressiveIconButton` 最外层只保留一个 `Semantics` 节点（label/enabled/onTap/selected）；视觉层、tooltip 重复节点被排除；加载态 label 追加「，进行中」 |
| Chip/状态展示语义 | PASS | `ExpressiveChip` 的 label/count/loading/selected 合并在唯一节点；`status` 为只读展示节点；输入型 chip 的「移除」保留独立按钮；`ExpressiveChipGroup` 仍为显式子节点容器 |
| 相连按钮组 | PASS | 每段独立 `Semantics`（button/selected/label/onTap）；`IntrinsicHeight` 行高配合最小高度，200% 字号可增高；减少动效时选中指示器直接跳位 |
| 键盘焦点 | PASS（widget） | `MotionPressable` opt-in `includeSemantics`；`FocusableActionDetector` 将 Enter/Space/NumpadEnter 映射为 `ActivateIntent`；Tab 聚焦显示焦点环；`Icons` 语义由外层承载。未做真机硬件键盘/开关控制 |
| 200% 字号 | PASS（限定） | `textScale > 1.3` 时按钮/标签/状态丸/连接组最多 2 行，固定高度改为最小高度 + 垂直内边距，48dp 命中目标保持；widget 覆盖 5 个视口 × 200%；Fold6 内屏系统 `font_scale=2.0` 实测首页/搜索/结果/详情无溢出 |
| 对比度 | PASS | 明暗主题下共享按钮、标签、状态丸文字对比度测试均 ≥4.5:1 |
| 减少动效 | PASS | 相连组选中指示器在减少动效下 `Duration.zero`；P14-H 原型改走 `ExpressiveSpringProfile.reduceMotionOf(context)`，不再绕开统一入口 |
| 守卫清理 | PASS | P14-H 原型 `showModalBottomSheet` 改 `showExpressiveSheet`，`material_glass_page.dart` 与 `site_interaction_host.dart` 改 `reduceMotionOf`；相关守卫测试 72/72 通过 |
| 自动化与静态分析 | PASS（限定） | P14-I 测试 11/11；聚焦回归 22 文件 298/298；定向 analyze 6 项 No issues；全量 analyze 367 条存量 info/warning、0 error；全量测试 34 个 JS 运行时失败见第 5 节 |
| 真机与日志 | PASS | build 2576 安装成功（versionCode 4576）；Fold6 100% 与 200% 字号验证；logcat 70,012 行，E/flutter=0、FATAL=0、溢出 0 |
| P9 保护 | PASS | 提交前与源码推送后均 27 MATCH / 0 DIFF；未暂存/提交任何 P9/P10 WIP |

## 2. 阶段目标与实现边界

依据 `M3CatVod/docs/migration/MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md:220`（全局 UI 组件/动效/无障碍统一）、P14-B 报告对共享组件的遗留记录以及 P14-A/D/E/F/G 报告中标注的无障碍问题：

1. `ExpressiveButton` 在外层 `Semantics` 与内部 `MotionPressable` 重复语义，读屏可能重复朗读；
2. `ExpressiveChip` 的选中/按钮语义在父节点、标签在子节点，`ExpressiveChipGroup` 又添加容器边界，读屏难以一次获得“标签 + 选中/禁用/加载”；
3. 共享按钮/标签使用固定高度与单行文本，在 200% 字号下可能裁切或重叠；
4. 共享组件缺少键盘焦点环与 Enter/Space 激活；
5. P14-H 原型与站点交互宿主仍直接调用 `showModalBottomSheet` / `MediaQuery.reduceMotion`，被仓库守卫测试记录为遗留项。

本阶段边界：修改 3 个共享 Expressive 组件文件、2 处守卫清理文件，新增 `test/p14_i_global_ui_test.dart`；更新 `docs/design-system/MAZHA_M3_ADAPTATION.md`（D-18）与 P14-H 报告中两处 P14-I 起改走统一入口的说明。不新增颜色/形状/间距 token，不升级依赖，不修改 `lib/ui/player/**`、`lib/main.dart`、`pubspec.yaml` 或任何 P9/P10 工作区文件；不引入机型/固定 dp 分支。

## 3. 实现

### 3.1 `MotionPressable`（`lib/ui/expressive/expressive_motion.dart`）

- 新增 `includeSemantics`（默认 `true`）opt-in：当为 `true` 时，最外层 `Semantics` 提供单一容器节点，承载 `button`、`enabled`、`label`、`onTap`、`onLongPress`；内部 `GestureDetector` 使用 `excludeFromSemantics: true`，当标签存在时 `semanticChild` 再用 `ExcludeSemantics` 排除重复节点。
- 当 `includeSemantics: false` 时，组件返回可聚焦的命中区，由外层调用方（`ExpressiveButton`、`ExpressiveChip`、`ExpressiveConnectedGroup`）拥有唯一语义节点。
- 新增 `FocusableActionDetector`：`enabled` 跟随可交互状态；快捷键将 Enter、Space、NumpadEnter 映射到 `ActivateIntent`，只在 `_interactive` 时调用 `onTap`。
- 焦点环：`onShowFocusHighlight` 更新 `_focused`；前景 `ShapeDecoration(RoundedSuperellipseBorder(radius: target, side: primary + strokeBold))`，key `ValueKey<String>('motion-pressable-focus-ring')`。
- 48dp 命中目标仍由内部 `ConstrainedBox(minWidth/minHeight: minTapTarget) + Align(widthFactor:1, heightFactor:1)` 保证，视觉尺寸可小于 48dp 但不缩小命中区；按压形变、hover overlay 与触觉语义保留。

### 3.2 `ExpressiveButton` 与旧 `ExpressiveIconButton`（`lib/ui/expressive/expressive_buttons.dart`）

- `ExpressiveButton`：
  - 外层 `Semantics(container: true, button: true, enabled: semanticsEnabled, label: loading ? '$label，进行中' : label, onTap: actionEnabled ? onPressed : null)`；内部 `MotionPressable(includeSemantics: false)`，视觉内容 `ExcludeSemantics`，内层 `semanticLabel: null`，消除父子重复语义。
  - `MediaQuery.textScalerOf(context).scale(1) > 1.3` 视为大字号：`label` 最多 2 行，否则 1 行；`AnimatedContainer` 使用 `constraints: BoxConstraints(minHeight: height)` + 垂直 `space1` 内边距替代固定高度；外层 48dp 命中区不变，正文与图标省略规则保留。
  - `enabled` 只在 `onPressed != null && !loading` 时为 true；加载时保留视觉主色但语义/回调不可用，标签明确「进行中」。
- 旧 `ExpressiveIconButton`：外层 `Semantics(container:true, button:true, enabled, selected, label: tooltip, onTap)`；`MotionPressable(includeSemantics:false)`；有 tooltip 时只排除视觉子树的语义，避免 tooltip 与外层标签生成两个节点。
- 其余现代图标按钮 `expressive_icon_button.dart` 保持既有单一语义实现，不重复改写。

### 3.3 `ExpressiveConnectedGroup`（`lib/ui/expressive/expressive_buttons.dart`）

- 移除 `StackFit.passthrough` 下无界高度导致 `Row(crossAxisAlignment: stretch)` 无限高的风险：`Stack(alignment: center)` + 非定位子节点 `IntrinsicHeight(Row(crossAxisAlignment: stretch))`，选中指示器仍为 `AnimatedPositioned(top:0,bottom:0,width:segWidth)`。
- 组高度 `minimumHeight = max(height, ExpressiveTokens.minTapTarget)`；每段 `ConstrainedBox(minHeight: minimumHeight)` + `Semantics(container:true, button:true, selected, label, onTap)` + `ExcludeSemantics(GestureDetector(excludeFromSemantics:true))`；大字号时文本最多 2 行，否则 1 行。
- `reduceMotion` 时 `AnimatedPositioned.duration = Duration.zero`，避免跨段过渡运动；选中切换通过 `_select` 统一 haptic 与回调。

### 3.4 `ExpressiveChip` / `ExpressiveStatusPill` / `ExpressiveChipGroup`（`lib/ui/expressive/expressive_chips.dart`）

- `_effectiveSemanticLabel`：`semanticLabel ?? (count != null ? '$label，$count' : label)`，加载时追加「，进行中」，确保标签、数量、加载状态一次读出。
- 视觉内容（loading、icon、文本、count）统一 `ExcludeSemantics`；文本/数量合并在外层节点 label；`selected` 只在 `role.selectable` 时输出；`button` 与 `enabled` 根据 `onTap`/禁用/加载决定；`onTap` 在不可用时为 null。
- `status` 角色返回只读展示节点：`Semantics(container:true, label:_effectiveSemanticLabel, readOnly:true, child: ConstrainedBox(minHeight:48) > Align > ExcludeSemantics(body))`，无手势层与触觉，不计为按钮。
- 输入型 chip 的移除区域：`canRemove = role == input && onRemove != null`；保留独立 `Semantics(button:true, enabled, label:'移除', onTap)`，父节点 `explicitChildNodes: canRemove`；内部 `GestureDetector(excludeFromSemantics:true)`；加载/禁用时不触发移除。
- 高度：`AnimatedContainer` 由固定高度改为 `constraints: BoxConstraints(minHeight: height) + EdgeInsets.symmetric(horizontal, vertical: space1)`；`textScale > 1.3` 时最多 2 行；状态丸视觉最小高度仍 48dp。
- `ExpressiveChipGroup` 保留 `Semantics(container:true, explicitChildNodes:true)`；各子 chip 语义仍由 chip 自己拥有，选中态与标签在同一节点；新增测试断言 selected 随选择移动到新选项。
- `ExpressiveStatusPill` 同样改为只读单节点 + 最小高度 + 大字号两行，计数文本不单独暴露。

### 3.5 守卫清理（`lib/dev/material_glass/material_glass_page.dart`、`lib/ui/interaction/site_interaction_host.dart`）

- P14-H 原型：`MediaQuery.maybeDisableAnimationsOf(context)` → `ExpressiveSpringProfile.reduceMotionOf(context)`；`showModalBottomSheet` → `showExpressiveSheet(context: context, isScrollControlled: true, maxHeightFactor: 0.82, backgroundColor: SurfaceLevel.block.colorOf(pageScheme), builder: ...)`；sheet 的拖拽把手与形状由统一入口提供。
- `site_interaction_host.dart`：站点交互面板的 `MediaQuery.disableAnimationsOf` → `ExpressiveSpringProfile.reduceMotionOf(navigator.context)`，使站点 Guard 面板与全局减少动效一致。
- 清理后 `p3_2_spring_usage_guard_test.dart`、`p9_bunpod_convergence_test.dart`、`p9_legacy_scan_test.dart`、`p3_5_guard_self_test.dart` 通过；不新增守卫豁免。

## 4. 交互与状态

| 状态 | 行为与语义 | 验证 |
|---|---|---|
| 默认按钮 | label/enabled/onTap 同一节点；视觉得到 48dp 最小命中区 | 新增测试 1；share 按钮真机语义 |
| 加载按钮 | label「…，进行中」；`enabled=false`、无 tap action、无回调；视觉仍可见主色 | 新增测试 1；既有 p4_6 A4/A5 回归通过 |
| 禁用按钮/标签 | 语义 enabled=false、无 tap action；不显示按压/焦点反馩 | 新增测试 1/3/4；既有测试通过 |
| 选中 chip/连接组 | selected 与 label 同节点；切换后 selected 只移动到新选项 | 新增测试 3/5/6；结果页来源 chip 真机语义 `selected=true` |
| 可移除 chip | 父节点拥有 label/selected；「移除」为独立子按钮；点移除只触发 `onRemove` | 新增测试 4 |
| 状态丸/只读 chip | `readOnly:true`、无 button、无手势/触觉 | 新增测试 3；既有 chip 状态测试 |
| 键盘焦点 | Tab 聚焦出现焦点环；Enter/Space 触发；禁用/加载不触发 | 新增测试 7（widget）；真机硬件键盘未测 |
| 200% 字号 | 按钮/标签/状态丸最多 2 行，连接组由 IntrinsicHeight 增高；不缩小 48dp 命中目标 | 新增测试 8（5 视口 × 200%）；真机系统 `font_scale=2.0` 页面无溢出 |
| 减少动效 | 连接组选中指示器零时长跳位；原型/站点交互宿主通过统一入口读取 | 新增测试 9；守卫测试 |

## 5. 自动化与静态分析

- 新增测试：`flutter test test\p14_i_global_ui_test.dart --no-pub` → `+11: All tests passed!`（`_p13\p14i_test4.log`，`TEST_EXIT=0`）。
- 守卫修复后 6 文件测试：72/72 通过（`_p13\p14i_guards_fix1.log`）。
- 聚焦回归（22 文件，含 P14-I 11、P14-H 10、P14-G 12、P14-D/E/F/A、Guards、Expressive 系统/芯片/弹簧守卫、p3/p4/p9 相关）→ `+298: All tests passed!`（`_p13\p14i_regression3.log` / `p14i_regression3.status.txt`，`REG_EXIT=0`）。
- 定向 analyze（3 个 Expressive 组件 + 2 处守卫清理 + 新测试，共 6 项）→ `No issues found!`（`_p13\p14i_analyze3.log`，`ANALYZE_EXIT=0`）。
- 全量 analyze：`flutter analyze lib test\p14_i_global_ui_test.dart --no-pub` → `367 issues found`（80 warning、287 info、0 error；均为存量 warning/info；exit 1 由 warning/info 导致，`_p13\p14i_analyze_full.log`）。
- 全量测试（最终）：`flutter test --no-pub` → `+3140 ~9 -34: Some tests failed.`（`_p13\p14i_fulltest_final.log` / `p14i_fulltest_final.status.txt`，`FULLTEST_EXIT=1`）。34 个失败集中在 5 个 JS 运行时测试文件（`p11_core_p2_transport_test.dart`、`p4_host_dsl_test.dart`、`p4_js_category_filters_test.dart`、`p4_js_http_replay_test.dart`、`p4_js_site_client_test.dart`），共同报错：
  `Invalid argument(s): Failed to load dynamic library 'quickjs_c_bridge.dll': The specified module could not be found. (error code: 126)`。
  这是本机 Windows 环境缺少 native JS 引擎 DLL 导致的运行时加载失败，与 P14-I 修改的 Dart 共享控件文件无交集；守卫测试、Expressive 测试与 P14-I 测试全部通过。未通过 `flutter test` 全绿，不将其宣称为全量通过；摘要见 `docs/evidence/p14/p14i_fulltest_summary.txt`。
- 格式与 diff：对 5 个源文件与 1 个新测试执行 `dart format`（0 changed），并对修改文件执行 `git diff --check`，无格式/空白错误；文档手工校对；P9 保护文件未改。
- P9 保护：提交前 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14i_precommit.txt`）；源码推送后 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14i_after_source_push.txt`）；文档/证据推送后 `27 MATCH / 0 DIFF`（`p9_protected_sha256_check_p14i_after_push.txt`）。

## 6. 构建与真机验收

### 6.1 构建

- 命令：`flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2576 --no-pub`。
- 结果：`BUILD_EXIT=0`；Gradle `assembleRelease` 386.9s；APK `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`，19,786,427 bytes，`LastWriteTime=2026-12-29 01:45:37`；`versionCode=4576`、`versionName=0.1.0`、`minSdk=24`、`targetSdk=37`；SHA-256 `71fd6a7f31cda1558f7248a637e07fa798f1bfbcfff28be5422fcdba410f1e75`。
- 证据：`docs/evidence/p14/p14i_build_2576.log`、`p14i_build_2576.status.txt`、`p14i_apk_sha256.txt`；APK 本体留本地，不入库。

### 6.2 设备与窗口

- Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，序列号 `RFCX61NMQQM`），OPENED 内屏 `1856×2160px / 420dpi = 707.0×822.9dp`，`wm density=420`（2.625 px/dp）；验收时 `accelerometer_rotation=1`、`user_rotation=0`。本阶段没有修改折叠/自适应逻辑，窗口矩阵与 5 视口 widget 测试沿用 P14-G/P14-H 的设备基准，外屏真机本轮未重新走查。

### 6.3 100% 字号真机核对

1. 首页（`p14i_2576_home.png/.xml`，未入库）→ 搜索页（`p14i_2576_search.png/.xml`）：搜索历史与热词胶囊高度/内边距正常，文本无裁切。
2. 点历史「暴雪2026」得到结果（`p14i_2576_search_results.png/.xml`）：来源筛选 chip 语义为单节点，如
   `desc=🅱哔哔合集┃弹幕，20 条结果 | bounds=[212,497][569,634] | class=android.widget.Button | selected=false | clickable=true`。
3. 点选「🥝荐片┃多线」后 `p14i_2576_search_source_selected.png/.xml` 记录：
   `desc=🥝荐片┃多线，20 条结果 | bounds=[212,497][509,634] | class=android.widget.Button | selected=true | clickable=true`；
   说明选中态与 label/resultCount 在同一节点，未再出现父子重复节点。
4. 打开普通结果详情（`p14i_2576_detail.png/.xml`）：按钮/图标节点为「返回」「分享」「搜索片源」「追剧」「收藏」「播出日历」「查看集数」，行高约 126px≈48dp；该结果无 TMDB/海报/集数时出现的空位与次要动作仅图标为既有详情页行为，非本轮回归。

### 6.4 系统 200% 字号真机核对

- 设置 `settings put system font_scale 2.0` 并重启应用后验证；首次启动弹出系统 launcher「是否添加至主屏幕？」对话框，已用 back 关闭，该截图（`p14i_2576_font200_home.png/.xml`）不作为应用证据。
- 有效证据：
  - `p14i_2576_font200_home2.png/.xml`：首页在 200% 字号下分类卡、按钮文字完整，无溢出；
  - `p14i_2576_font200_search.png/.xml`：搜索页历史/热词 chip 增高换行，未裁切；已有长词超出右边界时按既有横向滚动/换行布局处理；
  - `p14i_2576_font200_results.png/.xml`：结果页范围/来源 chip 增高（来源 chip 约 137px≈52dp），语义节点仍为完整的「来源，N 条结果」；
  - `p14i_2576_font200_detail.png/.xml`：详情标题/简介大字换行，主操作仍 126px≈48dp，无可见重叠/溢屏。
- 已知既有现象：内屏右侧浮动 dock（P9 保护）仍会遮住搜索热词/结果列表最右侧的部分内容；P14-G/P14-H 已记录该限制，本阶段未修改 P9 保护文件，也不声称解决该问题。

### 6.5 日志与设备恢复

- Logcat（build 2576 启动至收尾）：70,012 行，`E/flutter=0`、`F/flutter`/`FATAL EXCEPTION=0`、`RenderFlex/RenderBox overflowed=0`（`_p13\p14i_2576_logcat.txt` 全量留本地不入库；摘要 `p14i_2576_logcat_summary.txt`）。
- 结束时恢复：`font_scale=1.0`、`accelerometer_rotation=1`、`user_rotation=0`、`cmd device_state state 3`（OPENED）、键盘 `mInputShown=false`；主应用重启到首页，`p14i_2576_final_home.png` 与 `p14i_2576_device_state.txt` 记录最终状态；安装包 `versionCode=4576`。

## 7. UI 评审（八维，满分 16）

| 维度 | 分数 | 说明 |
|---|---|---|
| 任务清晰 | 2/2 | 目标单一：共享 Expressive 控件的语义、字号与焦点统一，并清理遗留守卫；改动面限制在共享组件与 2 处调用点 |
| 信息层次 | 2/2 | chip/状态的标签、数量、选中与加载状态合并在一个可朗读节点；视觉排布、字号层级不变 |
| 组件语义 | 2/2 | 按钮/图标按钮/chip/状态丸/相连组均按实际角色暴露 button/selected/enabled/readOnly；只读状态丸不是按钮；输入移除保留独立子按钮 |
| Token 纪律 | 2/2 | 无新增 token；最小高度、间距、焦点环、时长全部复用既有 `ExpressiveTokens`/`AppMotionCurves`；D-18 记录行为偏离 |
| 自适应 | 1/2 | 5 视口 × 200% widget、Fold6 内屏 200% 真机通过；外屏/分屏/半折叠真机与 130% 中间档未单独走查 |
| 状态与反馈 | 2/2 | 默认/选中/禁用/加载/焦点状态都有视觉或语义反馈；焦点环、加载「进行中」与选中迁移可复现 |
| 无障碍 | 1/2 | 单节点语义、48dp 命中、200% 字号、对比度与键盘焦点 widget 测试通过；真机 TalkBack、开关控制/硬件键盘、外屏 200% 未测 |
| Expressive 克制 | 2/2 | 仅修复语义与高度策略，不新增装饰、动画或玻璃/阴影；减少动效下选中指示器跳位而非做弹跳 |
| **合计** | **14/16** | 无 0 分项；P14-I 为共享组件层统一，不代表全应用 TalkBack 验收完成 |

## 8. 已知限制与未测项

1. **全量测试 34 个 JS 运行时失败**：5 个 JS 测试文件因本机缺失 `quickjs_c_bridge.dll`（Windows error 126）失败；未在本次补齐 DLL 或替换测试环境。失败与 34 个用例明细见 `p14i_fulltest_final.log`，未将其算作 P14-I 通过。
2. **真机读屏/键盘**：未启用 TalkBack 全流程朗读，也未接硬件键盘验证 Tab/Enter/Space 与焦点环；键盘焦点由 widget 测试覆盖。
3. **字号档位**：真机只验证系统 200% 与 100%，130% 及中间档由 `TextScaler.linear(2.0)`/`>1.3` 逻辑与 widget 测试覆盖，未逐档真机走查。
4. **自适应范围**：P14-I 未改窗口布局策略；只在内屏 707.0×822.9dp 做真机验证，外屏/分屏/自由窗口/半折叠未在本阶段重测；widget 200% 覆盖 320×640、368.8×905.1、707×822.9、822.9×707、905.1×368.8。
5. **视觉截断**：`ExpressiveChip`/`ExpressiveButton` 在超长文本时仍使用省略号（最多 2 行），语义 label 必须完整；未穷举最长文案/RTL/超长单词的词边界断行。
6. **既有 dock 遮挡**：内屏右侧浮动 dock（P9 保护）仍可能覆盖搜索/结果最右侧内容；不在 P14-I 可改范围，沿用 P14-G/P14-H 已知限制。
7. **跨主题/对比度边界**：对比度测试使用明暗主题 token 组合，未穷举全部主题色/动态取色/自定义种子；未测试强制高对比度系统开关。
8. **守卫清理副作用**：P14-H 原型 `showExpressiveSheet` 与 `reduceMotionOf` 的行为由守卫与聚焦回归覆盖，但未在真机重新走一遍 P14-H 原型面板（P14-I 真机只验主应用 build 2576）。
9. **分析存量**：全量 analyze 367 条存量 warning/info；定向 analyze No issues；未清理既有 warning。
10. **未提交的 P9/P10 WIP**：工作区 25 项既有 P9/P10 WIP 原样保留，未暂存、未提交；P9 27 文件哈希每节点核对。

## 9. 证据与提交

- 源码提交：`a9cdc28e7806c764162ec2123cd68b1b4c87b5f8` — `feat(p14-i): unify shared expressive semantics and text scaling`，显式暂存 6 个文件：`lib/ui/expressive/expressive_buttons.dart`、`lib/ui/expressive/expressive_chips.dart`、`lib/ui/expressive/expressive_motion.dart`、`lib/dev/material_glass/material_glass_page.dart`、`lib/ui/interaction/site_interaction_host.dart`、`test/p14_i_global_ui_test.dart`。未包含文档、证据或任何 P9/P10 文件。
- P9 保护：提交前 27 MATCH / 0 DIFF（`docs/evidence/p14/p9_protected_sha256_check_p14i_precommit.txt`）；源码推送后 27 MATCH / 0 DIFF（`docs/evidence/p14/p9_protected_sha256_check_p14i_after_source_push.txt`）。
- 证据索引：`docs/evidence/p14/README.md`；`docs/evidence/p14/` 下本阶段共 37 个相关文件：34 个 `p14i_*`（17 个截图/XML、13 个日志/状态/摘要、1 个 APK 哈希、1 个全量测试摘要、1 个清单、1 个推送后同步记录）与 3 个 `p9_protected_sha256_check_p14i_*` 校验文件（提交前、源码推送后、文档/证据推送后）。清单见 `p14i_evidence_manifest.txt`。
- 文档/证据提交：`6a185cdf6511417e71e3a0ff242f0f0dab66185c` — `docs(p14-i): add global UI unification report and evidence`，显式暂存 40 个文件（4 个文档 + 36 个证据文件，其中 17 个 PNG/XML 与测试/构建日志由 `.gitignore` 忽略后用 `git add -f` 加入）；推送区间 `a9cdc28..6a185cd`。推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `6a185cdf6511417e71e3a0ff242f0f0dab66185c`；P9 27 文件 `27 MATCH / 0 DIFF`。记录见 `docs/evidence/p14/p14i_sync.txt`。
- 本阶段验证摘要：P14-I 测试 11/11、守卫修复 6 文件 72/72、聚焦回归 22 文件 298/298、定向 analyze No issues、全量 analyze 367 条存量/0 error、build 2576（versionCode 4576，19,786,427 bytes）、Fold6 100%/200% 字号真机、logcat 70,012 行 0 error/0 overflow/0 FATAL。
- 设计偏离：`MAZHA_M3_ADAPTATION.md` D-18 登记共享组件语义/自适应行为；`MAZHA_DESIGN_TOKENS.md` 无新增 token；P14-H 报告两处实现说明已标注 P14-I 起改用 `showExpressiveSheet` 与 `reduceMotionOf`。

## 10. 对后续 P14-J 的交接

- 将 P14-I 的共享控件语义/字号行为纳入 P14-J 最终回归；若 P14-J 引入/启用共享按钮、chip、状态丸或相连组，必须保持单一语义节点与 200% 文本不裁切。
- 真实设备 TalkBack/硬件键盘焦点、外屏与分屏 200% 走查、JS 测试环境补齐 DLL 后的全量测试，可放到 P14-J 验收清单；在此之前不得宣称这些项已通过。
- JS 运行时 34 个失败是本阶段全量测试的已知环境债务，P14-J 若要求全绿，需先恢复 `quickjs_c_bridge.dll` 依赖或明确测试豁免与记录，不得通过跳过测试掩盖。
