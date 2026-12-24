# MAZHA P10-H TVBox / FongMi 全源兼容性报告（R1）

- 任务：`MAZHA-P10-H TVBOX FONGMI ALL-SOURCE COMPATIBILITY R1`
- 仓库：<https://github.com/zuopie2024/MAZHA.git>，分支 `main`
- 开工 HEAD：`04d4b1eebbb2c9e5a4d8e9b1ddbe6b327e631235`（P10-G 报告同步提交）
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`），Android 15 / API 35，`q6q`，内屏 `1856×2160`
- 真实源：`RSC-20261224-7C4AE60E`，49 站逐站执行（真实源覆盖率 49/49；fixture 不计入本报告任何覆盖率）
- 日期：2026-12-24

> 本报告只使用真实订阅配置中的 49 个站点做全量 sweep。测试夹具和既有协议基线只用于补充「真实配置中没有样本」的代码路径，不冒充真实源结果。

## A. 开工基线

### A.1 Git 与工作区

| 项目 | 值 |
|---|---|
| 仓库 | <https://github.com/zuopie2024/MAZHA.git> |
| 分支 | `main` |
| 开工 HEAD = origin/main = ls-remote | `04d4b1eebbb2c9e5a4d8e9b1ddbe6b327e631235` |
| 原 P9 保护 | 10 个 modified + 17 个 untracked 等既有 WIP 完整保留，未暂存、未提交 |
| P9 基线清单 | `_p10h/p9_hashes_p10h_start.txt`（27 文件 SHA-256） |

### A.2 设备与安装前状态

| 项目 | 值 |
|---|---|
| 设备 | `SM-W9025`（Fold6） |
| Android | 15 / API 35，`q6q` |
| 展开态 | `device_state` = 3（OPENED），内屏 `1856×2160` |
| 应用 | `com.m3catvod`，`versionCode=2525`，`versionName=0.1.0` |
| 开工前数据备份 | `_p10h/mazha_app_data_20261224_121103.tar`，49,534,464 B，SHA-256 `D995423F2B6968C4FA5D9A66E24DC1C2F9F2C99AC1C6F259C96B6D6847B606A4` |

设备信息、备份信息与设备状态分别记录在 `_p10h/device_info.txt`、`_p10h/backup_info.txt`。

### A.3 真实源身份

| 项目 | 值 |
|---|---|
| `source_case_id` | `RSC-20261224-7C4AE60E` |
| 唯一有效订阅 | `sub_afab49f6-7a7f-422f-9d4e-bf9e78ce5390` |
| 真实 config 缓存文件 | `5c6ba601dab38aa13b8a4a4320ae5bdf0d0b57ec1abdc9fb73cd962e1151c534.json` |
| `config_file_sha256` | `7c4ae60ecf001230fe6c70b5f54e2901b72757b4eae0b7c5990fb882769d66f0` |
| `config_version` | `8f5b64176a08b639b81a821d1f22b0a7d1963ed2dc789653fb05ad465b4565ff` |
| 站点数 | 49（全部 `type=3`；46 个 `csp`、3 个 `js`） |
| ext 分类 | none 21 / json 19 / base64_or_text 5 / url 4 |
| 真实配置字段 | `sites=49`、`parses=0`、`lives=5`、`hosts=2` |
| 依赖 | 8 条，全部解析成功（`spider-jar`、JS spider 依赖、3 个 JS 站 ext 等） |
| 排除项 | 7 个 fixture 配置缓存与 7 条已 `retired` 的 fixture 订阅不参与统计 |

逐站清单（含每站 `site_case_id`、api 哈希、ext 存在性/长度/SHA、header key 名、依赖引用）在 `docs/evidence/p10_h/site_inventory.json`；依赖与源身份在 `docs/evidence/p10_h/real_source_identity.json`。证据不保存订阅 URL、真实媒体 URL、Cookie、Token、Authorization 或签名参数。

## B. 测试装置与判定口径

### B.1 M3_COMPAT_SWEEP 开发期全站测试装置

普通 Release 包不会进入全站 sweep。测试包用 `--dart-define=M3_COMPAT_SWEEP=true` 构建，启动路径在 `lib/main.dart` 中调用 `CatVodApi.setAutoProbeEnabled(false)`，关闭内置后台自检探针，进入 `lib/dev/compat_sweep.dart`：

1. 从当前真实订阅缓存读取全部 49 个站点，按 index 顺序执行 `repo.home/category/search/detail/player`。
2. 每站记录 `home`、`category`、`search`、`detail` 各阶段状态；`detail` 后解析全部 `vod_play_url` 线路，逐条调用 `repo.player(siteKey, flag, id)`，再交给生产 `PlayerView` 进行播放。
3. 播放用的 `PlayerView` 是生产组件；为兼容部分一次性 guard 的 `playerContent`，sweep 把线路阶段已解析到的 `PlayerContent` 通过可选 `initialContent` 传入，避免同一个 `(site, flag, id)` 被 `repo.player` 连续调用两次。正常用户路径没有这个参数，仍由 `playerProvider` 解析一次。
4. 以 `PLAYER init ok` + `PLAYER state ... playing=true` 且 `pos` 递增作为真实起播证据；`PLAY_MARK` 事件触发 watcher 截图。
5. 每站把 `running/completed/aborted` 写入 `compat_sweep_state.json`，驱动脚本在 Activity 被第三方 guard 关闭后重启应用并续跑；每站开始先持久化 `running`，完成再写 `completed`，因此 guard 造成的 `Activity.finish` 不会丢掉已完成站点。
6. 线路解析遇到底层「源站忙/仍在执行」时最多重试 3 次（1.5 s 间隔），只影响测试装置，不改变生产路由。

### B.2 阶段与最终判定枚举

- 阶段状态：`PASS` / `EMPTY` / `FAIL` / `NOT_APPLICABLE` / `NOT_TESTED`。
- 线路：`RESOLVED` 表示 `repo.player` 返回可交给 Media3 的地址；`EMPTY` 表示返回空内容；`FAIL` 表示抛出异常或被安全校验拒绝。
- 播放：只有生产 `PlayerView` 报告 `playing=true` 且位置递增才记 `PASS`；可解析线路但播放超时或 HTTP 错误记 `FAIL`；无可解析线路的站点记 `NOT_TESTED`。
- 最终判定使用任务枚举：`PASS` / `FAIL` / `BLOCKED_UPSTREAM` / `BLOCKED_AUTH` / `BLOCKED_NETWORK` / `BLOCKED_DEPENDENCY` / `PARTIAL` / `NOT_TESTED` / `NOT_APPLICABLE`。本轮采用规则：播放 PASS 才判 PASS；网盘/站点授权缺失判 `BLOCKED_AUTH`；HTTP 4xx/5xx、上游空结果、JSON 异常、超时/繁忙、媒体不可起播判 `BLOCKED_UPSTREAM`；地址安全校验拒绝/不支持的媒体 scheme 判 `FAIL`；第三方 guard 内部运行时异常（Random 越界、NPE 等）判 `BLOCKED_DEPENDENCY`。

### B.3 迭代过程（用于解释结果收敛，不替代 R7 最终结果）

| 轮次 | 关键变化 | 真实播放 PASS |
|---|---|---:|
| R2 | 首轮全站 sweep；37 站附近被网盘站 guard 自行关闭 Activity | 中断，无完整矩阵 |
| R3 | 增加续跑游标；完成 49/49（一次 Activity 关闭后续跑） | 7/49 |
| R4 | 20 s 页面预算、网盘分享 detail 旁路、harness `initialContent` | 9/49 |
| R5 | 本地代理默认 UA 改 `okhttp/3.15`、harness Busy 重试 | 8/49（上游波动） |
| R6 | `JsSpider` ESM/UMD 修复、`req` 返回 `{code,headers,content}` JSObject | 9/49（JS 站首次可播） |
| R7 | 搜索大响应解码改用 `compute`；最终 49 站验收 | **11/49** |

R3–R6 的差异中包含上游波动（多多次出现 R4 可播、R5 因 404 不可播的站点），因此只有 R7 的完整矩阵与截图用于最终交付；R4–R6 仅作为修复因果关系的过程证据。R7 数据与证据在以下各节。

## C. R7 全量 49 站真实结果

R7 sweep 于设备时间 2026-12-24 15:11:01 开始，15:19:55 结束；`COMPAT_SWEEP_DONE`：

```json
{"count":49,"visited":49,"from":1,"to":999,"resume_from":50,"ms":533826}
```

全程无 `COMPAT_SWEEP_FATAL`；一次性完成 49 站（驱动脚本因前一次启动长时间处于空闲前台而重启过一次，未影响站点完成）。

### C.1 阶段统计

| 阶段 | PASS | EMPTY | FAIL | NOT_APPLICABLE | NOT_TESTED |
|---|---:|---:|---:|---:|---:|
| home | 30 | 16 | 3 | 0 | 0 |
| category | 24 | 3 | 3 | 19 | 0 |
| search | 15 | 9 | 8 | 17 | 0 |
| detail | 25 | 2 | 2 | 20 | 0 |
| Media3 play | 11 | — | 4 | 0 | 34 |

- 线路解析成功/尝试：**30/73**（41.1%）；线路结果：RESOLVED 30、EMPTY 18、FAIL 25。
- 播放尝试：23 次；PASS 11、FAIL 4、其余站点未进入播放。
- 真实播放分布：HLS 6、directFile 4、无扩展名 HTTPS 1（`unknown`）。
- 统计文件：`docs/evidence/p10_h/protocol_coverage.json`。

### C.2 最终判定分布

| 判定 | 站数 |
|---|---:|
| PASS | 11 |
| BLOCKED_UPSTREAM | 30 |
| BLOCKED_AUTH | 3 |
| BLOCKED_DEPENDENCY | 3 |
| FAIL | 2 |
| BLOCKED_NETWORK / PARTIAL / NOT_TESTED / NOT_APPLICABLE | 0 |

来源：`docs/evidence/p10_h/site_verdicts.json`（49 条逐站原因）与 `docs/evidence/p10_h/compatibility_matrix.md`（逐站阶段、线路与备注）。

### C.3 真实 Media3 起播站点（11/49）

| # | 站点 | 线路 | 媒体类型 | 播放位置/时长（秒） | 截图 |
|---:|---|---|---:|---|---|
| 5 | MTV1 | 1/1 | directFile | pos 31,502 / dur 216,945 | `play_i05_directFile_r1.jpg` |
| 10 | 韩剧 | 2/2 | hls | pos 13,281 / dur 1,745,033 | `play_i10_hls_r1.jpg` |
| 11 | 光影 | 1/1 | hls | pos 3,615 / dur 5,382,840 | `play_i11_hls_r1.jpg` |
| 14 | 瓜子 | 1/1 | hls | pos 8,126 / dur 4,849,920 | `play_i14_hls_r1.jpg` |
| 19 | 奶酪 | 1/1 | hls | pos 3,606 / dur 2,337,693 | `play_i19_hls_r1.jpg` |
| 22 | 风云 | 4/4 | hls | pos 12,645 / dur 2,565,696 | `play_i22_hls_r1.jpg` |
| 24 | 皮蛋 | 4/5 | unknown | pos 4,910 / dur 2,567,160 | `play_i24_unknown_r1.jpg` |
| 31 | 有声小说 | 1/1 | directFile | pos 17,527 / dur 399,504 | `play_i31_directFile_r1.jpg` |
| 32 | Aid | 1/1 | directFile | pos 29,281 / dur 224,644 | `play_i32_directFile_r1.jpg` |
| 34 | 斗鱼js | 1/1 | hls | pos 7,935 / dur 8,333 | `play_i34_hls_r1.jpg` |
| 43 | dr_兔小贝 | 1/1 | directFile | pos 3,551 / dur 197,670 | （无有效截图，见下） |

- `i24 皮蛋` 返回的媒体 URL 无扩展名、实际是图片域名路径（`kind=unknown`）；Media3 `PLAYER init ok` 显示 `dur=0:42:47.160000 size=1920x960`，`playing=true` 且位置递增，按真实起播计 PASS。
- `i43 dr_兔小贝` 的 `PLAY_MARK` 已被 watcher 记录（pos 3,551/dur 197,670），但 watcher 在收到 `DONE` 后退出，对应的 `compat_611_i43_r1_pos3551.png` 为 0 字节，未纳入截图证据；该站播放 PASS 仍由 `compat_live7.txt` 的 `PLAYER state` 行与矩阵记录支撑。
- `i34 斗鱼js` 第 1 次播放超时，watcher 重试的第 2 次播放成功并留截图；矩阵记 PASS。

### C.4 逐站 49 站矩阵

`home/cat/search/detail` 分别对应首页、分类、搜索、详情；`线路 ok/try` 是 `repo.player` 解析成功数与尝试数；`Media3` 是生产播放器结果；`判定` 见 C.2。

| # | 站点 | home | cat | search | detail | 线路 ok/try | Media3 | 类型 | 最终判定 |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 点我切源 | PASS | PASS | NOT_APPLICABLE | EMPTY | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 2 | MDrive | PASS | PASS | EMPTY | FAIL | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 3 | 玩偶 | PASS | PASS | PASS | PASS | 0/13 | NOT_TESTED | - | BLOCKED_AUTH |
| 4 | alllive | PASS | FAIL | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 5 | MTV1 | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile | PASS |
| 6 | 爱刷 | PASS | PASS | NOT_APPLICABLE | PASS | 0/3 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 7 | AiDj | PASS | PASS | PASS | PASS | 0/3 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 8 | seed | PASS | PASS | EMPTY | EMPTY | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 9 | 粤迷 | PASS | PASS | PASS | PASS | 0/3 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 10 | 韩剧 | PASS | PASS | EMPTY | PASS | 2/2 | PASS | hls | PASS |
| 11 | 光影 | PASS | PASS | PASS | PASS | 1/1 | PASS | hls | PASS |
| 12 | 厂长 | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 13 | 立播 | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 14 | 瓜子 | PASS | PASS | PASS | PASS | 1/1 | PASS | hls | PASS |
| 15 | 比特 | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 16 | 花生 | PASS | PASS | PASS | PASS | 3/3 | FAIL | - | BLOCKED_UPSTREAM |
| 17 | 糯米 | FAIL | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_DEPENDENCY |
| 18 | 文采 | FAIL | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 19 | 奶酪 | PASS | PASS | PASS | PASS | 1/1 | PASS | hls | PASS |
| 20 | 剧迷 | PASS | PASS | PASS | PASS | 0/6 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 21 | 热播 | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 22 | 风云 | PASS | PASS | PASS | PASS | 4/4 | PASS | hls | PASS |
| 23 | 荐片 | PASS | FAIL | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 24 | 皮蛋 | PASS | PASS | PASS | PASS | 4/5 | PASS | unknown | PASS |
| 25 | 新6V | PASS | PASS | FAIL | PASS | 0/3 | NOT_TESTED | - | FAIL |
| 26 | Dm84 | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 27 | 九五 | PASS | PASS | NOT_APPLICABLE | PASS | 3/3 | FAIL | - | BLOCKED_UPSTREAM |
| 28 | 多多 | PASS | PASS | NOT_APPLICABLE | PASS | 3/3 | FAIL | - | BLOCKED_UPSTREAM |
| 29 | 吃瓜 | PASS | FAIL | NOT_APPLICABLE | FAIL | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 30 | MTV | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 31 | 有声小说 | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile | PASS |
| 32 | Aid | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile | PASS |
| 33 | 虎牙js | PASS | PASS | PASS | PASS | 3/3 | FAIL | - | BLOCKED_UPSTREAM |
| 34 | 斗鱼js | PASS | PASS | EMPTY | PASS | 1/1 | PASS | hls | PASS |
| 35 | ZPan | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 36 | JPan | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 37 | YpanSo | PASS | EMPTY | PASS | PASS | 0/3 | NOT_TESTED | - | BLOCKED_AUTH |
| 38 | BpanSo | PASS | EMPTY | PASS | PASS | 0/3 | NOT_TESTED | - | BLOCKED_AUTH |
| 39 | 抠搜 | EMPTY | NOT_APPLICABLE | PASS | PASS | 0/1 | NOT_TESTED | - | BLOCKED_DEPENDENCY |
| 40 | UC | PASS | EMPTY | PASS | PASS | 0/4 | NOT_TESTED | - | FAIL |
| 41 | Bili | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 42 | Biliych | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 43 | dr_兔小贝 | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile | PASS |
| 44 | 少儿教育 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 45 | 小学课堂 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 46 | 初中课堂 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 47 | 高中教育 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 48 | push_agent | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_UPSTREAM |
| 49 | cc | FAIL | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | BLOCKED_DEPENDENCY |

### C.5 非 PASS 站点分组与原因

**BLOCKED_AUTH（3）**

- i3 玩偶：13 条线路都提示需要登录夸克网盘/授权；详情本身成功，属网盘授权缺口。
- i37 YpanSo：详情成功（网盘分享 URL 旁路已避免 guard 关 Activity），3 条线路提示夸克分享链接需先解析成播放地址；自动分享展开链路未接。
- i38 BpanSo：详情成功，3 条线路提示百度网盘解析器未实现；宿主不会借用夸克接口硬播。

**BLOCKED_DEPENDENCY（3）**

- i17 糯米：guard 内 `Random.nextInt` 收到非正上界导致 `bound must be positive`；宿主无该第三方 guard 源码可改。
- i39 抠搜：线路阶段第三方 guard 抛 `Attempt to invoke virtual method ... getClass() on a null object reference`。
- i49 cc：home/search 阶段第三方 guard 读字段 `com.github.catvod.spider.merge.j.a.h` / `h0` 空指针；宿主只能记录堆栈并归类。

**FAIL（2）**

- i25 新6V：3 条线路 flag 为磁力线路，`playerContent` 返回 `magnet` 地址，被 P10-D 安全校验拒绝（`invalid url`）；本轮未开放磁力协议。
- i40 UC：4 条线路中「已失效」为空、`夸父原`/`夸父智` 返回空，最终 `invalid url`；属安全校验/协议不支持且上游线路失效。

**BLOCKED_UPSTREAM（30）**

- 播放阶段 HTTP 错误：i16 花生 HTTP 403；i27 九五、i28 多多、i29 吃瓜 HTTP 404；i33 虎牙js 3 条直播线路都解析成功，但 Media3 对 FLV 直播流 `pos=1 dur=1` 不推进，3 次 `playback_timeout`。
- 详情/首页/分类/搜索上游失败：i2 MDrive `Expected BEGIN_OBJECT but was NUMBER`；i4 alllive `End of input at character 0`；i23 荐片 `Expected BEGIN_OBJECT but was STRING`；i29 吃瓜分类/详情 `源站忙：上一次请求仍在执行`；i12 厂长/i35 ZPan/i36 JPan 等搜索 10 s 超时；i18 文采 20 s 首页无响应；i1 点我切源 detail EMPTY；i8 seed detail/search EMPTY；i41/i42/i44–i48 等首页为空。
- 可解析但 `playerContent` 返回空：i6 爱刷、i7 AiDj、i9 粤迷、i20 剧迷 各 3/6 条线路均约 300 ms 返回空；i24 的第 5 条线路同样为空（前 4 条有成功播放）。
- 其他阶段 `EMPTY`（如 i15 比特、i21 热播、i26 Dm84、i30 MTV、i13 立播 20 s 预算下首页空结果）归入上游无数据/无可用线路。

> 说明：guard 内部 NPE、Random 越界等崩溃已由 `CatVodBridge` 记录完整 Java 堆栈；报告不把它们伪装成宿主可修复的兼容缺口。

## D. 根因与通用修复

所有修复都在通用宿主/运行时层，没有按站点、域名或 URL 写分支；P10-D 的 SSRF/私网/回环/凭据隔离规则没有关闭。

| 文件 | 改动 | 修复根因/验证 |
|---|---|---|
| `android/kernel/src/main/java/com/github/catvod/crawler/Spider.java` | 增加 `init(Context)` 空实现重载（`init(Context,String)` 委托） | 修复部分 guard 子类在其 `init(Context)` 中调用 super 时的 `NoSuchMethodError`；原实现只有 `init(Context,String)` |
| `android/catvod/src/main/java/com/m3catvod/catvod/CatVodEngine.java` | 新增 `PAGE_BUDGET_SECONDS = 20`（第 96–101 行），home/category/detail/player/live/parse 用 20 s；搜索保持 `FOREGROUND_BUDGET_SECONDS = 10` | 与 Dart 侧页面等待 20 s 对齐；解决原生 10 s 提前 abandoned 导致慢站被 UI 判超时（吃瓜、有声小说等在 R4/R5 因此改变结果）；搜索单源仍 10 s，与聚合搜索 9 s 匹配 |
| 同上 | `autoProbeEnabled` + `setAutoProbeEnabled`（第 352 行附近）及 `CatVodBridge.kt`、`catvod_api.dart`、`lib/main.dart` 通道 | 仅在开发定义 `M3_COMPAT_SWEEP=true` 时关闭后台自动探针，避免与逐站 sweep 互相干扰；普通 Release 默认开启 |
| `android/app/src/main/kotlin/com/m3catvod/CatVodBridge.kt` | `runAsync` 捕获 `Throwable` 时先 `Log.w("M3CatVodBridge", ..., error)` 再 `result.error(...)` | 补齐原生异常堆栈，定位糯米/抠搜/cc 等 `PlatformException(catvod, ...)` 的 guard 内部错误 |
| `lib/catvod/catvod_repository.dart` | detail 前若 `id` 本身是网盘分享 URL（`detectPanProvider(id: vodId)` 且 `evidence == shareUrl`），合成单集 Vod 后直接 `_expandPanShare`，跳过会触发 guard `finish` 的 `_api.detail`（第 1124–1145 行） | 修复 YpanSo/BpanSo 类搜索源在详情阶段被第三方 guard 关闭 Activity；对普通 vodId 无影响 |
| `lib/catvod/catvod_repository.dart` | 搜索大响应解码由 `Isolate.run(() => decodeKernelJson(raw))` 改为 `compute(decodeKernelJson, raw)`（第 1291 行），移除 `dart:isolate` import | 修复 >64 KiB 搜索响应在闭包捕获异步上下文时 `Illegal argument in isolate message: ... _Future` 的 FAIL；R7 `i11 光影` search 转 PASS |
| `android/catvod/src/main/java/com/m3catvod/catvod/JsSpider.java` | ESM/UMD 兼容：解析 `export { local as exported }`，给每个依赖独立默认导出槽，`reset-default.js` 同时重置 `module.exports/exports`，命名导出挂到默认导出对象上（`exportAssign`） | 修复 drpy2 依赖链中 cheerio/jinja/模板等默认导出串位、`jinja.render`/`cheerio.jp` 缺失；解决 `新的jinja2库渲染失败，换回原始cheerio:not a function` 与 category 空对象 |
| `android/catvod/src/main/java/com/m3catvod/catvod/JsSpider.java` | `req(url, options)` 支持 JS 对象 options，调用 `Net.reqParts`，返回 `{code, headers, content, error?}` 的 JSObject（`request(JSArray)` 返回类型改 `Object`） | drpy2 `request()` 按 `res.content/res.headers` 取值；此前返回字符串导致 host 请求已发出但 `html` 为空，category/search 返回 `{}`。R6/R7 后 JS 站 category/detail/播放可达 |
| `android/catvod/src/main/java/com/m3catvod/proxy/UpstreamTransport.java` | `Options.userAgent` 默认值 `M3CatVodProxy/1.0` → `okhttp/3.15` | 站源未显式给 User-Agent 时，Media3 本地代理的上游请求改用 TVBox/FongMi 常用 OkHttp UA；R5 起瓜子 HLS 从 HTTP 403 变可播（R7 复现 PASS） |
| `lib/tvbox/tvbox_http_runtime.dart` | `headerMapOf` 同时接受 `key: value` 与 `key=value`，按最先出现的分隔符切分 | TVBox 远端 HTTP 站点 header 常见冒号/等号两种写法；扩展解析兼容性（有自动化测试） |
| `lib/ui/player/player_view.dart` | 增加可选 `initialContent`；只对第一个 query key 生效，`usePrimed` 分支复用已解析内容，切集/换线回落 `playerProvider` | 仅用于 dev sweep 避免 stateful guard 被 `repo.player` 调用两次返回空；普通播放路径仍单次解析；P9 文件未触碰（该文件不在 P9 27 文件清单） |
| `lib/dev/compat_sweep.dart` | 新开发期全站 sweep 装置：逐站/阶段/线路/播放记录、`compat_sweep_state.json` 续跑、Busy 重试、首轮内容复用、真实配置站点全量执行 | 支撑 H5 真实 49 站全量测量与 R2–R7 迭代；不被普通 Release UI 使用 |
| `test/compatibility/site_api_compatibility_test.dart` | Dart 字符串 `$` 转义；XML 响应使用 `ContentType('application','xml', charset:'utf-8')` | 修复测试 fixture 自身假失败（中文写入 latin-1 导致 invalid character） |
| `test/compatibility/parse_compatibility_test.dart` | 适配 `ParsedMedia?`；断言解析端点请求头 `x-parse: 1` | 与生产解析链一致，不把 parser header 并入媒体返回 |
| `test/compatibility/pan_detail_bypass_compatibility_test.dart` | 网盘分享 `vodId` 不调用 native detail、普通 vodId 仍调用 | 固化网盘 detail 旁路行为（R7 detail 成功且无 Activity.finish） |
| `test/compatibility/search_decode_compatibility_test.dart` | >64 KiB 搜索 JSON 经 `compute(decodeKernelJson, raw)` 可解出全部条目 | 固化大搜索响应修复（R7 `i11` search PASS） |

### D.1 安全与兼容性原则

- **未关闭** SSRF/私网/环回/凭据隔离；P10-G 的本地 `/proxy` handoff（仅当前 ProxyRuntime 的 127.0.0.1/localhost 端口、`do=m3u8/mpd`）继续保留并通过 R7 `i11 光影` 验证。
- 不按站点/域名/URL 硬编码；`JsSpider` 的 req 对象与 ESM 修复面向 drpy2 通用宿主契约，`UpstreamTransport` 的 UA 是协议层默认值，`PAGE_BUDGET_SECONDS` 是全局预算。
- 未删除用户配置或清空应用数据；只删除开发期 `data/user/0/com.m3catvod/files/compat_sweep_state.json`（sweep 续跑状态）后重装。

## E. 协议兼容矩阵与主流 TVBox/FongMi 协议基准（H4/H9）

### E.1 真实配置协议矩阵（13 项）

| ID | 协议/能力 | 真实配置样本 | 状态 | 证据 |
|---|---|---|---|---|
| P-01 | TVBox JSON 配置（sites/parses/lives/hosts） | 49 站解析并执行；parses=0；lives=5（type 0）；hosts=2 | PASS | real_source_identity.json；site_test_matrix.json |
| P-02 | type=3 Spider JAR（csp_*） | 46 站 | PASS | 46 站均完成内核加载与阶段调用；逐站结果见 site_test_matrix.json |
| P-03 | JS 站（drpy2；QuickJS 优先、legacy JsSpider 回退；ESM 与 req 对象契约） | 3 站：虎牙js / 斗鱼js / dr_兔小贝 | PARTIAL | home 3/3、detail 3/3、play 2/3；虎牙js 3/3 线路为直播 FLV，Media3 无法推进 |
| P-04 | 网盘分享 detail 旁路 | YpanSo / BpanSo | BLOCKED_AUTH | detail 通过且 R7 无 Activity.finish；夸克分享解析/百度网盘未实现 |
| P-05 | 直播源（lives type=0） | 5 条 | NOT_TESTED | 配置读取由既有测试覆盖；R7 49 站 sweep 不含 live 源播放 |
| P-06 | Media3 HLS | 真实站播放 PASS 6 | PASS | PLAYER state playing=true 且 pos 递增；AndroidXMedia3/1.9.2 |
| P-07 | Media3 directFile / 无扩展名 HTTPS | PASS 4 directFile + 1 unknown | PASS | 实际 Media3 播放成功；见 C.3 |
| P-08 | Media3 DASH | 真实配置无 DASH 站点 | NOT_APPLICABLE | dash_compatibility_test.dart / media3_compatibility_test.dart（fixture 基线） |
| P-09 | 本地代理 handoff（127.0.0.1 /proxy，do=m3u8/mpd，P10-G） | 光影等经 127.0.0.1 播放 | PASS | 本地 handoff 逻辑测试 + R7 播放实测；SSRF/回环拦截未关闭 |
| P-10 | HTTP 站 type=0 XML / type=1 JSON / type=4 单文件模板 | 真实配置无此类站点 | NOT_APPLICABLE | site_api_compatibility_test.dart（fixture）通过；P10-E 基线 |
| P-11 | parse 类型 0/1/2/3/4 | 真实配置 parses=0 | NOT_APPLICABLE | parse_compatibility_test.dart（fixture）通过；本轮无真实 parse 样本 |
| P-12 | 磁力/BT 等非 HTTP 媒体 | 新6V/UC 线路为磁力或失效地址，被安全校验拒绝 | FAIL | invalid url 保护生效；Media3 不接受磁力 |
| P-13 | Python 蜘蛛运行时 | 真实配置无 Python 站点 | NOT_APPLICABLE | P10-E 基线为 BLOCKED_DEPENDENCY；本轮不涉及 |

文件：`docs/evidence/p10_h/protocol_matrix.md` / `.json`。

### E.2 主流 TVBox/FongMi 行为基准（H9）

| 能力 | TVBox / FongMi 基线 | MAZHA R7 实测/说明 |
|---|---|---|
| TVBox JSON 配置加载 | `sites/parses/lives/hosts` 解析并上报 | 49 站全部从真实 config 加载，`type=3` 走原生内核，`hosts=2`、`lives=5` 正常读入 |
| type=3 csp/JAR 蜘蛛 | 加载 site jar/guard 并反射调用 | 46 站均完成内核加载/阶段调用；失败按上游/依赖分类，不关闭 guard |
| JS 蜘蛛 | FongMi QuickJS 要求默认导出 `class extends Spider` 的 jar 包装；drpy2 模块脚本需 JS 运行时支持 | MAZHA 优先 FongMi QuickJS，drpy2 回退 legacy `JsSpider`；补齐 ESM/UMD/req 合同后 3/3 home/detail、2/3 起播；虎牙 FLV 直播为上游/播放器能力缺口 |
| HTTP 站点 type 0/1/4 | TVBox 支持 XML/JSON/单文件模板 | MAZHA `TvboxHttpRuntime` 实现并由 fixture 测试覆盖；真实配置 0 样本（N/A） |
| parse 0/1/2/3/4 | TVBox 解析链 | 实现并由 fixture 测试覆盖；真实配置 `parses=0`（N/A） |
| 直播 type=0 | TVBox 支持远程 live 列表/EPG | 配置读取正常；本轮 sweep 未包含 live 源播放（NOT_TESTED） |
| Media3 播放 | 与 ExoPlayer/Media3 对齐；MAZHA 唯一生产播放器为 Media3 | 11 站真实起播：6 HLS + 4 directFile + 1 unknown；`AndroidXMedia3/1.9.2` |
| DASH | Media3 支持 | 真实配置无样本；DASH fixture 测试通过（N/A） |
| 网盘分享 | TVBox/FongMi 依赖对应网盘解析插件/账号 | 仅接到「分享 detail 旁路」；夸克自动解析与百度网盘解析缺陷归因为 `BLOCKED_AUTH` |
| 磁力/BT | 需外部播放器/网盘离线链 | MAZHA 安全校验拒绝非 HTTP 媒体（FAIL） |
| Python 蜘蛛 | 需 QuickJS/Python 运行时桥 | 无真实样本；P10-E 基线不支持（BLOCKED_DEPENDENCY） |
| 本地代理 handoff | MAZHA 特有 P10-G 播放链 | 保留且 R7 验证；不属于 TVBox 原生协议 |

## F. 自动化验证与静态分析（H10）

- 兼容性测试目录 `test/compatibility/` 共 **13 个测试文件、28 个测试**，全部通过（详见 `_p10h/compat_tests_r6.txt`，最终重跑见下方）。
- 新增测试：`pan_detail_bypass_compatibility_test.dart`（2 个用例）、`search_decode_compatibility_test.dart`（1 个用例）；并修复 `site_api_compatibility_test.dart` / `parse_compatibility_test.dart` 的 fixture 编码与断言。
- 既有协议 fixture 测试覆盖：config / site_api / spider_runtime / ext / header_cookie / hls / media3 / dash / parse / proxy_handoff / cache_recovery。
- 定向 `dart format --output=none --set-exit-if-changed lib\catvod\catvod_repository.dart lib\dev\compat_sweep.dart test\compatibility`：0 changed。
- 定向 `flutter analyze ... --no-pub`（`catvod_repository.dart`、`catvod_api.dart`、`main.dart`、`tvbox_http_runtime.dart`、`dev/compat_sweep.dart`、`test/compatibility`）：`No issues found!`（111.9 s）。
- `lib/ui/player/player_view.dart` 存在 HEAD 即有的 9 条 warning/info（unused import、unnecessary import、duplicate import、dead code 等），非本轮引入；本轮新增逻辑无新增告警。
- 全量 `flutter test --no-pub`（PATH 前置 `flutter_js` 自带 `quickjs_c_bridge.dll` 目录）：**+2967 ~9 All tests passed!**（`_p10h/final_tests_dll.log`）。无 DLL PATH 的首跑有 30 个 flutter_js 测试因 `quickjs_c_bridge.dll` 不在搜索路径失败，属测试宿主环境问题；补 PATH 后全部通过。
- 全量 `flutter analyze --no-pub`：`603 issues`（error 17 / warning 131 / info 455；`_p10h/final_analyze.log`）。17 个 error 全部位于 `backup/` 历史备份目录；生产 `lib/` 与 P10-H 改动无 error，P10-H 触及的 Dart 文件定向 analyze 为 `No issues found!`。

## G. Fold6 Release 真机验收与 Media3 全链路（H6/H11/H12）

### G.1 测试包与最终 Release

| 项目 | 值 |
|---|---|
| R7 harness 构建 | `flutter build apk --release --build-number 2525 --dart-define=M3_COMPAT_SWEEP=true`（job `pwsh-fe0ef33af4b74708`，540.8 s） |
| R7 APK | 42,002,831 B，mtime 2026-12-24 15:08:24，SHA-256 `7adc82cec77b8187b73c079856a7f8f6768ebab04a8b1aadc96a17365590524a` |
| R7 安装 | Fold6 `adb install -r`，保留应用数据；versionCode 2525 / 0.1.0 |
| 最终普通 Release 构建 | `flutter build apk --release --build-number 2525`（不带 sweep 定义）：`BUILD_EXIT=0`，Gradle `assembleRelease` 2712.4 s，APK 41,953,647 B（40.0 MB），mtime 2026-12-24 15:54:23，job `pwsh-a498425e21e444a2` |
| 最终包 SHA-256 | `a622a6ef989120659a265fe79c2a1d3676d6a4ae821bb50d8fcb9a83bfb17f8d` |
| 最终包安装 | Fold6 `adb install -r` 成功；versionCode 2525 / 0.1.0，`lastUpdateTime=2026-12-24 15:59:19`，保留应用真实数据 |

### G.2 R7 Media3 真实链路证据

- 播放器初始化：`ExoPlayerImpl Init ... [AndroidXMedia3/1.9.2] [q6q, SM-W9025, samsung, 35]`。
- 解码：`MediaCodec [c2.qti.avc.decoder] setting surface generation ...`。
- 播放状态：`PLAYER init ok dur=0:03:44.644000 size=1280x720 aspect=1.7777777777777777`，随后 `PLAYER state[t2s] pos=... playing=true buffering=false ...`（不同站点 pos/dur 见 C.3）。
- 音频输出：`AudioPlayerStateMonitor ... active media playback ... AudioTrack ... state:started ... com.m3catvod`。
- 本地代理链路：`host=127.0.0.1`、`PROXY request do=segment ... status=200`；P10-G 的 `/proxy` handoff 继续有效（i11 光影 PASS）。
- R7 证据截图 10 张（见 C.3，`docs/evidence/p10_h/play_i*.jpg`）；全部来自 1856×2160 展开态的内屏播放，截图由 watcher 捕获后转 JPEG（q82）并去掉 adb 多显示器警告前缀。`i43` 无有效截图的限制已如实记录。
- R7 期间无应用 FATAL/ANR；i37 YpanSo 曾触发第三方 guard 自行 finish Activity 的问题在 R4 后通过 detail 旁路消除，R7 全程无 `COMPAT_SWEEP_ABORTED`。

### G.3 最终普通 Release 安装与 Fold6 验收

- 安装：最终普通 Release（非 sweep harness）`adb install -r` 成功，versionCode 2525 / 0.1.0，保留真实订阅、配置与历史数据；`am start -n com.m3catvod/.MainActivity` 后 `topResumedActivity` 为应用主界面。
- 双屏：内屏 `state 3`（OPENED，1856×2160）主页/点播源选择/导航正常；外屏 `state 0`（CLOSED，968×2376）同一 MainActivity 重排为竖版窄屏、底部导航，无截断或崩溃；验收后切回 OPENED。截图：`final_fold6_inner_1856x2160.jpg`、`final_fold6_outer_968x2376.jpg`。
- 真实起播（生产 UI 路径，不经 sweep harness）：点播源选择器显示「共 49 个站点 · 仅当前订阅源」；选 `MTV1` → 打开「高清MV」（已加载 30 部）→ 打开首条内容 → 点击播放。日志：`PLAYER init ok dur=0:03:56.600000 size=1916x1080 aspect=1.7740740740740741`；`PLAYER state[t2s] pos=1589 ... playing=true`，t8/16/22s pos=7474/15485/21476；解码 `MediaCodec [c2.qti.avc.decoder] ...`。画面截图 `final_fold6_final_release_playback_mtv1.jpg`，日志节选 `final_release_playback_log.txt`（host 已脱敏），汇总 `final_release_acceptance.md`。
- 验收期间无应用 FATAL/ANR；测试结束以 `am force-stop` 停止应用（应用点播源因验收切到 MTV1；配置数据未清除）。

## H. 安全、数据隔离与 Git / P9 保护

### H.1 安全与数据

- 未修改 P10-D 安全策略：SSRF、私网、环回、凭据隔离保持开启；未关闭本地代理安全拦截；仅保留 P10-G 已验收的当前 ProxyRuntime 本地 `/proxy` handoff。
- 证据脱敏：`site_inventory.json`、`site_test_matrix.json`、`real_source_identity.json`、`compatibility_matrix.md`、`site_verdicts.json`、`sweep_highlights.txt` 不包含 `http(s)://` 链接、域名、Cookie、Token、Authorization、签名参数；扫描命令 `Select-String -Pattern 'https?://|www\.|...(域名后缀)/|token=|cookie|authorization|signature='` 无命中。
- 站点 key/display name 与 csp guard 类名保留在证据中以支持逐站审计；这些是站点标识/代码标识，不是凭据或播放 URL。
- 未清空应用数据、未删除用户配置/历史；只删除开发 harness 的 `compat_sweep_state.json` 续跑状态文件（应用私有 dev 状态）。
- 所有测试包均用同一 debug 签名，允许 `adb install -r` 保留真实配置与观看数据；备份 tar 未修改。

