# MAZHA-P13-R3 通用网盘 Provider 授权 / 会话 / Spider 播放恢复报告

- 日期：2026-12-28
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 开工基线：`3c2f48b784002cd96ccef69e406c7ae47dba141f`（P13-R2）
- 代码提交：
  - `1537af9962b961aee082ce88d5806b199cbd2c9c` — `feat(p13-r3): native Guard session bridge and Spider interaction lifecycle`
  - `251604abdb0c122f7e6c704127b0a930bf5a5eef` — `feat(p13-r3): unify pan provider identity and session persistence`
  - `8d61f13127f4d08f36ee68bb3560fa5e9e32567c` — `feat(p13-r3): recover playback after Spider interactions`
- 真机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15，内屏 1856×2160，设备序列号 `RFCX61NMQQM`，PID 以当次日志为准）
- 最终验证构建：versionCode `2557`，versionName `0.1.0`，Release APK 40.5 MB
- 证据目录：`docs/evidence/p13_r3/`

## 1. 总体结论

**总体：PARTIAL。**

本轮完成了通用 Provider 身份/会话基础层、百度双 STOKEN 根因修复、UC 电视端 OAuth 接入、Spider 交互感知的 20s/25s 预算恢复，并在 Fold6 上完成了百度、UC（2552 构建）、夸克、以及真实 QuickJS `host.dialog` 夹子的真机播放闭环。**没有**完成的通用能力边界（阿里云盘/115 真实验证、多账号真机切换、复杂 Spider 交互与 `openWeb`、取消/断网/前后台/外屏、普通影视源系统性回归）均按未验证处理，未用单元测试或 Mock 结果替代。

| 判定项 | 结论 | 依据摘要 |
|---|---|---|
| A. 百度扫码及凭据持久化 | **PASS** | 2554 真扫码 → passport/pan 双域 STOKEN → 校验通过 → 加密持久化 → Read Back；force-stop 重启账号仍为已登录；2555/2557 真实播放起播 |
| B. UC 优汐搜搜真实授权与播放 | **PASS**（真机在 2552 构建，最终 2557 未重做真扫码） | 真实 UC TV OAuth 授权、Token/Cookie 注入、两个不同资源（581781974 / 504686936 字节）的 Media3 起播；2557 受影响组自动化测试通过 |
| C. 夸克 Guard 播放与回归 | **PASS**（线路级 412 复测未覆盖） | 2555、2557 真机 Guard Cookie 注入 → 回环代理 → Media3 起播；2557 使用「夸父原1」 |
| D. Provider 通用身份识别 | **PASS**（模型与 Guard 注册表集成；真实站源覆盖见 G） | 证据优先级、冲突/未知不伪造、Guard 解析器注册表读取；15 项身份测试通过 |
| E. 多账号和会话隔离 | **PARTIAL** | 有账号契约、过期、读回、UC TV 独立槽位与测试；未做真机多账号切换、跨 Provider 污染实操 |
| F. Spider 通用交互与原始任务恢复 | **PARTIAL**（核心 dialog 路径 PASS） | 真实 JS 单文件源打开 `host.dialog`，等待 34s 后确认，原任务无需重选恢复并起播；复杂交互、`openWeb`、验证码、Spider 二维码未做真机覆盖 |
| G. 通用代理与 Media3 播放 | **PARTIAL** | 夸克/百度/UC 的真实代理、真实 URL 与 Media3 起播已验；HTTP 票据安全回归与 HLS 夹具通过；阿里/115 与全部 URL 形态未验证 |
| H. 其他 Provider | **NOT TESTED** | 阿里云盘真实分享、115 真实分享未做真机授权/播放；仅契约与自动化测试 |
| I. 普通影视源回归 | **PARTIAL** | 玩偶哥哥首页/搜索/详情/播放正常；未独立验证普通直链订阅源，未系统覆盖其他聚合源 |
| J. P9 保护 | **PASS** | 27 个受保护文件最终 SHA-256 全部一致（27 MATCH / 0 DIFF），未暂存/提交 |
| K. 自动化测试 | **PASS**（范围内） | P13 相关 56 项、扩展组 163 项、代理/播放/云盘回归 134 项、Java 自测 41+141 断言通过；全库 analyze 0 error、80 warning、286 info（既有告警） |
| L. GitHub 推送 | **PASS**（推送后核对记录见 `docs/evidence/p13_r3/github_sync.txt`） | 代码提交与本报告独立提交后推送；三方核对 `HEAD = origin/main = remote refs/heads/main` |

