# MAZHA P10-G 真实用户点播源故障修复报告（R1）

- 任务：`MAZHA-P10-G REAL USER VOD SOURCE ISSUE RESOLUTION R1`
- 日期：2026-12-24（Asia/Shanghai）
- 仓库 / 分支：`https://github.com/zuopie2024/MAZHA.git` / `main`
- 基线提交：`82bafddf7c26e4077ff25f164c46d35a47eaf9ac`（开工时本地 `HEAD` = `origin/main` = `git ls-remote origin refs/heads/main`，实测一致；P10-F）
- 设备：SM-W9025（Galaxy Z Fold6），Android 15（API 35），序列号 `RFCX61NMQQM`，出厂风格系统 + Magisk root（仅取证/核对使用）
- 最终结论：**PASS**（真实用户点播源全链路可用；修复前同一路径 2/2 次在 Dart 预检阶段被拦截，修复后 Fold6 Release 真实起播、音频/视频轨、进度增长、折叠切换与重复播放连续）
- 备注明细：源地址、站点名、守护扩展标识、上游 host 等敏感字面量均做掩码（`<redacted>`、`光*`、`csp_T4G***`）；原始日志与备份仅留在本地 `_p10g`，未入库。

| 验证项 | 结论 |
|---|---|
| 真实源读取/固定身份 | PASS |
| 修复前故障复现（真实源、原操作路径） | PASS（2 次独立起播均同一错误，另重试重进仍失败） |
| 根因定位（含逐层排除） | PASS |
| 通用修复（Dart，无站点/域名/端口硬编码） | PASS |
| 新增自动化（Fixture） | PASS（18/18） |
| 静态分析（改动文件） | PASS（No issues） |
| Fold6 Release 真机同源回归 | PASS（真实画面 + 音频 + 进度） |
| 折叠内外屏连续性 | PASS（系统 DeviceStateManager 切换，非人工物理合盖） |
| 重复播放 / 离线冷启动 / 网络恢复 | PASS |
| 线路切换 | NOT TESTED（本轮未确认到多线路入口） |
| P9 27 文件保护 | PASS（27/27 哈希一致，无 P9 改动进入本次提交） |

## A. 开工基线

### A.1 Git 与工作区

| 检查 | 结果 |
|---|---|
| `git branch --show-current` | `main` |
| `git rev-parse HEAD` | `82bafddf7c26e4077ff25f164c46d35a47eaf9ac` |
| `git rev-parse origin/main` | `82bafddf7c26e4077ff25f164c46d35a47eaf9ac` |
| `git ls-remote origin refs/heads/main` | `82bafddf7c26e4077ff25f164c46d35a47eaf9ac` |
| 工作区 | P9 WIP：10 个已跟踪修改 + 17 个未跟踪 = 27 条 |
| P9 起点哈希清单 | 本地 `_p10g\p9_hashes_p10g_start.txt`（由 P9 清单 27 文件逐一 SHA-256） |

其中 4 个 P9 文件（`MainActivity.kt`、`navigation_dock.dart`、`ref_player_stage.dart`、`player_stage.dart`）当时哈希与更早锚点不同，属既有 P9 WIP（其最近提交为 d2d824e / 3084934 / e09113a 等），本轮未触碰；其余 23 个与旧锚点一致。P9 清单锚点：`C:\pt\p4\p9_manifest_before.txt`（27 条）。

### A.2 设备与安装前状态

| 项 | 值 |
|---|---|
| 型号 | SM-W9025（Galaxy Z Fold6 系） |
| 系统 | Android 15（API 35） |
| 展开态内屏 | `wm size` 1856×2160 |
| `cmd device_state state` | 3（OPENED） |
| 应用 | `com.m3catvod`，versionCode 2525 / versionName 0.1.0 |
| 安装前 APK | 本地备份 `_p10g\mazha_installed_base.apk`，41,947,639 B，SHA-256 `82a342b168697ae16637cc776aa42f36c78f4bd5567f18dc8153001731d1c391` |
| 签名 | V2 证书 DN `C=US,O=Android,CN=Android Debug`，SHA-256 `e17ee96b5aab784139cdc34d15d5a4548aad83bcf595fd6eb896d4e6bdd063ae`（与 debug.keystore 一致） |

### A.3 数据备份（操作前）

- 完整应用私有数据归档：`_p10g\mazha_app_data_20261224_101453.tar`，43,134,976 B，SHA-256 `059a3171cb4adaf4b7d4963f5acae926401ca9d2f2f84f3d96c90b11a726d755`，已解包到 `_p10g\appdata_backup_20261224_101453\com.m3catvod`。
- 全程仅 `adb install -r` 覆盖安装，未卸载、未清数据、未修改系统清单元数据之外的任何用户配置；应用数据目录内 `shared_prefs`、`files/tvbox_config`、`files/tvbox_cache_v1`、`files/catvod` 等保持。

## B. 真实源身份（real_source_case）

- **real_source_case_id**：`RSC-20261224-7C4AE60E`
- 来源：设备 `/data/user/0/com.m3catvod/shared_prefs/FlutterSharedPreferences.xml` 的实际用户配置（非测试注入）
- 脱敏身份文件：[real_source_identity.json](../evidence/p10_g/real_source_identity.json)（本地原始身份文件 `_p10g\real_source_case.json` 含明文，未入库）

| 字段 | 值（脱敏） |
|---|---|
| 配置源名称 | 当前主配置源 |
| 源 URL | `http://www.<redacted>.cc/tv`（IDN；prefs 中为可读中文域名，报告不展开） |
| source_id | `primary_80999a3dbfc7`（sha256 前缀；源 URL 哈希见 identity JSON） |
| 生效配置缓存文件 | `files/tvbox_config/5c6ba601dab38aa13b8a4a4320ae5bdf0d0b57ec1abdc9fb73cd962e1151c534.json` |
| 缓存文件 SHA-256 | `7c4ae60ecf001230fe6c70b5f54e2901b72757b4eae0b7c5990fb882769d66f0` |
| 配置 version | `8f5b64176a08b639b81a821d1f22b0a7d1963ed2dc789653fb05ad465b4565ff` |
| 配置紧凑 JSON SHA-256 | `ccf14a1aae294722120669533cd46235fe8d3c53db8962173695ee9683755dca` |
| fetchedAt | `2026-12-24T01:56:03.035053Z`（UTC） |
| ETag / Last-Modified | `"6b2a9153-479b"` / `Tue, 22 Dec 2026 15:03:47 GMT` |
| 结构 | 顶层 `spider, wallpaper, logo, sites, parses, lives, hosts`；sites=49，parses=[]，lives=5 |

