# MAZHA-P5-VOD-EXPLORE-R4.1 — R4 遗留验收与体验收尾

- 日期：2026-12-16
- 基线 HEAD：`7823d785c534bab9673506a34baebf61655ec2c4`（R4 最终文档提交），origin/main 同值
- 设备：Samsung Galaxy Z Fold6（SM-W9025），Android 15 / API 35，arm64-v8a，serial RFCX61NMQQM，density 420dpi
  - 内屏 display 0：1856×2160 px = 707.0×822.9 dp；外屏 display 1：968×2376 px = 368.8×905.1 dp
- 构建：`app-release.apk` versionCode **2483**（40,677,960 B，sha256 `B010D5B9FDA5A4C40F318BACBFAC25B4C4D940155CF8ED8520A6AF532725C878`）
- 结论：**A PASS / B PASS / C PASS / D PASS / E PARTIAL / F PASS / G PASS / H 见本节 / I 遗留清单**
- 本轮不改 R4 首页构图；不改 Dock；不改动效实现；不改播放器底层；不触碰 P9 WIP。

## 本阶段改动（代码）

| 文件 | 改动 |
|---|---|
| `lib/ui/home/home_view.dart` | `HomeView.build` 中 `final String siteName = _plainName(_siteName());` → `final String siteName = _siteName();`（R4.1 注释）；删除文件末尾 `_plainName`（HTML 剥离 / 空白折叠 / trim）函数。`_siteName()` 已返回原始站名（无匹配时为空串）。 |
| `lib/ui/explore/vod_explore.dart` | `VodExploreHero`：`final String name = siteName.trim().isEmpty ? '未选择站源' : siteName;`（原为 `siteName.trim()` 双处）——空值才用占位，其余原样（不 trim、不剥离符号）。 |
| `test/p5_vod_explore_r4_1_test.dart`（新，3 条） | ① `DockGutterScope 不影响页面尾部留白（仅系统手势区 + 内容间隙）`：gutter 0 与 96 下 `shellTailGap(contentGap: 24)` 均 = 24 + 12 = 36；② `VodExploreHero 原样展示含尾部 ┃ 与 <…> 的站源名，按钮不因 Dock 避让缩小`：站名 `片单┃<修复所有>` 原样可见、`find.text('片单┃')` 无、查看全部按钮 342×56（390 宽 − 24×2）、DockGutterScope 不改变尺寸；③ `主页顶部标题使用原始完整站源名（与换源列表一致，不做 _plainName 清洗）`：HomeView 用真实站点配置 stubbing 渲染，断言原始站名完整显示。 |

说明：R4.1 代码 diff 仅涉及站名展示（2 个文件、约 +13/−14 行）与新增测试；没有改动布局、间距、Dock、滚动、动画、状态栏或数据源逻辑。

## A. 开工基线与 P9 保护 — PASS