**最终验收按任务书十三节：** A/B/C/D 通过；E/F/G/I 为 PARTIAL；H 未测试；J/K 通过；L 推送后通过。总体不能因 A-C 通过就判定“通用能力完成”。

## 2. 基线与 P9 保护

- `HEAD`、`origin/main`、远端 `refs/heads/main` 开工时均为 `3c2f48b784002cd96ccef69e406c7ae47dba141f`。
- 开工时工作区已有 P9 用户 WIP 与无关 P10 文件；本阶段未运行 `git reset --hard`、`git checkout` 覆盖、`git clean -fd`、`git add -A`、`git add .`。
- P9 27 文件基线哈希保存于 `docs/evidence/p13_r3/p9_baseline_hashes.txt`；提交前再次核对得到 `27 MATCH, 0 DIFF`，记录于 `docs/evidence/p13_r3/p9_protected_sha256_final.txt`。
- 涉及 `WindowManager` 兼容问题时，修复放在非 P9 的 `WindowAddProbe.kt`，没有修改 P9 保护清单内的 `MainActivity.kt`。P9 的 `MainActivity.kt` 现有 WIP 修改完整保留在未暂存工作区。

## 3. 核心实现

### 3.1 百度扫码保存失败根因与修复

根因不是加密或数据库，而是**百度 passport 域与 pan 域分别签发同名但不同值的 STOKEN**，网盘接口只认 pan 域 STOKEN；原流程只拿到 passport STOKEN 并把 `/disk/main` 的 302 当作异常吞掉，最终 `gettemplatevariable` 返回 `errno=-6`，UI 误报为“保存失败”。

修复内容：

- `M3CatVod/lib/tvbox/tvbox_http_runtime.dart`：`TvBoxHttpClient.request` / `_send` 增加 `followRedirects` 开关；关闭时返回 3xx 响应、`Location`、响应体与响应头，不改变其他站点的默认重定向行为。
- `M3CatVod/lib/catvod/pan_qr_http.dart`：`TvBoxPanQrHttp` 逐跳调用受保护客户端并设置 `followRedirects: false`，自行处理 3xx、吸收每一跳 Set-Cookie；修复原来 302 被客户端抛 `HttpException` 后 enrich 失败的问题。
- `M3CatVod/lib/data/native_pan_qr.dart`：
  - 换票请求使用 `u=https://pan.baidu.com/disk/home`，补齐 `tt`、`time`、`alg=v3`；
  - 换票合并后移除 passport STOKEN，随后访问 `pan.baidu.com/`（跟随 302）与 `pan.baidu.com/disk/home`，按响应 Set-Cookie 取得 pan STOKEN；
  - `_baiduEnrich` 只吸收本次请求前后变化的 cookie（`beforeJar`/`jarDelta`），避免旧 passport STOKEN 回流；仅在仍无 STOKEN 时回退 `api/loginStatus`。
- `M3CatVod/lib/catvod/baidu_session.dart`：会话探测继续使用 `BDUSS + STOKEN + PTOKEN`；成功保存前必须真实请求 `gettemplatevariable` 得到 `errno=0`。
- 参考实现：MediaFans 的 `BaiduQRLogin` 文档明确记录“两个 STOKEN 坑”，本次按同一协议在 App 中实现域感知 Cookie 获取，不引入外部第三方依赖。