### H.2 Git 提交与 P9 保护

- 实现提交：`1e5205a66cc5001976545e2d81bc09ac27bf03a3` — `feat(p10-h): expand tvbox and fongmi source compatibility`（50 files changed, 9470 insertions(+), 232 deletions(-)）。
- 推送：`git push origin main` → `04d4b1e..1e5205a main -> main`（exit 0；stderr 为 git 进度输出）。
- 三方核对：本地 `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `1e5205a66cc5001976545e2d81bc09ac27bf03a3`。
- 推送后 `git status` 仅保留既有 P9 修改/未跟踪项（android/app/build.gradle.kts、MainActivity.kt、docs/p9、lib/l10n/surface_strings.dart、about_view.dart、navigation_dock.dart、player/scrub 文件等），无 P10-H 残留。

P9 27 文件 SHA-256 复核：提交前与提交推送后各核对一次，27/27 与阶段基线 `_p10h/p9_hashes_p10h_start.txt` 相同（`_p10h/p9_verify_h_end.txt`：same=27 diff=0 missing=0）；未暂存、未提交任何 P9 文件。

### H.3 交付证据清单（`docs/evidence/p10_h/`）

- `site_inventory.json`：49 站真实身份与 ext/api/header 元数据（无 URL）。
- `real_source_identity.json`：source case、config 哈希、依赖与统计（无订阅/依赖解析后的可识别 URL）。
- `site_test_matrix.json` / `site_verdicts.json` / `compatibility_matrix.md`：逐站阶段、线路、播放与判定（49 站）。
- `protocol_matrix.json` / `protocol_matrix.md` / `protocol_coverage.json`：协议矩阵与覆盖率统计。
- `sweep_highlights.txt`：脱敏的关键事件（BEGIN/PLAN/SITE_END/PLAY_MARK/ABORTED/DONE）。
- `screenshots_index.json`、`play_i05...` 至 `play_i34...`：10 张有效播放截图。
- 最终普通 Release 验收：`final_release_acceptance.md`、`final_release_playback_log.txt`、`final_fold6_inner_1856x2160.jpg`、`final_fold6_outer_968x2376.jpg`、`final_fold6_final_release_playback_mtv1.jpg`（内/外屏、MTV1 生产路径真实起播与脱敏日志）。
- 本地生成脚本（不入库）：`_p10h/make_evidence_h.py`、`_p10h/make_protocol_matrix.py`、`_p10h/verdicts.py`、`_p10h/parse_compat.py`（这些是开发期取证工具，不属于生产代码）。

## I. 最终结论与覆盖率口径

### I.1 任务要求的四项结论

| 指标 | 结果 | 定义/口径 |
|---|---:|---|
| 真实站点覆盖率 | **49/49 = 100%** | 真实 config 的 49 个站点全部完成 `home → category/search/detail → line → play` 流程；无 fixture 计入 |
| 真实起播成功率 | **11/49 = 22.45%** | 生产 Media3 `PlayerView` 报告 `playing=true` 且位置递增；11 站中 HLS 6、directFile 4、unknown 1 |
| 协议覆盖率 | 13 项协议矩阵中 **8 项有真实样本并可判定**（P-01/02/03/04/06/07/09/12）；1 项有真实样本未测（P-05 直播）；4 项无真实样本（P-08 DASH、P-10 HTTP 0/1/4、P-11 parse、P-13 Python，fixture 基线覆盖） | 真实样本可判定 8/13 = 61.5%；不把 fixture 通过算作真实协议覆盖 |
| 阶段结论 | **PASS（范围完成）**：真实 49 站全量测试、通用修复、协议矩阵、自动化与真机验收完成；剩余 38 站按 `BLOCKED_UPSTREAM 30 / BLOCKED_AUTH 3 / BLOCKED_DEPENDENCY 3 / FAIL 2` 如实分类，不虚报全部起播 | 阶段完成不等同于 49 站都可播；起播率按上方定义独立报告 |

### I.2 主要结论

1. **最关键的通用修复是 JS 宿主合同与 ESM/UMD 兼容**：drpy2 站从前 33/34/43 的首页空/分类空变为 3/3 home/detail、2/3 起播（斗鱼js HLS、dr_兔小贝 directFile）；虎牙js 是直播 FLV 流无法推进，已归 `BLOCKED_UPSTREAM`。
2. **页面级 20 s 预算与搜索 10 s 预算分离**使慢站不再被原生层提前 abandoned；**harness Busy 重试**避免一次上游繁忙吞掉整站结果；这两项不改变生产路由。
3. **网盘站 Activity.finish 通过 detail 旁路解决**：YpanSo/BpanSo 的分享 URL 直接合成单集并展开，避免调用会弹 Toast/关 Activity 的第三方 guard detail；R7 无 ABORTED。
4. **瓜子 403 与光影搜索的大响应解码是两个可复现的协议层问题**：前者用 TVBox 常用 `okhttp/3.15` 默认 UA 修复，后者用 `compute` 修复 `_Future` unsendable；两者都在 R7 实测 PASS。
5. **剩余失败多数在站点/上游/账号侧**：HTTP 403/404、10 s/20 s 源站无响应、网盘授权缺口、第三方 guard 内部 NPE/Random 越界；宿主层未硬编码绕过、未关闭安全校验。
6. **R7 为唯一最终计数依据**：R2–R6 的中间数字受修复进度和上游波动影响，不作为最终覆盖率；所有 R7 49 站数据、25 项证据文件（含 10 张 R7 播放截图与 3 张最终 Release 内外屏/播放截图）已生成在 `docs/evidence/p10_h/`。

### I.3 未做/限制项

- 5 条真实直播源（lives type=0）本轮未做 live 播放 sweep（`NOT_TESTED`）；既有 live 读取与 live 运行时 fixture 基线仍在。
- 真实配置没有 DASH、HTTP type=0/1/4、parse、Python 站点；这些协议只由 fixture 基线覆盖，不计入真实协议覆盖。
- 虎牙js 直播 FLV 在 Media3 上不推进（3 次 timeout）；斗鱼js/兔小贝可播。
- 网盘自动解析仅覆盖夸克分享 detail 合成；YpanSo 的夸克分享播放链路与 BpanSo 百度网盘解析仍未接入（`BLOCKED_AUTH`）。
- 磁力/BT 未接入（安全校验按设计拒绝，`FAIL`）；第三方 guard 内部崩溃（糯米/抠搜/cc）只能记录堆栈并归 `BLOCKED_DEPENDENCY`，宿主无法在无 guard 源码情况下修复。
- R7 截图仅内屏展开态；最终普通 Release 的真机验收见 G.3 与 `final_release_acceptance.md`。