- 开工实测：`git rev-parse HEAD` = `7823d785c534bab9673506a34baebf61655ec2c4`；`git rev-parse origin/main` 同值；`git rev-list --left-right --count HEAD...origin/main` = `0 0`；`git status --short` 仅 P9 WIP（10 M + 13 ??）。
- R4 提交未被回退：`7823d78`、`2ba87c8`、`c1fe0b7`、`58fa097`、`8359af8`、`dca45eb`、`a16289b` 均在历史中。
- P9 清单 `C:\pt\p4\p9_manifest_before.txt`（27 条）；`C:\pt\p4_3\verify_p9.ps1` 结果：
  - 开工 / 改码后：`files=27 same=24 diff=3`（DIFF：`MainActivity.kt`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`，均为原样 P9 WIP）；
  - 提交/推送前后复核同值（见 H 与 device_acceptance.txt 六节）。
- 本轮未暂存 / 修改 / 还原 / 提交任何 P9 文件；未用 `git add -A` / `git add .`；仅显式 `git add` 本阶段文件。

## B. Dock 设计约束核对 — PASS

- R4.1 改动清单内**没有任何** Dock 或间距相关改动（见上表）。
- 回溯 R4 改动（`58fa097..c1fe0b7`）：与间距相关的唯一变化是首页尾部 `shellTailGap(context, contentGap: 12 → 24)` —— 属于通用尾部内容间隙（`shellTailGap = contentGap + MediaQuery.paddingOf(context).bottom`，**不含 Dock gutter**）；未新增 `DockGutterScope` 避让、未新增 Sliver 底部 padding、未新增底部安全区、未改变叠加层级/位置/大小/透明度/行为。R4.1 未触碰 Dock 组件（`lib/ui/navigation_dock.dart` 未改）。
- 单元回归（`test/p5_vod_explore_r4_1_test.dart` 第 1 条）：`DockGutterScope` 为 0 与 96 时 `shellTailGap(contentGap: 24)` 相同（36），证明页面尾部留白不随 Dock 变化；第 2 条同时断言 `VodExploreHero` 的「查看全部」按钮在 `DockGutterScope(96)` 下仍为 342×56（未被避让压缩）。
- 结论：没有专门为 Dock 避让增加的额外安全间距或滚动留白；Dock 与分类卡片的局部重叠保持原设计，未修复、未避让、未改网格。

## C. 站源名称完整性核对 — PASS

- 修复前：顶部标题经 `_plainName` 剥离 HTML 标签（`片单┃ <修复所有>` → `片单┃`），而站源选择面板用 `site.name` 原样显示 → 两处不一致。
- 修复后：首页标题与站源选择列表均直接使用原始 `site.name`；`VodExploreHero` 仅在站名全空白时使用「未选择站源」占位（不截断、不替换、不改数据）。
- 真机证据（全部在 `docs/evidence/p5_vod_explore_r4_1/`）：
  - 内屏首页（`r41_01`）：`切换点播源：片单┃ <修复所有>`，画面显示完整「片单┃ <修复所有>」+ 下拉箭头；
  - 外屏暗色 / 浅色 / 恢复（`r41_03`、`r41_08`、`r41_09`）：完整名称 + 全部构图；
  - 站源 sheet（`r41_05`）：`片单┃ <修复所有>`、`👽玩偶哥哥┃4K弹幕`、`🗂我的云盘┃配置`、`🚀荐影┃预告片` 等原样（含 `┃`、`<…>`、emoji）；
  - 分类页副标题（`r41_04`）：`片单┃ <修复所有> · 已加载 20 部`；
  - 查看全部页副标题（应用内确认）：`片单┃ <修复所有> · 共 20 部`；
  - 详情页来源（`r41_18` 等）：`👽玩偶哥哥┃4K弹幕` / `🌞光影┃不卡` 原样。
- 单元回归：`VodExploreHero 原样展示含尾部 ┃ 与 <…> 的站源名…`、`主页顶部标题使用原始完整站源名…` 均通过。

## D. Morph 动效真机录屏及检查结果 — PASS

方法：Fold6 内屏（device_state=3）上 `adb shell screenrecord --bit-rate 8000000`（6–8 Mbps）录制，`adb pull` 后 ffmpeg 30fps 抽帧（`C:\pt\p5_vod_r41\make_sheets.py` / `region_analyze.py` / `crop_sheet.py`）；视频帧为 1856×2376（内容 2160 高，上下各 108px 黑边），裁剪坐标按 y+108 校正后重建。录屏文件（本机，未入库）：`C:\pt\p5_vod_r41\r41_rec01_fan_entry.mp4` … `r41_rec06_reduce_motion.mp4`。连续帧证据入库 `r41_10`–`r41_16`。

| 项 | 录屏 | 帧分析 | 检查结论 | 证据 |
|---|---|---|---|---|
| 1. 顶部中央主海报入场 | rec01（16s，首页启动） | hero 区 run 3.93–4.60s（20 帧）：展开 → 4.13 宽峰 → 轻微回收 → 4.60 稳定（强调档弹簧） | 无抖动/闪烁/裁剪/跳变；终态与静态一致 | `r41_10`（帧 121–144 联系表） |
| 2. 两侧海报错位叠压入场 | rec01 | 同一次展开：5 槽位位移/角度按弹簧 t 同步从中心铺开（占位先展开、真图随后淡入） | 叠压顺序正确（后层先画、中央最上），无布局跳动 | `r41_10` |
| 3. 分类卡按压/释放形变 | rec02（7s，DOWN 900ms→MOVE 取消→UP） | 按压 0.90–0.97s（3 帧，max diff 6.28）、释放 1.90–2.00s（4 帧）；圆角 28→48 | 形变可见、稳定保持、取消后回弹；无异常 | `r41_11` |
| 4. 主海报按压/释放 | rec03（7s） | 按压 0.87–1.17s（7 帧）、释放 1.83–2.00s（3 帧）；scale≈0.94 | 缩小/回弹平滑，无裁剪错位 | `r41_12` |
| 5. 切站源时海报组与分类网格过渡 | rec05（22s：开 sheet→切玩偶哥哥→回片单） | hero 区 5.33–6.20s（26 帧，含真图淡入）；10fps 联系表显示 sheet 关闭→loading→扇组展开→真图淡入→分类扇组出现；切回片单缓存即时显示 | 过渡自然，无闪烁/布局跳动；加载态有骨架/占位；终态正确 | `r41_14`（帧 157–180 裁剪） |
| 6. 查看全部按钮 Morph | rec04（7s） | 按压 0.90–1.17s（5 帧）、释放 1.87–2.00s（5 帧）；圆角 28→16 + 叠层变暗 | 形变清晰、回弹正确 | `r41_13` |
| 减少动效设置下 | rec06（20s；`animator_duration_scale=0`、`remove_animations=1`） | hero 扇组 3.63–4.13s（15 帧，约 0.13s 有效展开，无回弹；正常录制 20–26 帧）；查看全部/分类卡按压仍各有 5 帧形变 | 减少动效下不跳变、不崩溃，形变保留且收敛更快 | `r41_15`、`r41_16` |

录屏后已恢复 `animator_duration_scale=1`、`remove_animations=0`（读取确认）。所有录屏为真实设备像素输出，非源码推断、非静态截图冒充。

## E. Fold6 实体外屏验收证据 — PARTIAL

- 方式：`adb shell cmd device_state state 0` 让系统进入折叠态 → display 1（真实外屏）点亮，`wm size` 报告 Physical size 968×2376；`cmd device_state state 3` 回展开态（内屏 1856×2160）。**未使用 `wm size` 覆盖模拟**——这是真实外屏 panel 的输出与真实系统 insets。
- 外屏项目与结果：
  1. 暗色首页：沉浸 hero 从状态栏起连续、完整站源名 + 下拉、真实海报组合、查看全部、双列分类网格、底部横向 dock —— `r41_03`；
  2. 分类卡 → 分类详情页（热门电影 / 筛选条 / 5 列真实海报墙）—— `r41_04`；
  3. 站源 sheet（51 个站点，行内原样完整站名）—— `r41_05`；
  4. 站源切换（→ 👽玩偶哥哥┃4K弹幕）：标题、海报、分类全部更新 —— `r41_06`；再切回片单（应用内确认）；
  5. 海报点击 → 详情（最后锁定的只有你，含 立即播放/换源(1)/追剧/收藏/播出日历）—— `r41_07`；
  6. 浅色主题 —— `r41_08`；恢复深色 —— `r41_09`；
  7. 回到内屏 device_state=3，内屏正常 —— 见 r41_01/02。
- 标记 PARTIAL 的原因：以上均在**实体外屏（display 1，968×2376）**上实测通过，但折叠动作通过 Android DeviceStateManager 的折叠态切换完成（`device_state state 0`），物理铰链合盖未由人手执行（远程自动化无法物理合盖）。按“必须真实合盖”的标准如实记 **PARTIAL**，不伪报 PASS。

## F. 真实影视播放回归证据 — PASS（可播源 9 步全过；其它源如实记录）

**主流程（在可播放真实源「🌞光影┃不卡」上完成 9 步）**：

| 步骤 | 做法 | 结果 | 证据 |
|---|---|---|---|
| 1 | 内屏首页点 hero 中央海报「弹珠汽水瓶里的千岁同学 第二季」 | 打开详情 | `r41_22` |
| 2 | 详情页加载 | 标题 / 简介 / 选集等正常显示 | `r41_22` |
| 3 | 核对标题与站源 | 标题「弹珠汽水瓶里的千岁同学 第二季」，来源 `🌞光影┃不卡`；TMDB 提示「未匹配到可信的 TMDB 资料，当前仅显示站源资料」 | `r41_22` |
| 4 | 点「立即播放」 | 进入播放器（字幕/音轨/比例/更多设置/返回） | `r41_23` |
| 5 | 验证播放画面 | 真实动画画面 + 中文字幕；进度 00:12 → 00:53 → 01:30 持续推进 | `r41_23`、`r41_24` |
| 6 | 基本播放控制 | 暂停（00:53 与 02:03 状态验证；02:03 按钮变为 ▶，2 秒后画面/进度不变）；继续（02:04 按钮变 ⏸）；前进 10 秒（02:57 → 03:09） | `r41_25`、`r41_26`、`r41_27`、`r41_28`、`r41_29` |
| 7 | 返回详情 | keyevent BACK → 详情显示「继续观看 · 第1集」/来源/选集 | 应用内确认（`now2.png` 截图；未并入证据编号） |
| 8 | 返回主页 | keyevent BACK → 主页页头 `🌞光影┃不卡` + 分类网格 | 应用内确认 |
| 9 | 切换站源后重新进入播放 | 光影 → 片单 →（sheet 滚动）→ 光影；页头/分类随源更新；重新点海报 → 详情 → 「继续观看 · 第1集」→ 播放画面 03:59 | `r41_30` |

**其它真实源（如实记录，未伪报成功）**：

| 源 | 操作 | 实际错误 / 证据 |
|---|---|---|
| `片单┃ <修复所有>` | 首页点「云初令」「复仇者联盟5」「4K」海报 → 详情 | 详情页显示「站源里没有匹配到这部作品」，点「重试」后依旧失败 —— `r41_17`；dump 记录 `ui_play_detail2.xml` / `ui_pl_detail_av.xml` |
| `👽玩偶哥哥┃4K弹幕` | 首页点「最后锁定的只有你」→ 详情 → 「立即播放」 | 详情正常（`r41_18`）；播放报「播放失败。需要登录夸克网盘：需要一次夸克网页授权」，出现「去扫码授权」按钮 —— `r41_19`（未进行授权） |
| `🚀荐影┃预告片` | 切源后等首页 | >24s 仍为「加载中」—— `r41_31` |
| `🎮一直播┃直播` | 首页（4 分类）→ 点「虎牙」分类 | 分类页显示「已加载 0 部」+「加载中」>12s —— `r41_32` |
| `🌞光影┃不卡` | 切源后首页 | 约 19s 才返回（加载中 `r41_20` → 完成 `r41_21`） |

结论：可播真实源上 9 步全部通过并留有截图；不可播放/加载慢的源按具体错误如实记录（未改动播放器底层，未触碰 P9）。F 记 **PASS**（前提：以可播源「光影┃不卡」完成回归；默认源「片单」详情匹配失败为数据源限制，已记录）。

## G. 测试、静态分析、Release 构建和安装结果 — PASS

- 定向测试：`flutter test test/p5_vod_explore_r4_1_test.dart test/p5_vod_explore_r4_test.dart test/p5_vod_explore_r3_test.dart` → **22 passed**（3 + 7 + 12）。
- 全量：`flutter test --no-pub` → `01:51 +2642 ~9 -29`（日志 `C:\pt\p5_vod_r41\full_test.log`）。29 条失败全部为既有的 `quickjs_c_bridge.dll` 缺失：`p4_host_dsl_test` 10、`p4_js_category_filters_test` 2、`p4_js_http_replay_test` 9、`p4_js_site_client_test` 8 —— 与 R4 基线相同的已知环境问题，非本轮引入。
- 静态分析：`flutter analyze --no-pub lib` → **414 issues**（0 error / 104 warning / 310 info），与 R4 基线一致（日志 `C:\pt\p5_vod_r41\analyze_lib.log`）。
- Release 构建：`flutter build apk --release --build-number 2483 --dart-define=MAZHA_HLS_PROBE=true --no-pub` → exit 0，378.6s；`build\app\outputs\flutter-apk\app-release.apk` 40,677,960 B，2026-12-16 08:11:58，sha256 `B010D5B9FDA5A4C40F318BACBFAC25B4C4D940155CF8ED8520A6AF532725C878`。
- 安装：`adb -s RFCX61NMQQM install -r` → Success；`dumpsys package` versionCode=2483 versionName=0.1.0 minSdk 24 targetSdk 37。

## H. Git 提交、推送和三方 SHA 核对

- 开工基线：HEAD = origin/main = `7823d785c534bab9673506a34baebf61655ec2c4`；工作区仅 P9 WIP（10 M + 13 ??）。
- 本阶段显式暂存文件：`lib/ui/home/home_view.dart`、`lib/ui/explore/vod_explore.dart`、`test/p5_vod_explore_r4_1_test.dart`、`docs/explore/P5_VOD_EXPLORE_R4_1.md`、`docs/evidence/p5_vod_explore_r4_1/`（33 个文件：32 张 PNG + device_acceptance.txt）。
- 代码提交、文档提交、推送结果与三方 SHA：见本文件末尾「H 推送记录」。
**H 推送记录**

- 代码提交：`4771e18a6ee17942115fe10328dc9651efc1895a` —— `fix(vod): preserve full raw site name on the vod source home (R4.1)`（3 文件：`lib/ui/home/home_view.dart`、`lib/ui/explore/vod_explore.dart`、`test/p5_vod_explore_r4_1_test.dart`，+184/−11）。
- 文档提交：`dd00427497efeca5a858246004b1d38ad0f7d5ef` —— `docs(vod): record P5 VOD Explore R4.1 acceptance, morph recordings and playback regression`（33 文件：本报告 + 32 张 PNG + device_acceptance.txt）。
- 推送：2026-12-16 `git push origin main` 成功（`7823d78..dd00427  main -> main`）。
- 推送后三方核对：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `dd00427497efeca5a858246004b1d38ad0f7d5ef`；`git rev-list --left-right --count HEAD...origin/main` = `0 0`。
- P9 复核（推送后）：verify_p9 → `files=27 same=24 diff=3`（DIFF：`MainActivity.kt`、`lib/ui/player/stage_v2/ref_player_stage.dart`、`lib/ui/player/widgets/player_stage.dart`，均 P9 WIP 原样）；工作区仅剩 P9 WIP，无本阶段残留。
- 随后的文档同步提交（本段回填）：`docs(vod): record R4.1 push result and three-way SHA check`，同样显式暂存并推送 origin/main。

## I. 遗留问题

1. **物理合盖未由人手执行**：外屏验收经 Android DeviceStateManager 折叠态（`cmd device_state state 0`）在实体外屏 display 1 上完成，全部项目实测通过；铰链物理合盖无法远程自动化 —— 标准下 E 记 PARTIAL。
2. **默认源「片单┃ <修复所有>」详情匹配失败**：「站源里没有匹配到这部作品」，云初令 / 复仇者联盟5 / 4K 重试仍失败（`r41_17`）；源侧详情/搜索能力或匹配逻辑问题，本轮未改业务逻辑。
3. **「👽玩偶哥哥┃4K弹幕」播放需夸克网盘网页授权**：「播放失败。需要登录夸克网盘：需要一次夸克网页授权」（`r41_19`），未进行授权。
4. **其它源加载异常**：「🚀荐影┃预告片」首页 >24s 加载中（`r41_31`）；「🎮一直播┃直播」虎牙分类 >12s「已加载 0 部」（`r41_32`）；「🌞光影┃不卡」首页约 19s 才返回（`r41_20` → `r41_21`）—— 网络/数据源慢或不可用，未修。
5. **取证工具噪声**：uiautomator dump 间歇性返回隐藏 Quark WebView 节点（bounds 全为 [4,4][4,4]），取证改为截图 + 正常 dump 混合；screenrecord 视频帧 1856×2376（上下 108px 黑边），裁剪需 y+108。
6. **Dock 重叠为原设计**：未修复、未避让（见 B）。
7. **更早遗留未处理**（与 R4 相同）：P5-3-4 遗留；P5-3-4-β/γ/δ；P5-6 锁定态真机；P5-3-2 TalkBack；真机切集失败路径；长集数截断；字体放大；P5-2 动画逐帧与触觉矩阵；P8.1 资源释放；R1 遗留。