保存链路另外统一了阶段与错误分类：

- `M3CatVod/lib/data/pan_credential_save.dart`：`validate_rejected`、`validate_unknown`、`persist`、`readback` 四类阶段；写入后必须 Read Back 且值相等才算成功；错误日志只记录类型，不打印凭据原文。
- 保存失败不会再被包装成笼统“保存失败”。

### 3.2 Provider 身份与通用会话层

- `M3CatVod/lib/catvod/pan_identity_resolver.dart`：
  - 汇总 `providerId/providerName/displayName/sourceId/sourceName/sourceLineName/shareUrl/shareProtocol/resolverType/credentialProviderId/authMethod/sessionType/accountId/sourceMetadata`；
  - 证据顺序：分享 URL/协议 → 上游元数据 → Spider/Guard 真实解析器 → 别名辅助；
  - 多个来源冲突返回 `conflict`，无证据返回 `unknown`，不静默回退夸克；
  - `toSafeJson()` 不输出 Cookie/Token/Header 值。
- `M3CatVod/lib/catvod/guard_pan_registry.dart` + 原生 `CatVodEngine.guardPanLineMap`：
  - 读取 Guard 自己的 `Cloud_quark/Cloud_uc/Cloud_ali/Cloud_baidu` 注册表，形成 `provider → 线路名前缀`；
  - 只接受带数字槽位后缀的线路名，不以中文家族名或站源名猜测 Provider。
- `M3CatVod/lib/catvod/pan_account_store.dart`：五家 Provider 契约之外的读写拒绝；账号按 provider 隔离并支持过期时间；活动账号过期后不读出旧凭据，优先未过期账号。
- `M3CatVod/lib/catvod/uc_tv_auth.dart` / `M3CatVod/lib/data/uc_tv_qr.dart`：UC 电视端单独 OAuth（二维码签名请求、POST 换 token、refresh 轮换、固定 32 位十六进制 device id、HTTPS + 主机白名单），Token 与 Cookie 分槽保存。
- `M3CatVod/lib/catvod/catvod_repository.dart`：接入身份解析、Guard 线路表、UC TV 会话同步（`_syncGuardPanToken`、`_prepareUcTvGuardSession`），不把 UC Cookie 发往百度，也不把百度凭据当夸克使用。
- `M3CatVod/lib/catvod/catvod_api.dart` 与 `CatVodBridge.kt`：增加 `setPanToken`、`guardPanLineMap`、`spiderHostStatus` 通道；所有对外摘要只暴露长度/键名/布尔状态。

### 3.3 Spider 交互与原始任务恢复（P13-R3-E）

发现并修复了两层独立超时：

1. Dart `playerProvider` 原 `.timeout(25s)` 会在原生 `host.dialog` 120s 生命周期内提前失败；
2. 原生 `CatVodEngine` 的 `PAGE_BUDGET_SECONDS = 20` 与调度器 20s 预算会在用户尚未确认时放弃等待并显示“源站 20 秒没有响应”。

实现：

- `M3CatVod/lib/catvod/spider_interaction_wait.dart`：
  - `awaitWithSpiderInteractions` 默认普通 25s、交互 150s、400ms 轮询；
  - 轮询原生脱敏状态，进入交互时只延长一次预算（持续交互不会无限续期）；
  - 交互关闭后恢复普通预算；超时调用 `onTimeout('timeout')` 并以 `TimeoutException('播放解析超时')` 失败；状态通道异常不影响播放结果。
- `M3CatVod/lib/catvod/playback_recovery.dart` / `pending_playback.dart`：
  - 状态机支持 `waitingAuth/waitingQr/waitingUserConfirm/interactionPending/resuming/resolving/playable/failed/expired/cancelled`；
  - 保存来源、线路、选集、分享 URL、Provider 身份、交互 Session、任务 ID 等原始上下文；
  - 等待交互期间禁止被普通新加载覆盖，官方网盘授权等待不能被 Spider finish 提前恢复。