目标站点（脱敏）：

| 字段 | 值 |
|---|---|
| key / name | `光*` / `🌞光*┃不卡` |
| type / api | 3 / `csp_T4G***` |
| ext | 内联 Base64 加密串，长度 644；SHA-256 `3bd4a75325a54082355cdcdfea460d1cf173ed8f9ca31b30bb23a2a70ed505eb`（全文不展开） |
| searchable / quickSearch / filterable / playerType | 1 / 1 / 0 / 0 |
| header | 空 |

全局 Spider 依赖：

| 项 | 值 |
|---|---|
| 引用 | `<redacted>;md5;f78e7f35f6e342f27de9e855799248bd`（reference SHA-256 `01d174f848c768cdcebd4dc74ac4d43e5613828da3d204e893482a3bbf041b76`） |
| 缓存目录（引用 URL sha1） | `spider-jars/29025f2c4e7fe22c4af1a89217b6ad9bd67701e3/` |
| 缓存 JAR | `b3f3a3deb5abf62ce7d2d0288bde03a93a4473188ccef96a8a841e655d883b23.jar`（文件名即内容 SHA-256） |
| 大小 / MD5 / SHA-256 | 1,413,793 B / `f78e7f35f6e342f27de9e855799248bd`（与 `;md5;` 声明一致）/ `b3f3a3de…b23` |
| 初始化 | 启动日志 `spider Init.init(application) ok`、`Init surface: … proxyInvoke(1)`，jar 缓存命中 `cache=true` |

缓存 dependencies（8 条，全部 `ok=true`；siteKey 按 identity JSON 掩码）：全局 `spider-jar`（本条有真实内容哈希）＋ 1 个站点 ext（新**）+ 3 个 JS 站点的 `js-spider` 与 `ext`（虎*** / 斗*** / d***，6 条）。应用只为全局 JAR 持久化内容 SHA-256，其余 7 条只持久化引用解析哈希与 `ok` 状态，本报告如实记录该边界。

> 观察：配置刷新在 10:03:14 曾有一次失败状态（`lastError= fetch: FormatException: 域名解析失败或超时`，`stale=true`），随后应用使用缓存配置完成搜索、详情和播放；11:23 网络恢复后 `subscription_health` 为 `ok:true`。该 DNS 事件与本次 blocked 根因无关，不是修复对象。

## C. 修复前错误

### C.1 复现路径（严格按用户原操作路径）

1. 冷启动应用 → 当前点播源 `光* | 不卡`（配置缓存加载成功）。
2. 停靠栏「搜索」→ 点历史 chip「多喜」→ 多站聚合搜索 → 在芯片行选择 `光* | 不卡`（2 条结果）。
3. 打开《多喜一家人》详情页（2026、豆瓣 5.5、选集 34、线路标签 `光* | 不卡`）。
4. 点「播放」→ **稳定失败**。

### C.2 用户可见错误

> 播放失败
> 媒体地址未通过安全校验（blocked address 127.0.0.0/8），已停止加载。
> [重试]

- 首次复现：2026-12-24 10:21:11（pid 8345，Release）；同一错误再次点重试/从错误页返回详情重进仍失败。
- 第二次独立复现：2026-12-24 10:56:16（pid 16241，带临时诊断日志的 Release 构建）。
- 截图：[before_fix_error.jpg](../evidence/p10_g/before_fix_error.jpg)、[before_fix_detail.jpg](../evidence/p10_g/before_fix_detail.jpg)。
- 脱敏日志：[before_fix_playback.txt](../evidence/p10_g/before_fix_playback.txt)。

### C.3 关键日志（脱敏）

```
ROUTECTX stage=UNIFIED site=光* track=UNKNOWN fp= flag=bfzym3u8 resolver=NONE
PLAYER page create site=光* flag=bfzym3u8 vod.len=5 ep.len=3 id.len=67
player[光*] flag=bfzym3u8 id=url(scheme=https,host=<redacted-host>,ext=m3u8,len=67) vip=0
SPIDER life task=auto-XXXX key=光* state=completed prio=fg run=1ms slot=XXXX result=ok
player[光*] -> 293B parse=0 jx=- url=url(scheme=http,host=ip,port=9978,ext=-,qk=do|seg|url,len=127)
```

诊断版（临时加入 `CatVodEngine.player` 的原始返回日志，随后已移除）取回真实 playerContent（脱敏）：

```json
{
  "parse": 0,
  "url": "http://127.0.0.1:9978/proxy?do=m3u8&url=https%3A%2F%2F<redacted-host>%2Fvideo%2F<redacted-slug>%2F<redacted-id>%2Findex.m3u8&seg=1",
  "danmaku": "http://127.0.0.1:9978/proxy?do=danmu&act=&url=https%3A%2F%2F<redacted-host>%2Fvideo%2F<redacted-slug>%2F<redacted-id>%2Findex.m3u8"
}
```

### C.4 错误标识

| 字段 | 值 |
|---|---|
| 失败阶段 | Dart 播放资源解析（`PlaybackResolver` / `CatVodRepository._finalizePlayback`），发生在 Media3 创建之前 |
| 错误码 / reason | `BLOCKED_BY_SECURITY` / `blocked address 127.0.0.0/8` |
| 用户提示 | 媒体地址未通过安全校验（blocked address 127.0.0.0/8），已停止加载。 |
| 第一个失败模块 | `_finalizePlayback` → `_api.proxyDecision` → `ProxyDecisionEngine` → `ProxySecurity.validateUpstream` |
| 对应站点 | `光*`（`csp_T4G***`，全局 guard jar） |
| 配置 / 版本 | 配置 SHA-256 `7c4ae60e…`；version `8f5b6417…` |
| request_id | 该路径未记录 request_id（日志仅有 blocked reason；不编造） |
| 播放器 | Media3 `AndroidXMedia3/1.9.2`（失败时未创建 ExoPlayer） |