- `M3CatVod/lib/providers/catvod_providers.dart` / `player_view.dart`：
  - 播放改用交互感知等待器；
  - 播放页按 `authId` 统一处理五家与 `ucTv`；交互结束后恢复原请求；保留 pending 缺失失败分类。
- 原生：
  - `SpiderHostService` 增加 dialog/openWeb 生命周期、`webFlows`、`finishWebInteraction`、脱敏 `status()`（`dialogs/dialogId/hasQrcode/busy/webFlows/interaction`，不含 QR/输入/URL 内容）；
  - `SpiderDialogSession.hasQrcode()`；`SpiderHostPresenter.openWeb(interactionId, options)` 默认兼容旧实现；
  - `CatVodBridge` 新增 `spiderHostStatus`；`SpiderHostUi`/`SpiderWebActivity` 传递并关闭 interactionId；
  - `SpiderTaskScheduler` 增加 `call(..., keepWaitingWhile, maxSeconds)`，交互活跃时暂停普通预算，交互关闭继续使用剩余预算；无交互时保持原行为；测试覆盖暂停、恢复和硬上限；
  - `CatVodEngine` 新增 `INTERACTION_BUDGET_SECONDS = 150`，`player` 使用交互预算；普通页面解析预算不变。
- Android 15 弹窗兼容：
  - `WindowAddProbe.ENABLED` 设为 `false`，避免只读 WindowManager 代理在 Android 15 `Dialog.<init>` 被强转 `WindowManagerImpl` 导致 `ClassCastException`；P9 文件 `MainActivity.kt` 未改。
- 交互夹子真机验证：
  - 真实 QuickJS/FongMi 单文件 JS（夹具存档 `docs/evidence/p13_r3/spider_e2e_fixture.js`，本轮以 `_p13/e2e_dialog_spider.js` 经本地 HTTP + `adb reverse tcp:18080` 加载）通过 UI 导入为「单文件站源」，`p13_e2e`；
  - 其 `playerContent` 调用真实 `this.dialog(...)`，要求用户点击“继续播放”后返回原任务播放 Apple HLS；
  - 验证后已删除设备中的单文件源并停止测试服务器，不把测试夹具留作产品依赖。
  - 复现要点：在夹具目录启动静态 HTTP 服务（端口 18080），执行 `adb reverse tcp:18080 tcp:18080`，在「订阅源 → 导入 JS」填入 `http://127.0.0.1:18080/spider_e2e_fixture.js`；仅用于 E2E，生产路径不依赖该服务器或夹子。

## 4. 真机证据（脱敏）

### 4.1 百度

- 扫码持久化（2554，`docs/evidence/p13_r3/baidu_2554_scan_persist.log`）：
  - `PAN QR baidu exchange status=200 ...`
  - `PAN QR baidu enrich host=pan.baidu.com path=/ status=302 ... keys=STOKEN ... stokenChanged=true`
  - `PAN QR baidu enrich host=pan.baidu.com path=/disk/home status=200 ...`
  - `PAN QR validate provider=baidu valid=true`
  - `PAN QR persisted provider=baidu` / `PAN QR saved provider=baidu`
- force-stop 重启后账号页仍显示百度「已登录」：`docs/evidence/p13_r3/baidu_after_restart_2554.png`。
- 真实分享读取：`baidu_share_list_2554.png`。
- 2555 真实播放：`docs/evidence/p13_r3/baidu_2555_guard_play.log`、`baidu_2555_guard_media.log`、`baidu_guard_play_2555.png`。
- 2557 回归：`docs/evidence/p13_r3/baidu_2557_regression.log`、`baidu_2557_regression.png`。关键日志：
  - `pan cookie ready provider=baidu len=1249 ...`
  - `guard baidu cookie injected ... zH.len=1249 bduss=true stoken=true`
  - `player[玩偶] -> 530B ... host=ip,port=6678,ext=mkv,len=140`
  - `guard proxy check ... match=true`
  - `ExoPlayerImpl Init ... [AndroidXMedia3/1.9.2]`
  - `PLAYER_STATE_STARTED`
  - 截图为实际影片画面（暗色星空/光点）。