## D. 根因分析

### D.1 链路事实

1. 真实配置源加载成功，49 个站点注册；目标站点 `光*` 走全局 guard JAR（`csp_T4G***` → 守护类 → 基类委托 `com.github.catvod.spider.Init`）。分类、搜索、详情正常（`category[光*]` 约 400–470ms/100KB 级响应，搜索 486ms ok，详情 404ms ok）。
2. 点播放时，spider `playerContent(flag=bfzym3u8, id=...)` 返回 293B、`parse=0` JSON，其中 **`url` 是宿主代理自身的环回地址**：
   `http://127.0.0.1:9978/proxy?do=m3u8&url=<上游 m3u8>&seg=1`。
   该格式来自 TVBox/FongMi 守护 JAR 约定：guard 通过宿主已注入的 `Proxy.getUrl(true)`（端口 9978）构造本机代理 URL 以完成 HLS 分片代理；`seg=1` 只是参数，**不是** `do=seg`。
3. Dart `_resolvePlaybackContent` 因 `parse == 0` 进入 `_finalizePlayback`（修复前 `catvod_repository.dart:1540`）。`_finalizePlayback` 在调用本地 `ProxyDecisionEngine`（`:1558`）之前没有“宿主自身代理交接 URL”的概念；`ProxyDecisionEngine.decideCore` 先执行 `ProxySecurity.validateUpstream` / resolve，`127.0.0.1` 命中 loopback 网段 → `BLOCKED_BY_SECURITY`，`fallbackAllowed=false`；Dart 在 `:1566` 抛 `SourcePlayException('媒体地址未通过安全校验（blocked address 127.0.0.0/8），已停止加载。')`。Media3 未进入。
4. 宿主代理侧本身完全可用（修复前用 `adb forward tcp:19978 tcp:9978` + curl 实测）：`do=m3u8` → 200、`Content-Type: application/vnd.apple.mpegurl`、172,188 B、`#EXTM3U`、953 个分片全部重写为本机 `/proxy?do=segment&…`；再取一个 segment → 200、`video/mp2t`、633,560 B、`Accept-Ranges: bytes`。因此故障不在 HlsProxy/MediaStreamProxy，而在 Dart 把宿主自身代理入口当作不受信上游 URL 拦截。
5. `danmaku` 字段指向 `do=danmu`：宿主未实现 danmu 路由，但 `PlayerContent.fromJson` 不解析该字段，主播放不受影响（本轮不处理弹幕）。

### D.2 根因陈述

**P10-G 根因**：TVBox/FongMi 兼容守护 JAR 的 `playerContent` 以 `parse=0` 返回宿主本地代理 URL（`http://127.0.0.1:<ProxyRuntime 端口>/proxy?do=m3u8&…`）作为最终媒体地址；MAZHA 的 Dart 播放决策链把该地址当成外部不可信媒体 URL 执行 SSRF/环回校验，必然 `BLOCKED_BY_SECURITY`，导致真实站点起播失败。宿主 HlsProxy 已具备处理该 URL 的能力，缺的是 Dart 层对“本应用自身代理交接 URL”的窄口径识别；不应关闭或放宽 ProxySecurity 的环回/私网拦截。

### D.3 排除项

| 假设 | 结论 | 证据 |
|---|---|---|
| 配置源失效/无站点 | 排除 | 配置缓存命中，sites=49；同一源分类/搜索/详情正常 |
| guard JAR 未加载/损坏 | 排除 | `spider jar ready … md5=f78e7f35… sha256=b3f3a3de… size=1413793 cache=true`；`Init.init` ok；`proxyInvoke(1)` 在 surface |
| HlsProxy 不支持/分片失败 | 排除 | curl 直测 m3u8 200 / 953 段重写、segment 200 video/mp2t 633,560 B |
| Media3/解码器问题 | 排除 | 失败发生在 ExoPlayer 创建前；修复后同链路 Media3 正常起播（见 G） |
| 302/上游 header/parse 嗅探 | 排除 | `parse=0` 直接走 finalize；未到 probe/parse 分支 |
| 把 `seg=1` 当成未知 `do=seg` | 排除（实际不是根因） | 真实 URL 是 `do=m3u8&…&seg=1`；HlsProxy 正常处理且忽略 `seg` 参数 |
| SSRF 校验本身错误 | 排除 | 校验按设计工作；问题在于未识别宿主自身代理交接，修复不关闭校验 |

### D.4 其它观察（非阻塞）

- 诊断版日志可见 `libftyguard_v8.so :: UnsatisfiedLinkError JNI_ERR returned from JNI_OnLoad` 与 v7 32-bit 提示；随后 `spider Init.init(application) ok`、jar IP、真实播放均成功。该 .so 加载警告不影响当前 guard 功能，本轮未修改原生加载逻辑（`loadBundledNativeLibs` 仍为未调用状态）。
- `SOURCE_03_C media.handoff` 诊断行未出现在 logcat：`sourceLog` 的落盘路径 `/storage/emulated/0/Android/data/com.m3catvod/files/source_03_b.log` 在本机不存在对应目录，写入静默失败（`lib/diag/diag_log.dart` 设计如此）。该日志不是功能依赖；handoff 生效由行为证据（旧版拦截 vs 新版 `host=127.0.0.1` 且 playing）证明。

## E. 通用修复（最小改动）

### E.1 修改文件

- `lib/catvod/catvod_repository.dart`：`+98 / -0`（仅新增；无删除/改写既有分支）。
- `test/p10_g_local_proxy_handoff_test.dart`：新增 18 个用例（URI/参数均 fixture 化，`media.example.test`）。
- 无任何 Java/Kotlin 改动；`git diff -- android/catvod` 为空；未触碰 Media3 依赖、FongMi 内核、ProxySecurity、ProxyDispatch、HlsProxy、MediaStreamProxy、P9 27 文件。

### E.2 改动说明（行号为修复后文件）

1. `_finalizePlayback`（约 1557–1571 行）：空 URL 分支之后、`MediaPlanBuilder.build` / `_api.proxyDecision` 之前加入：
   ```dart
   final MediaTransportPlan? handoff = await _localProxyHandoffPlan(
     url,
     headers: content.header,
     refresh: refresh,
   );
   if (handoff != null) {
     sourceLog('SOURCE_03_C media.handoff ${handoff.summary()}');
     return content.withTransport(handoff);
   }
   ```