### 4.2 UC 优汐搜搜（2552 构建，同设备）

- 授权与注入证据：`docs/evidence/p13_r3/uc_2552_verify.log`
  - `pan token ready provider=uctv len=608`
  - `guard uc cookie injected site=UuSsGuard real=UuSs ... N=优汐智1 F5.access=239 F5.refresh=239 F5.device=32`
  - `player[UC] -> 1022B ... host=yun.cn ... len=444`
  - `ROUTECTX stage=PLAY site=UC ... flag=优汐智1`
  - `ExoPlayerImpl ... [AndroidXMedia3/1.9.2]`
- 两个不同资源：脱敏摘录 `docs/evidence/p13_r3/uc_2552_two_resources.log` 显示两次播放的媒体长度分别为 `len=581781974` 与 `len=504686936`，均 HTTP 206、video/mkv，且两次都是 `flag=优汐智1`、`site=UuSsGuard real=UuSs` 与 Media3 起播；截图 `uc_play_2552.png`、`uc_second_2552.png`。
- 条件说明：真机扫码/授权为 2552 构建；最终 2557 构建未重新进行 UC 真扫码，UC 授权与注入逻辑已由 `p13_r3_uc_tv_auth_test.dart` 等 163 项组覆盖。报告不把 2557 未复测包装为 2557 真扫码通过。

### 4.3 夸克 Guard 回归

- 2555（`quark_2555_regression.log`）与 2557（`quark_2557_regression.log`、`quark_2557_media3.log`、`quark_2557_regression.png`）均验证：
  - `pan cookie ready provider=quark ...`
  - `guard quark cookie injected ... valid=true`
  - `player[玩偶] -> ... host=ip,port=6678 ...`
  - `guard proxy check ... match=true`
  - `ExoPlayerImpl ... Media3/1.9.2` 与真实播放画面。
- 2557 测试样本为玩偶「饥饿游戏：收获日出」的「夸父原1」；「夸父智」特定 412/空直链问题本轮未获得独立复现证据，不声称已修复所有 412 线路。

### 4.4 Spider 交互恢复 E2E（2557）

- 日志：`docs/evidence/p13_r3/spider_e2e_2557.log`
  - `SPIDER wait task=auto-97 key=file_e2e_dialog_spider interaction=1 paused_at_left=19999ms`
  - 等待 30s 以上后弹窗仍在（`spider_e2e_2557_dialog_30s.png`）；上一版 2556 在 20s 会被 `state=abandoned ... budget=20s` 打断，修复后未再发生。
  - 用户点击「继续播放」后：`SPIDER life task=auto-97 ... state=completed ... run=34127ms ... result=ok`
  - `player[file_e2e_dialog_spider] -> ...`；`ROUTECTX stage=PLAY ...`；`ExoPlayerImpl Init ... Media3/1.9.2`；`PLAYER_STATE_STARTED`
  - 截图 `spider_e2e_2557_playing.png` 为 Apple HLS 测试图与时间码，证明原任务未重新搜索/选线路而直接恢复并起播。
- 观察到的 UI 质量问题：原生 `AlertDialog` 黑色背景与深色正文对比度偏低（`spider_e2e_2557_dialog_30s.png`），属于后续 UI 打磨项，不影响交互机制。

## 5. 测试矩阵与未验证范围