2. 新增 `_localProxyHandoffPlan`（1616 行起）——**窄口径**识别本机代理交接 URL，全部条件满足才返回计划，否则返回 null 走原有安全流程：
   - `Uri.tryParse` 成功；`scheme == 'http'`；`path == '/proxy'`；`host` 为 `127.0.0.1` 或 `localhost`（`Uri.host` 已小写）；
   - 查询解析采用与 `ProxyServer.parseQuery` 一致的语义：`&` 分割、重复 key **首值生效**、key 解码一次、`url/h/headers` 值保留 raw、其它值解码一次；`do` 只接受 `m3u8`→`MediaKind.hls` 与 `mpd`→`MediaKind.dash`；`url` 参数去空白后非空；
   - 调 `_api.proxyStatus()`：必须 `ready`、`port > 0`、`status.port == uri.port`，且对应路由能力齐备（HLS: `hasHls && hasSegment`；DASH: `hasDash && hasSegment`）；
   - 返回 `MediaTransportPlan(kind: kind, url: url, headers: Map.unmodifiable(headers), needsProxy: false, proxyReason: '', refresh: refresh)`；**不重写 URL、不二次包代理、不预检 probe**，直接交给 Media3 拉取本机代理。
3. 新增 `_firstQueryParameters`（1664 行）与 `_decodeQueryComponent`（1685 行）辅助函数（纯函数，可单测）。

### E.3 安全论证

- 未关闭或放宽 `ProxySecurity`、`ProxyDecisionEngine`、Host/私网/loopback 校验；任何外部 URL、其它环回端口/路径、未知 `do`、缺能力或未就绪的 URL 仍按原路径进入 `proxyDecision` 并被拦截（新增测试覆盖）。
- 放行范围被严格限制为：**本应用自身 `ProxyRuntime` 当前监听端口 + 精确 `/proxy` 路径 + 已实现且已就绪的 m3u8/mpd 路由 + 含非空上游 `url` 参数**。宿主侧 `HlsProxy`/`DashProxy` 对真实上游仍执行 `ProxySecurity` 校验与禁止递归代理（`ProxyUrls.isLocalProxy`）；即上游目标的安全检查没有消失，只是前移到真正发起上游请求的原生代理层。
- 该修复不依赖站点 key/名称/域名/guard 类名/端口常量；任何返回同格式本地代理 URL 的 TVBox/FongMi 兼容站点均可受益。
- 失败闭环：任一条件不满足（例如 `proxyStatus` 为 null、端口不匹配、能力缺失、重复 do 首值非 m3u8/mpd、路径不符）即返回 null，原安全决策照旧——fail-closed。

### E.4 影响面与兼容性

- 仅影响 `playerContent` 路径得到本地代理交接 URL 的情形；普通 HTTP(S) 直链、HLS/DASH 外部 URL、parse/sniff 路径行为不变（回归测试确认外部 HTTPS 清单仍调用 `proxyDecision`）。
- 不改变 `MediaPlanBuilder` 的通用规则；仅对命中的本地代理交接明确 kind（HLS/DASH）与 `needsProxy=false`，使 `videoFormatHintFor` 正确给出 `VideoFormat.hls`（Media3 使用 formatHint）。
- 不修改宿主代理协议枚举；`ProxyDispatch`/`ProxyRuntime` 现有 `caps` 不变。`do=danmu` 仍未实现，但 `danmaku` 字段不参与主播放。

### E.5 测试文件

- [p10_g_local_proxy_handoff_test.dart](../../test/p10_g_local_proxy_handoff_test.dart)：18 用例覆盖通过/拒绝矩阵：`do=m3u8` 接受（`decision`/`proxied` 调用 0 次、kind=hls、needsProxy=false、`videoFormatHintFor`→`VideoFormat.hls`）；`do=mpd` → dash；`localhost` 接受；请求头保留；重复 `do` 首个 m3u8 生效；错误端口/错误路径/`do=segment`/`do=danmu`/重复 do 首值 segment/缺 `url`/`ready=false`/`port=0`/缺 hls 或 segment 能力/`proxyStatus=null` 全部拒绝并走回原安全拦截；外部 HTTPS 清单仍走 `proxyDecision`；非本机 `/proxy` 地址不交接。Fixture URL 全部为 `media.example.test`。

## F. 自动化验证

### F.1 指定改动静态分析与新增测试

| 命令 | 结果 |
|---|---|
| `flutter test test/p10_g_local_proxy_handoff_test.dart` | **18 passed, 0 failed, 0 skipped**（脱敏后重跑） |
| `flutter analyze lib/catvod/catvod_repository.dart test/p10_g_local_proxy_handoff_test.dart --no-pub` | **No issues found** |
| `flutter analyze lib --no-pub` | 376 条既有 warning/info（基线问题，与本轮改动无关；改动文件定向分析为 0） |

### F.2 全量 Flutter 测试（fixture；含新测试）

- 命令：`flutter test --reporter json`（Windows 宿主，2026-12-24 11:29–11:31）。
- 结果（`_p10g\flutter_test_full_json.txt` 本地原始，未入库；统计写入 [tests_summary.txt](../evidence/p10_g/tests_summary.txt)）：
  - 非隐藏测试总数 **2948**；success **2918**（其中 skipped **9**）；error **30**。
  - P10-G 新增测试在**全量套件中也 18/18 success**。
  - 30 个 error 全部为 `Invalid argument(s): Failed to load dynamic library 'quickjs_c_bridge.dll': The specified module could not be found.`（分布在 `test/p4_host_dsl_test.dart`、`p4_js_category_filters_test.dart`、`p4_js_http_replay_test.dart`、`p4_js_site_client_test.dart`），属 Windows 宿主缺原生 DLL 的既有环境问题，与 P10-G（仅 Dart 逻辑，不涉及 JS 引擎）无关；未删除、跳过或弱化任何断言。
  - 与 P10-F 基线对照：P10-F 报告基线为 `flutter test --no-pub` 的 `+2921 ~9`（当时 PATH 有 quickjs DLL）；本轮新增 18 项 → 预期 2939；减 30 个环境失败 = 2909 passed + 9 skipped + 30 error = 2948，数目自洽。

### F.3 Android/JVM 自测（P10-G 未改 Java；手动 javac/java 回归）

`android/catvod` 不是 Gradle 子项目，按仓库既有方式用 JDK21 编译源码后运行 plain-JVM 自测（日志在本地 `_p10g\jvm_results\`）：

| 自测 | 结果 |
|---|---|
| `com.m3catvod.proxy.UpstreamTransportSelfTest` | passed=103 failed=0 skipped=2 |
| `com.m3catvod.proxy.ProxyRuntimeSelfTest` | 89 assertions passed |
| `com.m3catvod.proxy.RedirectHeaderSelfTest` | passed=27 failed=0 |
| `ProxyDiagSelfTest`（默认包） | passed=30 failed=0 |
| `com.m3catvod.proxy.HlsManifestSelfTest` | passed=101 failed=0 |
| `com.m3catvod.proxy.MediaStreamSelfTest` | 94 assertions passed |
| `com.m3catvod.proxy.DashManifestSelfTest` | checks=45 failed=0 |
| `com.m3catvod.proxy.ProxyDecisionSelfTest` | checks=39 failed=0 |
| `com.m3catvod.proxy.DashProxySelfTest` | checks=37 failed=0 |
| `com.m3catvod.catvod.SpiderJarSpecSelfTest` | passed=21 failed=0 |
| `com.m3catvod.catvod.SpiderJarManagerSelfTest` | 18 passed, 0 failed |
| `com.m3catvod.catvod.SpiderTaskSchedulerSelfTest` | FAIL（既有测试断言旧日志文案 `SPIDER start key=…`，现调度器输出 `SPIDER life task=… state=running`；用探针实测 fg/bg 三任务均执行且 fg1 先派发（wait=136ms vs 266/267ms）；与 P10-G 无关，未修改） |

- `git diff -- android/catvod` 为空：P10-G 没有改动任何 Java/Kotlin；`ProxySecurity` 与环回拦截自测全部维持通过。

## G. Fold6 Release 真机验收（真实源）

### G.1 构建与安装

| 项 | 值 |
|---|---|
| 命令 | `D:\dev\flutter\bin\flutter.bat build apk --release --build-number 2525` |
| 产物 | `build/app/outputs/flutter-apk/app-release.apk` |
| 大小 | 41,950,967 B |
| SHA-256 | `9c7b2b3ab2269a69fb811e6e0a2a4c2381dead2ce9198f72930434794e2cf902` |
| versionCode / versionName | 2525 / 0.1.0（aapt2 实测） |
| 签名 | V2，证书 SHA-256 `e17ee96b5aab784139cdc34d15d5a4548aad83bcf595fd6eb896d4e6bdd063ae`（与已装 APK 相同 → `install -r` 保留数据成功） |
| 安装后核对 | 设备 `base.apk` SHA-256 与上述一致 |

### G.2 冷启动 → 真实源 → 搜索 → 详情 → 播放

新 pid 24366（冷启动；`am force-stop` 后 `am start`）：

1. 首页显示当前点播源 `光* | 不卡`、真实海报与分类卡片（配置缓存加载，sites=49）— [after_fix_home.jpg](../evidence/p10_g/after_fix_home.jpg)。
2. 搜索「多喜」→ 聚合结果 → 选择 `光* | 不卡` chip → 2 条结果 — [after_fix_search_results.jpg](../evidence/p10_g/after_fix_search_results.jpg)。
3. 打开《多喜一家人》详情页（2026、豆瓣 5.5、选集 34、线路 `光* | 不卡`）— [after_fix_detail.jpg](../evidence/p10_g/after_fix_detail.jpg)。
4. 点「播放」后 6s 出现真实剧集画面（片头许可证明画面）— [after_fix_first_frame.jpg](../evidence/p10_g/after_fix_first_frame.jpg)；12s 另一真实画面 — [after_fix_play_12s.jpg](../evidence/p10_g/after_fix_play_12s.jpg)。**无“播放失败”，无安全拦截。**

关键日志（脱敏后全文见 [after_fix_playback.txt](../evidence/p10_g/after_fix_playback.txt)）：

```
11:18:16.454 ROUTECTX stage=UNIFIED site=光* track=UNKNOWN fp= flag=bfzym3u8 resolver=NONE
11:18:16.459 PLAYER page create site=光* flag=bfzym3u8 vod.len=5 ep.len=3 id.len=67
11:18:16.466 player[光*] flag=bfzym3u8 id=url(scheme=https,host=<redacted-host>,ext=m3u8,len=67) vip=0
11:18:16.473 player[光*] -> 293B parse=0 jx=- url=url(scheme=http,host=ip,port=9978,ext=-,qk=do|seg|url,len=127)
11:18:16.511 ROUTECTX stage=PLAY site=光* track=UNKNOWN fp= flag=bfzym3u8 resolver=NONE url.len=127 parse=0
11:18:16.546 ExoPlayerImpl Init … [AndroidXMedia3/1.9.2] [q6q, SM-W9025, samsung, 35]
11:18:17.107 PROXY hls status=200 in=23179 out=172188 base=<redacted-host> manifest=0 segment=953 skipped=0 already=0 ms=550
11:18:17.108 PROXY request do=m3u8 url_len=81 status=200 ms=552
11:18:17.522 PROXY media status=200 len=633560 framing=length ct=video/mp2t enc_retry=false ms=388
11:18:17.667 DMCodecAdapterFactory … track type video
11:18:17.739 MediaCodec [c2.qti.avc.decoder]
11:18:17.783 … track type audio（44.1 kHz，c2::u32 raw.sample-rate.value = 44100）
11:18:17.857 AudioTrack setVolume(1.000000, 1.000000) pid : 24366
11:18:18.059 AudioPlayerStateMonitor … AudioPlaybackConfiguration … state:started usage=USAGE_MEDIA content=CONTENT_TYPE_MOVIE
11:18:18.052 PLAYER state[after-init] pos=0 buf=0 dur=2856440 init=true playing=false buffering=false err= host=127.0.0.1 qlen=99
11:18:20.053 PLAYER state[t2s] pos=1554 buf=6000 dur=2856440 init=true playing=true buffering=false err= host=127.0.0.1
```

进度证据（`PLAYER state[tNs]`，全部 `playing=true`、`buffering=false`、`err=` 空）：t2s pos=1554、t4s 3431、t6s 5435、t8s 7438、t10s 9438、…、t24s 23429；duration=2,856,440 ms。`host=127.0.0.1` 表示 Media3 从宿主代理取流（修复前同一 URL 在 Dart 预检即被拦截）。

### G.3 折叠/内外屏连续性

- 测试开始 `cmd device_state state`：`3 OPENED`，内屏 1856×2160。
- 切外屏：`adb shell cmd device_state state 0` → `0 CLOSED`，`wm size` 968×2376；真实外屏截图 [after_fix_fold_outer.jpg](../evidence/p10_g/after_fix_fold_outer.jpg)（横屏、真实画面；控制条显示 02:00 / -45:36、暂停图标即正在播放）。日志：`PLAYER save pos=90531`（11:19:49）→95535→100538→105638→110730→115737→120833（11:20:19）。
- 回内屏：`adb shell cmd device_state state 3` → `3 OPENED`，1856×2160；截图 [after_fix_fold_inner.jpg](../evidence/p10_g/after_fix_fold_inner.jpg)；日志 11:20:29 `PLAYER save pos=131032 dur=2856440`。
- 结论：折叠/展开期间播放**连续**、进度不回退。性质说明：上述为系统 DeviceStateManager 折叠态切换（真实外屏面板显示），**非人工物理合盖**。

### G.4 重复播放（同源同条目再次进入）

- 返回详情后再次点播放（11:22:09）：`PLAYER page create site=光*`，`after-init pos=0 watch=inProgress`，t2s `pos=227494 playing=true buffering=false host=127.0.0.1`，t4s 229317，t6s 231277 — [after_fix_repeat_play.jpg](../evidence/p10_g/after_fix_repeat_play.jpg)（真实剧集画面，带字幕）。位置从前次保存点恢复（播放期 `PLAYER save pos=227123`）。
- 证据合并见 [after_fix_fold_repeat.txt](../evidence/p10_g/after_fix_fold_repeat.txt)。

### G.5 离线冷启动与网络恢复

- 开启飞行模式（`su -c "cmd connectivity airplane-mode enable"`，`airplane_mode_on=1`，`ping` 不通）后 `force-stop` + 冷启动：顶部仍显示当前点播源 `光* | 不卡`，分类区显示“这个源没有返回分类内容（详情页仍可正常观看）”— [offline_cold_start.jpg](../evidence/p10_g/offline_cold_start.jpg) → **配置缓存可离线冷启动，用户配置未丢**。
- 关闭飞行模式（ping 223.5.5.5 42.1 ms）→ `force-stop` → 重新启动（pid 31420，11:23:40）：`AGG config … sites=49 enabled_sites=49 changed=initial`；首页海报与分类恢复 — [online_recovery_home.jpg](../evidence/p10_g/online_recovery_home.jpg)；`subscription_health` 更新为 `{"<redacted-source>":{"ok":true,"at":1798082620777}}` → **网络恢复后配置重验成功**。

### G.6 验收限制与未测项

- **线路切换：NOT TESTED** — 当前真实条目未确认到可用多线路入口，本轮不以线路切换作为 PASS 依据。
- 模拟折叠由系统 `cmd device_state` 触发（真实外屏面板、系统折叠态），非物理合盖。
- `SOURCE_03_C media.handoff` 诊断落盘日志未生成（见 D.4），handoff 生效由修复前后行为与 Media3 日志共同证明。
- 未重新安装旧 APK 做对照（旧版错误画面与日志已在 C 节留档）；未修改系统清单元数据权限以外的设备设置；飞行模式已关闭、设备处于展开态首页。

## H. 配置与数据安全

| 检查 | 结果 |
|---|---|
| 配置源是否被改动 | 否：`p10f_config_sources_v1`、`subscription_urls`、`subscription_active`、`ui.selected_site` 与开工备份逐字段比对全部相等（True） |
| 生效配置缓存 | 未改写：缓存文件 SHA-256 修复前后均 `7c4ae60ecf001230fe6c70b5f54e2901b72757b4eae0b7c5990fb882769d66f0` |
| 观看/搜索数据 | 保留并正常增长（`watch_history` 长度 4624→5484）；冷启动与恢复网络后源/站点选择保持 `光*` |
| 整份 prefs 哈希 | 会因观看进度/搜索历史/健康时间写入而变化，**不能**作为配置改动证据；已按字段核对 |
| 凭据/敏感信息 | Cookie/token/签名 URL/真实源域名/上游 URL 原文未进入报告或证据；证据文件敏感字面量扫描 0 命中；`_p10g` 原始日志与备份未入库 |
| 备份 | 归档与旧 APK 备份位置见 A.3；全程 `install -r` 保留数据，未清应用数据 |

## I. Git 与 P9 保护

- 本阶段改动文件（显式逐个暂存，未用 `git add -A` / `git add .`）：
  - `lib/catvod/catvod_repository.dart`（+98 / -0）
  - `test/p10_g_local_proxy_handoff_test.dart`（新增，345 行 / 18 用例）
  - `docs/migration/MAZHA_P10_G_REAL_USER_VOD_SOURCE_RESOLUTION_R1.md`（本报告）
  - `docs/evidence/p10_g/` 下 18 个文件（12 jpg + 5 txt + 1 json，逐个添加）
- 修复提交：`fix(p10-g): resolve real user vod source playback issues`
- 本地提交 SHA：`b9cba83f2bbc53f2e7b9c23eb0c60e6d75de7606`
- 推送：`git push origin main` 成功：`82bafdd..b9cba83  main -> main`（推送前远端 `ls-remote` = `82bafddf7c26e4077ff25f164c46d35a47eaf9ac`，无远端分叉）。
- 三方核对（推送后）：`git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `b9cba83f2bbc53f2e7b9c23eb0c60e6d75de7606`，**一致**；提交标题 `fix(p10-g): resolve real user vod source playback issues`；随后的文档回填提交 `docs(p10-g): record commit and push verification` 仅修改本报告 I 节（不改变代码/测试/证据）。
- P9 保护：提交前后 27 个文件 SHA-256 与开工起点逐一比对，**27/27 SAME**（diff_count=0）；`git status --short` 提交后只余既有 P9 WIP（10 modified + 17 untracked），无 P10-G 遗留文件；开工时与旧锚点不同的 4 个文件未触碰。
- 报告回填：本报告 I 节在修复提交与推送后回填；如产生文档回填提交，见 `git log -2`（`docs(p10-g): record commit and push verification`）。