| 维度 | 样本 | 授权/注入 | 恢复 | 真实播放 | 结论 |
|---|---|---|---|---|---|
| 夸克 | 玩偶「夸父原1」 | Guard 真机 | — | 2555/2557 PASS | C PASS（线路级 412 未复测） |
| 百度 | 玩偶「嘟嘟无限3/4」 | 2554 真扫码 + 2555/2557 注入 | — | 2555/2557 PASS | A PASS |
| UC | 优汐搜搜「优汐智1」 | 2552 真扫码 + Token/Cookie | — | 2552 两个不同资源 PASS | B PASS（最终 2557 未重扫码） |
| 阿里云盘 | 真实分享 | 未测试 | — | 未测试 | H NOT TESTED |
| 115 | 真实分享 | 未测试 | — | 未测试 | H NOT TESTED |
| 玩偶哥哥 | 首页/搜索/详情/播放 | Guard 已验证 | — | 2557 PASS | I（该源 P13 路径）PASS |
| 优汐搜搜 | UC 线路 | 2552 验证 | — | 2552 验证 | B 范围内 PASS |
| 盘搜四 | 线路 | 未测试 | — | 未测试 | G NOT TESTED |
| 普通影视源 | 直链/普通订阅 | — | — | 未独立复测 | I PARTIAL |
| Spider 交互夹子 | 单按钮 host.dialog | — | 34s 等待后自动恢复 PASS | Apple HLS Media3 PASS | F 机制 PASS，复杂交互未覆盖 |

未完成真机场景（均未冒充通过）：

- 多账号切换、跨 Provider 凭据污染实测；
- 授权取消、过期重授权、网络中断恢复、前后台切换、Fold6 内外屏切换（本轮主要在展开内屏操作）；
- Spider 二维码 / 输入表单 / `openWeb` / 验证码 / 多按钮复杂 dialog；
- 阿里云盘、115、盘搜四、普通直链订阅源的完整链路；
- 夸克「夸父智」412 与空直链的逐线路复测。

## 6. 自动化测试与静态分析

所有命令在 `M3CatVod` 目录下执行（Dart/Flutter 路径为 `D:\dev\flutter\bin\flutter.bat`）。

- P13 新增/相关 8 个测试文件（expanded）：`+56 All tests passed!`（`docs/evidence/p13_r3/test_p13_expanded.log`）
  - Provider 身份：单一证据、分享/解析器一致与冲突、scheme/元数据/别名、UNKNOWN/UNSUPPORTED、完整 Identity 与 auth/session 字段、站源名不参与身份、`quark_tv` 槽位归一；
  - Guard Pan Registry：非 Guard/畸形输出不猜 Provider，拒绝无数字槽位前缀；
  - 账号契约：五家之外拒绝、过期账号不读旧凭据、无过期优先、过期活动账号不污染旧槽；
  - 凭据保存：真实读回一致才算成功、校验拒绝/未知分类、持久化异常/读回缺失分类、脱敏摘要；
  - 百度 QR 流：响应体/Set-Cookie 合并、pan 首页 STOKEN、同名去重、旧 STOKEN 不带入、错误阶段传递、关闭自动重定向保留 302+Set-Cookie；
  - UC 电视端：签名二维码、POST 换票、refresh 轮换、probe 未知不当登出、稳定设备 ID、损坏会话报错、非法域名拒绝；
  - 播放恢复：加载→授权→二维码→恢复→解析→可播，等待态不可被覆盖、不可跳过恢复、取消不自动恢复、上下文脱敏；
  - Spider 交互等待：原生状态映射、交互暂停普通预算、关闭恢复、持续交互超时、通道异常不影响结果、状态机映射与防提前 finish。
- P13 受影响 16 文件组：`+163 All tests passed!`（`docs/evidence/p13_r3/test_p13_group_2557.log`）
- 代理/播放/云盘回归组（P11/P12/P10 等）：`+134 All tests passed!`（`docs/evidence/p13_r3/test_proxy_playback_cloud_regression.log`）
- 原生 JVM 自测（JDK 21）：
  - `SpiderTaskSchedulerSelfTest`：`all 41 assertions passed`（`docs/evidence/p13_r3/selftest_scheduler_2557.log`），含交互暂停预算、恢复、硬上限与日志断言；
  - `SpiderHostServiceSelfTest`：`ALL PASSED (141 checks)`（`docs/evidence/p13_r3/selftest_spiderhost_2557.log`），含 status 脱敏、webFlows 生命周期、失败 openWeb 清理。