### 证据文件清单（`docs/evidence/p10_g/`，18 项）

- 截图（12）：[before_fix_error.jpg](../evidence/p10_g/before_fix_error.jpg)、[before_fix_detail.jpg](../evidence/p10_g/before_fix_detail.jpg)、[after_fix_home.jpg](../evidence/p10_g/after_fix_home.jpg)、[after_fix_search_results.jpg](../evidence/p10_g/after_fix_search_results.jpg)、[after_fix_detail.jpg](../evidence/p10_g/after_fix_detail.jpg)、[after_fix_first_frame.jpg](../evidence/p10_g/after_fix_first_frame.jpg)、[after_fix_play_12s.jpg](../evidence/p10_g/after_fix_play_12s.jpg)、[after_fix_fold_outer.jpg](../evidence/p10_g/after_fix_fold_outer.jpg)、[after_fix_fold_inner.jpg](../evidence/p10_g/after_fix_fold_inner.jpg)、[after_fix_repeat_play.jpg](../evidence/p10_g/after_fix_repeat_play.jpg)、[offline_cold_start.jpg](../evidence/p10_g/offline_cold_start.jpg)、[online_recovery_home.jpg](../evidence/p10_g/online_recovery_home.jpg)
- 脱敏文本/数据（6）：[before_fix_playback.txt](../evidence/p10_g/before_fix_playback.txt)、[after_fix_playback.txt](../evidence/p10_g/after_fix_playback.txt)、[after_fix_fold_repeat.txt](../evidence/p10_g/after_fix_fold_repeat.txt)、[cache_network_config.txt](../evidence/p10_g/cache_network_config.txt)、[real_source_identity.json](../evidence/p10_g/real_source_identity.json)、[tests_summary.txt](../evidence/p10_g/tests_summary.txt)

## J. 最终结论

**PASS**。真实用户点播源（`RSC-20261224-7C4AE60E`）在修复前稳定复现 `blocked address 127.0.0.0/8`（Dart 将守护 JAR 返回的宿主本地代理 URL 当作不可信环回地址拦截）；最小通用修复在 `_finalizePlayback` 增加窄口径“本机代理交接”识别，未放开 SSRF/环回策略。修复后 Fold6 Release 同源真机真实起播：Media3 1.9.2、真实画面、AVC 视频轨 + 44.1 kHz 音频轨、`playing=true`、position 1554→23429 ms 递增，内外屏折叠连续（90531→120833→131032 ms）与重复播放（227123→231277 ms）成立；离线冷启动与网络恢复后配置保留/重验正常。P9 27 文件哈希 27/27 未变，改动范围仅 Dart 修复 + 测试 + 文档/证据，未纳入任何 P9 改动或凭据。

## Appendix A. P9 27 文件 SHA-256（开工起点 vs 提交前复核）

| # | 文件 | 开工 SHA-256 | 提交前 SHA-256 | 结果 |
|---|---|---|---|---|
| 1 | `android/app/build.gradle.kts` | `296EDC660EA6F3CC1AAD68A3C4D6A26F2D16AC6EE8A04B5F306A1EDC4C8B737E` | `296EDC660EA6F3CC1AAD68A3C4D6A26F2D16AC6EE8A04B5F306A1EDC4C8B737E` | SAME |
| 2 | `android/app/src/main/kotlin/com/m3catvod/MainActivity.kt` | `5423BCF0D56E96290828A1DED9EB3732F09B5D2B95914B2FCB88A223E2C984CC` | `5423BCF0D56E96290828A1DED9EB3732F09B5D2B95914B2FCB88A223E2C984CC` | SAME |
| 3 | `docs/p9/P9_1_VISUAL_AUDIT.md` | `0C0567E952BFD75AC5959E8A94C9E7E50EC7F442C9AD096B1695F9D6100E0FD2` | `0C0567E952BFD75AC5959E8A94C9E7E50EC7F442C9AD096B1695F9D6100E0FD2` | SAME |
| 4 | `lib/l10n/surface_strings.dart` | `69E63125714226DD8DE666CC42BD4F095DED9DA30381BC7075939366634B50DF` | `69E63125714226DD8DE666CC42BD4F095DED9DA30381BC7075939366634B50DF` | SAME |
| 5 | `lib/ui/about/about_view.dart` | `B1579EF15082823583B8BC4698BEC7651C450A34C1B1F98067157551C56AA4AF` | `B1579EF15082823583B8BC4698BEC7651C450A34C1B1F98067157551C56AA4AF` | SAME |
| 6 | `lib/ui/navigation_dock.dart` | `9F5A975D642476871383B57F49504D042A0284A11B90111D1C33C6A574C10BEB` | `9F5A975D642476871383B57F49504D042A0284A11B90111D1C33C6A574C10BEB` | SAME |
| 7 | `lib/ui/player/stage_v2/ref_player_stage.dart` | `4A09ACCDF8157FDF0DDEAC119B2B63C8615E107C317A060F2A786EBBC6485707` | `4A09ACCDF8157FDF0DDEAC119B2B63C8615E107C317A060F2A786EBBC6485707` | SAME |
| 8 | `lib/ui/player/stage_v2/scrub_preview.dart` | `A8F75FFA6FB1B8E4347AB7EFAF48E082EAD4E98853BCD3C9D690AD9C11154D79` | `A8F75FFA6FB1B8E4347AB7EFAF48E082EAD4E98853BCD3C9D690AD9C11154D79` | SAME |
| 9 | `lib/ui/player/widgets/player_stage.dart` | `6922A6E7C5EA3BA0D272B19FEC3F0822354EB60E5C5880A84A0622796811B418` | `6922A6E7C5EA3BA0D272B19FEC3F0822354EB60E5C5880A84A0622796811B418` | SAME |
| 10 | `test/p9_1_scrub_preview_test.dart` | `8B57A586AD067EAA061D1E62F2118C6CF65F5B83C6F2B23D9797191DF64B2A1F` | `8B57A586AD067EAA061D1E62F2118C6CF65F5B83C6F2B23D9797191DF64B2A1F` | SAME |
| 11 | `android/app/src/main/kotlin/com/m3catvod/ScrubPlayerBridge.kt` | `C5F2E62B20C9DD9EA034425507CB4C53359EE625471A676B35841E056A4780F8` | `C5F2E62B20C9DD9EA034425507CB4C53359EE625471A676B35841E056A4780F8` | SAME |
| 12 | `docs/evidence/p91/p91_c1_scrub_2424.png` | `90BA57FCC023D3A71D8CA33801C028DE2DF6B340FB0AEFFCFE7C561223DB1073` | `90BA57FCC023D3A71D8CA33801C028DE2DF6B340FB0AEFFCFE7C561223DB1073` | SAME |
| 13 | `docs/evidence/p91/p91_c2_scrub_2424.png` | `F22E5EEB3EC0E5FD30F69D22DB6512BB0CC22EF81EDDFDA76E47BC2C10BB31FE` | `F22E5EEB3EC0E5FD30F69D22DB6512BB0CC22EF81EDDFDA76E47BC2C10BB31FE` | SAME |
| 14 | `docs/reference/BUNPOD_FULL_SOURCE_AUDIT.md` | `08D183A8DFEBC58E66D4373EAD8F70349A084F587F87B4CB99D6EDCC3F79EED8` | `08D183A8DFEBC58E66D4373EAD8F70349A084F587F87B4CB99D6EDCC3F79EED8` | SAME |
| 15 | `docs/reference/FONGMI_FULL_SOURCE_AUDIT.md` | `0CA41872462958227A44BBB3F0B7D2C4648DD1C556F8C37DFDF2F7D030A568CF` | `0CA41872462958227A44BBB3F0B7D2C4648DD1C556F8C37DFDF2F7D030A568CF` | SAME |
| 16 | `docs/reference/MARCOMOVIE_FULL_SOURCE_AUDIT.md` | `1A4FF78AD80836B72AD03B657249F6706095EBA61DAC18E2D9B2EB7F12545632` | `1A4FF78AD80836B72AD03B657249F6706095EBA61DAC18E2D9B2EB7F12545632` | SAME |
| 17 | `docs/reference/REFERENCE_PAGE_CONTROL_INDEX.md` | `B9D57BBCD37DA56823DC3961547462940157051E6063BE3A5B95F271AB926F09` | `B9D57BBCD37DA56823DC3961547462940157051E6063BE3A5B95F271AB926F09` | SAME |
| 18 | `docs/reference/YINGXIA_FULL_SOURCE_AUDIT.md` | `7F5E86A443D7A10331C5D0AC7B270BBAF09FDFC81D11EB49E2B10FC74510BAAC` | `7F5E86A443D7A10331C5D0AC7B270BBAF09FDFC81D11EB49E2B10FC74510BAAC` | SAME |
| 19 | `docs/roadmap/BASELINE_2026-12-08.md` | `6867EBB2F27206543D64AF05D0344FC16BC707319BDB1F5243E5351523A5C08C` | `6867EBB2F27206543D64AF05D0344FC16BC707319BDB1F5243E5351523A5C08C` | SAME |
| 20 | `docs/roadmap/MAZHA_CAPABILITY_LEDGER_2026-12-08.md` | `F5228BCD0DBD70EA67B36B27F9C5F71190E8CB83C0E214A12C31C3CF8ABB387B` | `F5228BCD0DBD70EA67B36B27F9C5F71190E8CB83C0E214A12C31C3CF8ABB387B` | SAME |
| 21 | `docs/roadmap/MAZHA_CURRENT_CODE_AUDIT.md` | `B2E33A2C7D55BD5C3F3433CD3AE7B8B22A8CC1AC598264A74F20AF10E811D94C` | `B2E33A2C7D55BD5C3F3433CD3AE7B8B22A8CC1AC598264A74F20AF10E811D94C` | SAME |
| 22 | `docs/roadmap/MAZHA_REFERENCE_DIFF_MATRIX.md` | `DE7EECB0C290D1E83F406A187A84AE1219CE1BD29987B1E7204117928589034B` | `DE7EECB0C290D1E83F406A187A84AE1219CE1BD29987B1E7204117928589034B` | SAME |
| 23 | `docs/roadmap/audit/DATA_CHAPTERS.md` | `444719B214B59DE5ADEF0D087A9E8ABB2ED9BE91B48DED4B15737041BD6623C2` | `444719B214B59DE5ADEF0D087A9E8ABB2ED9BE91B48DED4B15737041BD6623C2` | SAME |
| 24 | `docs/roadmap/audit/UI_CHAPTERS.md` | `40C9B7629BB34E4D5E558019DD8D8BC5F545424DAA19DF3D4E08F8B81FD5A4B2` | `40C9B7629BB34E4D5E558019DD8D8BC5F545424DAA19DF3D4E08F8B81FD5A4B2` | SAME |
| 25 | `test/p9_1_dock_long_press_test.dart` | `33B1A8BC1EDC36ABBED93CE1FF2EC48F77D26E8536B67967BA39627A0BEC3DCC` | `33B1A8BC1EDC36ABBED93CE1FF2EC48F77D26E8536B67967BA39627A0BEC3DCC` | SAME |
| 26 | `test/p9_1_scrub_bubble_render_test.dart` | `3C579A2298F57AB67F110F8D517E99656B4E39B56BA9F77DCF96653A77515BC6` | `3C579A2298F57AB67F110F8D517E99656B4E39B56BA9F77DCF96653A77515BC6` | SAME |
| 27 | `test/p9_1_scrub_player_test.dart` | `35997F416FAD677653F8F869EDD54517D5884A0C8E6B0BEFBC51C0907F865FD0` | `35997F416FAD677653F8F869EDD54517D5884A0C8E6B0BEFBC51C0907F865FD0` | SAME |

合计：27 个文件；SAME=27，DIFF=0。