- 原生编译：`gradlew :app:compileDebugKotlin :app:compileDebugJavaWithJavac --console=plain` → `BUILD SUCCESSFUL`（`docs/evidence/p13_r3/gradle_2557_compile.log`）。
- Release 构建：`flutter build apk --release --build-number 2557` → `√ Built build\app\outputs\flutter-apk\app-release.apk (40.5MB)`（`docs/evidence/p13_r3/build_2557.log`）。
- 静态分析：
  - `flutter analyze --no-pub lib`：366 条，0 error / 80 warning / 286 info，退出码 1（仅因既有 warning/info）；记录 `docs/evidence/p13_r3/analyze_lib_full.log`；
  - 22 个 P13 触及 Dart 文件：10 条、0 error，记录 `docs/evidence/p13_r3/analyze_p13_touched.log`；其中 `playback_recovery.dart:397` 的 `prefer_initializing_formals` 是既有构造告警，`player_view.dart` 的未使用/重复 import、dead code、未引用 `_openEpisodeSheet` 等为未触碰行既有告警，未在本次顺手改动以控制范围。
- 说明：没有将真实设备证据与单测/Mock 结果混合统计；本轮未单独运行仓库全部测试文件，仅运行上述受影响组与自测。

## 7. 已知限制与后续建议

1. Spider 通用交互只真机验证了 `host.dialog` 单按钮用户确认；`openWeb`、二维码、多输入、验证码、第三方站源复杂交互与取消路径需继续在真实源上验收。
2. 多账号真机切换、过期会话重新授权、取消授权、网络中断、前后台/外屏/折叠、并发播放请求的人工验收尚未执行。
3. 阿里云盘、115、盘搜四、普通直链订阅源缺乏本轮真机证据；应补齐后再谈“全 Provider PASS”。
4. 夸克「夸父智」412/空直链未拿到修复后的线路级证据；需要复测并区分上游拒绝、Header、Cookie、代理签名与请求方法。
5. 原生弹窗深色对比度偏低，建议后续在 `SpiderHostUi` 中按 MAZHA 主题标准化 AlertDialog 外观；这是 UI 打磨，不与本阶段交互机制混合。
6. 代码静态分析仍有 80 个既有 warning 与 286 个 info；本轮 P13 改动无 analyzer error，但建议后续单独做清洁批次。

## 8. 提交与推送

- 本轮三个代码提交均为独立审查的显式文件提交，不包含 P9 保护文件，也未包含无关 P10 文档/测试。
- 文档与证据提交：`bba94bc4f2d59e5956a3cb75b8fe4f8faa092129`（报告 + `docs/evidence/p13_r3/` 共 37 个文件；因 `.gitignore` 的 `*.log` 规则，20 个证据日志用 `git add -f` 显式加入）。
- 推送后同步证据：`docs/evidence/p13_r3/github_sync.txt`（记录三方一致结果：推送 bba94bc 后 `git rev-parse HEAD`、`git rev-parse origin/main` 和 `git ls-remote origin refs/heads/main` 均为 `bba94bc4f2d59e5956a3cb75b8fe4f8faa092129`）。
- 本次同步证据与报告更新后再做一次文档提交和推送，最终本地 HEAD 与 origin/main 的三方一致结果在收尾消息与仓库日志中核对；P9 27 个保护文件保持 `27 MATCH, 0 DIFF`。

L 项最终以推送后核对结果为准：`git rev-parse HEAD`、`git rev-parse origin/main` 与 `git ls-remote origin refs/heads/main` 必须一致。
