# MAZHA P10-D 代理与媒体管线 R1

- 日期：2026-12-23
- 仓库：https://github.com/zuopie2024/MAZHA.git（分支 `main`）
- 需求基线：`dead165e64cb7bf84e2a99b3a4649072b6eec2ae`（P10-C 交付后）
- 本轮范围：统一 Proxy Decision、HLS/DASH 完整代理、Header/Cookie/Referer/Range、SSRF、失败降级、统一诊断、自动化与 Fold6 真机验证、性能/生命周期证据、分阶段提交。
- 最终 APK：versionCode `2507` / versionName `0.1.0` / 41,866,303 B / SHA-256 `E0858BA2F7357DA4618F4DF77B323AC3CA616EC93C853328BC7D7B1657220540`
- 测试机：Samsung Galaxy Z Fold6（`SM-W9025`，Android 15），序列号 `RFCX61NMQQM`。

状态图例：`PASS` / `PARTIAL` / `BLOCKED` / `NOT TESTED`。本报告区分**代码审计**、**自动化**、**本地代理**、**公网代理**、**Fold6 真机**、**Release 构建**；没有证据的项不冒充已验证。

---

## A. 基线与 P9 保护

| 项 | 结果 | 状态 |
|---|---|---|
| P10-C 基线 | `dead165e64cb7bf84e2a99b3a4649072b6eec2ae` | PASS |
| P9 WIP 保护 | 开工前快照 27 项；仅显式路径暂存 P10-D 文件 | PASS |
| 禁止操作 | 未使用 `git add -A`/`git add .`/`reset --hard`/`clean -fd`/force push | PASS |
| 架构边界 | Media3 未替换、未引入 MPV、未启用 FongMi Kernel、Dock/播放器 UI/主题未改 | PASS |
| 依赖/构建 | 未升级 Flutter/Gradle/Kotlin；仅安装 Android SDK CMake 3.22.1 以完成 Release 构建 | PASS |
| 安全策略 | 未关闭 SSRF；回环测试开关仅 package-private 测试用途，Release 默认关闭 | PASS |

P9 保护名单含 `android/app/build.gradle.kts`、`MainActivity.kt`、`lib/ui/**`、`lib/l10n/surface_strings.dart`、`ScrubPlayerBridge.kt`、`docs/p9/**`、旧 P10 审计/roadmap 等，均未进入 P10-D 暂存区。

---

## B. 完整链路与数据流

```
Spider / JS / Python
  → playerContent（URL / headers / format hint）
  → Playback Resolver（MediaPlanBuilder）
  → Proxy Decision（ProxyDecisionEngine，唯一可信决策）
  → Proxy Security（ProxySecurity + DNS 解析）
  → Proxy URL（ProxyUrls，携带 do= / h= / pr=）
  → ProxyDispatch
       ├─ do=m3u8 → HlsProxy → HlsManifest.rewrite → 变体/分片
       ├─ do=mpd  → DashProxy → DashManifest.rewrite → 模板/分片
       └─ do=segment → MediaStreamProxy（Range/206/416、凭据与重定向）
  → UpstreamTransport（逐跳 DNS/IP 固定、TLS、重定向复检、HeaderPolicy）
  → Media3（DataSource → 解复用 → 音视频解码）
```

保留的请求上下文：`URL / headers (UA, Referer, Origin, Accept, Accept-Encoding, Authorization, Cookie, Range, If-Range) / formatHint / proxyMode / sourceId / requestId / parentRequestId / host / mediaType / stage`。Header 在每跳按 `ProxySecurity` 白名单裁剪；Cookie/Authorization 按凭据作用域计算，不做全局共享。

五条数据流均已落代码：

1. **直连**：`DIRECT`，`MediaTransportPlan.needsProxy=false`。
2. **HLS 代理**：manifest `do=m3u8` → 变体/媒体 `do=segment`。
3. **DASH 代理**：MPD `do=mpd` → Init/Video/Audio `do=segment`。
4. **Segment/Range**：同一 `MediaStreamProxy`，上游 4xx/5xx 透传，206/416 保留。
5. **失败降级**：只有 `fallbackAllowed=true` 才允许直连；安全阻断与不可降级决策终止加载。

---

## C. 统一 Proxy Decision

`ProxyDecisionEngine` 的入口为 `decide(runtime, rawUrl, headers, kindHint, forceProxy)`，输出：

`DIRECT`、`PROXY_REQUIRED`、`PROXY_PREFERRED`、`PROXY_UNAVAILABLE`、`BLOCKED_BY_SECURITY`。

决策顺序（代码审计）：

1. `ProxySecurity.validateUpstream` + `resolveChecked`；URL 非法、scheme 非 http(s)、userinfo、非法端口、回环/私网/链路本地/保留地址、DNS 空结果或解析异常 → `BLOCKED_BY_SECURITY`，`fallbackAllowed=false`。
2. `headers` 非空、kind 为 `hls` 或 `dash` → 至少 `PROXY_REQUIRED`。
3. 仅 `forceProxy` 且不需要 required 能力 → `PROXY_PREFERRED`。
4. 能力未就绪/缺少 HLS 或 DASH 能力 → `PROXY_UNAVAILABLE`（reason=`proxy_not_ready`/`proxy_capability_missing`）；该路径的 `fallback_allowed` 由引擎给出，Dart 侧仍要检查。
5. 能力就绪时：required → `PROXY_REQUIRED(fallback_allowed=false)`；preferred → `PROXY_PREFERRED(fallback_allowed=true)`；否则 `DIRECT`。

Dart 侧 `catvod_repository.dart`：

- `BLOCKED_BY_SECURITY` 直接抛 `SourcePlayException`，不探测、不请求代理地址、不直连。
- `PROXY_UNAVAILABLE` 且 `fallbackAllowed=false` 终止加载；没有原生通道时 `_localProxyDecision` 对 `needsProxy=true` 返回 `PROXY_UNAVAILABLE(fallbackAllowed=false)`，采取 **fail-closed**。
- 只有决策明确允许时才走 `withProxyUnavailable` 直连降级，并记录 `SOURCE_03_C proxy.fallback`。
- 决策 `request_id` 通过 `proxyMediaUrlForDecision(parentRequestId)` 传入首个代理 URL 的 `pr`，因此代理侧清单/分片事件可关联到同一播放决策。

验证：

- `ProxyDecisionSelfTest`：39 项通过（DIRECT/required/preferred、loopback、localhost、userinfo、DNS 空/异常、runtime 未就绪、安全阻断不可回退、request_id/trace、凭据作用域 host）。
- Dart 测试：安全阻断不直连、不探测、`fallbackAllowed=false` 抛错、无原生通道 fail-closed、DASH 必须代理、`proxyDecision` 字段透传、`parent_request_id` 透传。
- 真机：HLS 决策 `PROXY_REQUIRED`（`hls-rewrite`/`needs-headers`，host `devstreaming-cdn.apple.com`）；DASH 决策 `PROXY_REQUIRED`（host `dash.akamaized.net`）；安全阻断 `BLOCKED_BY_SECURITY`（`blocked address 127.0.0.0/8`）。

**状态：代码 PASS；自动化 PASS；Fold6 决策链 PASS；runtime-unavailable 直连降级的真机路径 NOT TESTED。**

---

## D. HLS Manifest

- `m3u8` 通过 `do=m3u8` 路由，先读取并改写，不误判为 segment。
- 请求头统一走 `HlsProxy.manifestHeaders`：移除 `Range`/`If-Range`/`Accept-Encoding`，发送 `Accept-Encoding: identity`，避免把 gzip 响应当作明文清单。
- `ProxyBody.readManifest` 处理 identity/gzip/deflate，设 4 MiB 上限；解析失败/HTML/JSON → 502，不伪装成功。
- 上游非 2xx 透传原状态，记录 `manifest_response(outcome=failed,error_category=upstream_http)`；不把 404/403 改成 200。
- `HlsManifest.java` 对 master/variant 的 URI 属性改写：`EXT-X-STREAM-INF`、`EXT-X-MEDIA`、`EXT-X-I-FRAME-STREAM-INF`、`EXT-X-IMAGE-STREAM-INF`、`EXT-X-RENDITION-REPORT`、`EXT-X-KEY`/`EXT-X-SESSION-KEY`、`EXT-X-MAP`、`EXT-X-PART`、`EXT-X-PRELOAD-HINT`；保留标签/属性、相对/绝对/查询/签名 URI 和编码语义。
- `manifest_request` 显式 `outcome=unobserved`；成功 `manifest_response(hls_master|hls_variant,success)` 后写 `manifest_rewrite`。

验证：

- `HlsManifestSelfTest`：101 项通过，含 master/variant、相对/绝对、签名查询、编码、Range、CHUNKED/错误响应、真实本地 MiniServer 端到端。
- Fold6 公网 Apple HLS（Release 2507）：master 原始 6291 B → 改写 15847 B（453 ms）；variant 6307 B → 35294 B（177 ms）；`manifest_rewrite` 有 `count`/`manifests`/`segments`。
- 设备安全阻断测试：本地回环清单在决策阶段被拒，`blocked_hits=0`、无 `manifest_request`。

**状态：代码 PASS；本地代理自动化 PASS；公网代理 Fold6 PASS；AES-128 真机未测（见 S）。**

---

## E. HLS Variant

- master 清单中的变体 URI 与音轨/字幕/iframe 媒体 URI 均进入 `do=m3u8` 或 `do=segment` 路由；不重复代理（`ProxyUrls.isLocalProxy` 识别回环 `/proxy`）。
- 保留原有标签、属性、带宽/分辨率、编解码与音轨关系；只改必要 URI，不重排/合并变体。
- 非 master 清单标记 `variant_request(decision_reason=variant-playlist, outcome=unobserved)`；成功记录 `manifest_response(hls_variant,success)` 与 rewrite 统计。
- `gzip/deflate` 清单由 `ProxyBody` 解码；BOM/编码错误走 502/`media_pipeline_error`。

验证：

- HLS 自测覆盖变体请求、相对 URI、CHUNKED、错误状态、本地代理端到端。
- Fold6 公网 Apple HLS：最终日志 185 行，5 个 manifest_response（master + variants），31 个 segment_response，`manifest_rewrite` 按 `count/manifests/segments` 输出。
- 截图 `_p10d_work/p10d_final_apple_hls.png` 中视频帧 PTS 前进至 1:59（测试时总时长 10:00），画面真实解码。

**状态：代码 PASS；自动化 PASS；公网代理 Fold6 PASS；HLS 直连应用内路径 NOT TESTED（应用对 HLS 强制 needsProxy）。**

---

## F. HLS Segment

- `ProxyDispatch` 的 `segment_proxy` 统一走 `MediaStreamProxy`，二进制流式转发，不进行文本转换。
- Range/If-Range：保留单段 Range；上游 206 保留 Content-Range/Length；上游 416 原状态透传；服务器忽略 Range 时按实际 200 处理。
- `HlsManifest` 改写 `EXT-X-MAP` 初始化段与 `EXT-X-KEY` 密钥 URI；密钥请求沿用同一 `ProxySecurity`/HeaderPolicy，不记录密钥内容。
- 上游 4xx/5xx 保留真实状态；HTML/JSON 伪装媒体 → 502；gzip 流式解码（仅无 Range 且声明 gzip 的流）。
- `segment_request` 发 `outcome=unobserved`；`segment_response`/`range_response` 记录 host/status/bytes/ms/media_type=`segment`。

验证：

- `MediaStreamSelfTest`：94 项断言通过，含 Range、206、416、gzip、重定向、跨站 Cookie 剥离、无 Referer 回落、HEAD、真实本地代理端到端。
- Fold6 Apple HLS（公网）：31 个 segment_response，字节合计 54,183,482 B；Range/206 正常（`status=206`）；首字节/完成时间见 O。
- 设备 HLS 播放中，视频帧持续解码前进；`logcat_hls_active.txt` 中记录 `MediaRouterService onAudioPlayerActiveStateChanged active=true`、`MediaFocusControl requestAudioFocus` 与 `AudioTrack` 创建；未做音频波形/听感采样（见 S）。

**状态：代码 PASS；自动化 PASS；本地代理 PASS；公网代理 Fold6 PASS（fMP4 + Range）；AES-128 加密分片真机 NOT TESTED。**

---

## G. DASH MPD

`DashManifest.rewrite(xml, mpdUri, runtime, headers, stats)` 为 namespace-aware DOM，禁止 DOCTYPE/外部实体，启用 `FEATURE_SECURE_PROCESSING` 与空外部 DTD/schema 访问；4 MiB 上限由 `DashProxy` 控制。

已实现：

- 解析 MPD → Period → AdaptationSet → Representation 的 BaseURL 继承链；解析 `Location` 并改写为 `do=mpd`。
- `SegmentTemplate` 全继承链合并（缺失属性补全、父级 `SegmentTimeline` 克隆到子级、子级 media 覆盖有效）；改写 `media`/`initialization`/`index`/`bitstreamSwitching` 为 `segmentTemplateUrl`。
- 模板变量 `$RepresentationID$`、`$Number$`、`$Number%05d$`、`$Time$`、`$Bandwidth$` 与 `$$` 保留；`resolveTemplate` 用临时 token 避免 `%05d` 触发 URI 非法转义；只编码一次查询/签名。
- `SegmentList`：改 `Initialization/RepresentationIndex@sourceURL`、`SegmentURL@media/index`；缺省 sourceURL/media 依赖 BaseURL 时，用 `needsBase` 判定并在具体文件 BaseURL 存在时插入代理 BaseURL。
- `SegmentBase`：改 `Initialization/RepresentationIndex@sourceURL`；单文件 BaseURL 改为 `do=segment`；目录型 BaseURL 清理并计入 `skipped`，不伪造可播地址。
- `UTCTiming` 保持不变（非媒体段 URL）；不合并 Representation、不改 timeline 语义、不重复编码。
- 输出 Content-Type `application/dash+xml; charset=utf-8`；输入 BOM 剥离；`<?xml`/`<MPD`/`<!--` 前缀校验；结构失败走 `media_pipeline_error(manifest_rewrite)` + 502。

验证：

- `DashManifestSelfTest`：45 项通过（模板变量/时间线继承/多层 BaseURL/SegmentList 缺省回退/SegmentBase/目录型 BaseURL skipped/Location/DOCTYPE 拒绝/非 MPD 拒绝/查询只编码一次）。
- `DashProxySelfTest`：37 项通过（BOM/gzip/302/Cookie 剥离/SSRF 开关/403 透传/HTTP 502/追踪 outcome）。
- Fold6 公网 Akamai DASH：MPD 原始 3060 B → 改写 10150 B（755 ms）；`manifest_rewrite`：`template=22`、`segments=0`（SegmentTemplate 场景）、`bases=0`、`count=0`；真机播放至多分钟，画面 PTS 前进（`p10d_final_dash_play.png`）。
- Fold6 静态 MPD 真实源成功；DASH 动态/live MPD + `UTCTiming` NOT TESTED。

**状态：代码 PASS；本地代理自动化 PASS；公网代理 Fold6 静态 MPD PASS；动态/live MPD PARTIAL（未测）。**

---

## H. DASH Segment

- Init、Video、Audio 分片均经 `do=segment`，由 `MediaStreamProxy` 共用 Range/Header/Cookie/SSRF 策略；不同 Representation 由 Media3 独立请求，不合并到同一 URL。
- `MediaStreamProxy` 上游 4xx/5xx 保留真实状态（404 即 404，不伪装 502），ProxySecurity 拒绝为本地 403，内部 transport 错误为 502。
- `ProxyUrls.segmentTemplateUrl` 保留 DASH 模板变量；Media3 展开 `$Number%05d$` 后请求代理 URL；代理 URL 的 `url=` 与 `h=` 正确编码，`pr` 携带父决策/清单请求链。
- 探测到 MPD `SegmentTemplate` 的 `initialization`、`media` 为 `do=segment` 前缀；非 2xx/HTML/JSON 不伪装成功。

验证：

- `MediaStreamSelfTest`（Range/206/416、重定向、凭据、并发流基础）与 `DashManifestSelfTest`/`DashProxySelfTest` 通过。
- Fold6 Akamai DASH：`diag_final_dash2.jsonl` 104 行，31 个 segment_response，6,593,021 B；`p10d_final_dash_play.png` 中画面 640x360/1000kbps/30fps，帧 PTS 10.2s；后续 `p10d_final_line_switch3.png` 出现 3840x2160 帧，证明多 Representation 选择与解码；`p10d_final_outer_dash4.png` 帧 PTS 5:35.733，持续播放。
- 设备 DASH 404：`diag_dash_404.jsonl` 20 行，`manifest_response status=404` 4 次重试，`playback_error ERROR_CODE_IO_BAD_HTTP_STATUS`，未将 404 伪装为成功。
- DASH 动态清单、加密 DASH（若源提供）NOT TESTED。

**状态：代码 PASS；本地代理自动化 PASS；公网代理 Fold6 PASS；动态/加密 DASH NOT TESTED。**

---

## I. Header / Cookie / Referer / Range

- 头白名单：UA、Referer、Origin、Accept、Accept-Language、Accept-Encoding、Cookie、Authorization、Range、If-Range、X-Requested-With；最大 4096 B；丢弃未知头、CR/LF。
- 凭据作用域：`ProxySecurity.credentialScopeHost(initialHost, headers)`；有效 Referer Host 优先，否则回落原始媒体 Host；每跳重算，`Cookie`/`Authorization` 仅发送到作用域 Host；跨 Host 重定向剥离并以 `cookie_scope_check` 记录 `blocked=true`、reason=`cross_host_credentials_stripped`、`decision_reason=credential_scope`（不含实际头值）；重定向回到同 Host 时可重新按规则放行。
- `HlsProxy`/`DashProxy` 清单请求同样遵守凭据作用域，而非只对 segment 生效。
- `Range`/`If-Range` 在 segment 层保留；清单请求移除 Range/If-Range；gzip 解码仅在无边段 Range 的流上使用；上游 206/416 语义保留；服务器忽略 Range 时返回 200 不伪造 206。
- 诊断层禁止记录完整 Cookie/Authorization/Token/签名 URL：`ProxyDiag` 丢弃含 url/cookie/authorization/token/secret/path/query 的键及含 `://` 的值；Dart `sanitize` 拦截敏感字符串。
- 生命周期：Header 由每次 play/decision 构造，不引入全局共享 Cookie Jar；多站点并行时响应各自封闭。

验证：

- `MediaStreamSelfTest` 94 项（T13 跨站剥离、T13b 302 跨站剥离、T14b 无 Referer 回落、Range/206/416、重定向 Cookie 行为）。
- `RedirectHeaderSelfTest` 27 项；`UpstreamTransportSelfTest` 103 项 + 2 跳过（见 M）。
- `ProxyDecisionSelfTest` 的 `credentialScopeHost` 用例。
- Fold6：Apple HLS/DASH 真实请求工作；设备 `dumpsys`/diag 未见 Cookie/Authorization 值；诊断日志只含 host/status/bytes/ms 等白名单字段。
- 多站点同时播放/并发 Session 隔离：自动化逻辑覆盖，Fold6 未做并行多站压力验证（S）。

**状态：代码 PASS；自动化 PASS；公网代理 Fold6 PASS；多站点真机并发 NOT TESTED。**

---

## J. SSRF

`ProxySecurity` 和 `UpstreamTransport` 的防线：

- 仅允许 `http`/`https`；拒绝 userinfo、localhost、`.localhost`、`.local`、单标签域名；端口范围 1..65535。
- DNS **全量**解析，任一地址为回环、RFC1918 私网、链路本地、保留/文档/组播/IPv6 ULA/mapped/NAT64/6to4 等禁止段即拒绝；非字符串域名；解析失败/空结果/异常拒绝。
- 每一跳（包括 302）重新解析与校验；`openPinned` 连接前核对 peer 地址；HTTPS SNI + endpoint identification；默认最多 5 跳重定向；环路检测；非法 Location/超限/目标被 SSRF 拦截记录 `redirect_rejected`。
- `allowLoopbackForTest` 仅 package-private，Release 默认关闭，不放宽生产策略；无测试白名单进入生产路径。
- 每跳经 HeaderPolicy 复算凭据作用域与白名单。

验证：

- `UpstreamTransportSelfTest` 103 通过 + 2 SKIP：覆盖非 http(s)、userinfo、私网/回环/链路本地/文档/组播、IPv6、mapped/NAT64/6to4、DNS 解析到私网、公网重定向内网、DNS 结果变化/混合地址、重定向目标非法、Host 头/头注入等。
- `ProxyDecisionSelfTest` 39 通过：loopback/localhost/userinfo/DNS 空或异常均在决策阶段 `BLOCKED_BY_SECURITY`。
- `DashProxySelfTest`/`HlsManifestSelfTest`/`MediaStreamSelfTest` 测试模式可回环；生产模式（开关关闭）回环被拒。
- Fold6 Release 安全测试：源 `local-should-be-blocked.m3u8` → `BLOCKED_BY_SECURITY`，fixture `blocked_hits=0`，无清单请求；`diag_final_sec.jsonl` 记录阻断原因。
- 实际 DNS rebinding 竞态（攻击者在预解析与连接之间切换 DNS）未在真机/外网做独立演练；代码以全量解析 + 逐跳解析 + pinned peer 覆盖；该项标 **NOT TESTED（独立竞态实验）**，不降低代码结论。

**状态：代码 PASS；自动化 PASS；本地代理 PASS；公网代理 Fold6 安全阻断 PASS；DNS Rebinding 独立竞态实验 NOT TESTED。**

---

## K. 失败与降级

| 场景 | 行为 | 证据 / 状态 |
|---|---|---|
| SSRF/非法 URL/内网 DNS/userinfo | `BLOCKED_BY_SECURITY`，不探测不直连，fallbackAllowed=false | 自测 + Fold6 安全源，PASS |
| 决策通道缺失且需代理 | Dart fail-closed：`PROXY_UNAVAILABLE` fallbackAllowed=false，抛错 | Dart 自动化 PASS |
| 代理能力未就绪（非安全） | `PROXY_UNAVAILABLE`；仅当 fallbackAllowed 才降级；否则终止 | 自动化 PASS；真机 runtime-unavailable NOT TESTED |
| 上游 403 | 透传 403，`manifest_response`/`segment_response` 失败；区分本地 ProxySecurity 403 与内部 502 | 本地测试 PASS |
| 上游 404 | 透传 404；设备 DASH 404 测试中 Media3 得到 `ERROR_CODE_IO_BAD_HTTP_STATUS`，应用重试 4 次后失败 | Fold6 PASS（错误未被伪装） |
| 代理传输超时 | 本地 502 + `media_pipeline_error(transport)`；Media3 记录 `ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT` | Fold6 PARTIAL：Mux CDN 偶发 8s connect timeout，Apple Akamai/DASH 路径稳定 |
| Manifest HTML/JSON/格式错误 | 502（不伪装媒体） | `DashProxySelfTest`/Hls 自测 PASS |
| DASH 能力缺失 | 不再降级为“dash-proxy-unsupported 直连”；按代理能力决定（历史测试已更新） | Dart 自动化 PASS |
| 网络错误后的地址刷新 | 苹果刷新线路：首次 URL 的 404 触发重试，后重新调用 `proxyDecision`（px-1203）并成功播放 | Fold6 PASS（`play_requests n=1,n=2`，`player_initialized`） |
| 网络故障后的自动恢复 | 传输层超时后 55s 内只看到同一代理 URL 的重试，未触发新的 Spider 解析；错误经诊断上报 | Fold6 PARTIAL（未自动恢复；不伪造成功） |

关键 403 区分：

- **目标真实 403**：代理 403 状态 + `manifest_response/segment_response outcome=failed`、`error_category=upstream_http`。
- **ProxySecurity 主动拒绝**：不回源，HTTP 403（或决策阶段阻断）+ `proxy_security_check`、`decision_reason=blocked_address`。
- **上游/代理内部 403 或 502**：由代理结果与 `media_pipeline_error` 区分；不从外部状态码猜测安全结论。

**状态：PASS（边界与安全阻断）/ PARTIAL（网络故障自动恢复与 Mux CDN 稳定性）。**

---

## L. 统一诊断

- 复用 `PlaybackErrorBridge.kt` / `PlaybackErrorDiagnostics` / `playback_error.v2`，未新增独立错误系统。
- `DiagEvent` 共 28 类：新增 15 类为 `proxy_decision`、`proxy_security_check`、`manifest_request`、`manifest_response`、`manifest_rewrite`、`variant_request`、`segment_request`、`segment_response`、`redirect_received`、`redirect_rejected`、`range_request`、`range_response`、`cookie_scope_check`、`proxy_fallback`、`media_pipeline_error`。
- `ProxyDiag.trace` 自动注入 `request_id`、`parent_request_id`、`source_id`、`request_stage`、`proxy_mode`、`byte_count`、`duration_ms`；`_request` 事件为 `unobserved`，错误/拒绝为 `failed`；request context 在 `ProxyDispatch.reply` 的 `beginRequest`/`endRequest` 中严格配对。
- `proxyDecision` 的 trace 输出 action/reason/decision_reason/kind/fallback_allowed/host_domain/outcome/request_id；`proxyMediaUrlForDecision` 把该 `request_id` 作为 `parent_request_id` 写入首个 `pr`，后续 manifest/variant/segment 的 `pr` 自动继承并形成链。
- 新增 15 个事件的字段白名单在 **Dart `diag_event.dart`** 中与 Java trace 对齐；Dart 通道识别 `contract=proxy_trace.v1`，忽略未知键，按白名单映射 outcome；`manifest_rewrite` 输出 `count/manifests/segments/skipped/bases/template`。
- 脱敏：键名含 url/cookie/authorization/token/secret/path/query 的字段丢弃；值含 `://` 丢弃；超长截断；Cookie/Authorization 的实际值不在诊断中。
- 可定位示例：
  - HLS 正常：`proxy_decision px-1056` → `manifest_request px-1057 (parent px-1056)` → `manifest_response hls_master px-1057` → 3 个 variant 请求 `px-1058/1059/1060` → `player_initialized`。
  - DASH 正常：`proxy_decision px-1001` → `manifest_request px-1002` → `manifest_response 200/3060B/755ms` → `manifest_rewrite template=22` → 40 个 `segment_request` 共享父链 → `player_initialized`。
  - DASH 404：`manifest_response status=404/outcome=failed` → 重试 4 次同一 px 链 → `playback_error`；未产生成功事件。

验证：

- `test/playback_diag_test.dart` T01 校验 28 事件白名单；T14–T22 旧通道回归；新增 T23 校验 `proxy_trace.v1` 合同、未知键丢弃、outcome 归一、未知 evt 忽略；T23 与其它定向测试合计 44 项全部通过。
- Flutter 全量 2846 passed / 9 skipped。

局限：Dart `sid` 仍用最近 Dart 事件 ±3s 时间窗匹配，原生 trace 在慢请求或跨播放器会话时可能显示 `sid='-'`；`source_id=proxy` 是固定代理来源标识，不能替代业务 source id；未做日志性能/磁盘容量压力测试。

**状态：代码 PASS；自动化 PASS；Fold6 设备日志链 PASS。**

---

## M. 自动化与静态分析

| 项目 | 命令/范围 | 结果 | 状态 |
|---|---|---|---|
| JVM 自检（JDK21） | 9 个 main 测试（HlsManifest、MediaStream、ProxyRuntime、RedirectHeader、UpstreamTransport、ProxyDiag、DashManifest、DashProxy、ProxyDecision） | 565 passed / 2 skipped | PASS |
| Flutter 定向测试 | `flutter test --no-pub test/p10_b3_network_format_test.dart test/playback_diag_test.dart` | 44 passed | PASS |
| Flutter 全量 | `flutter test --no-pub`（PATH 加 flutter_js DLL） | 2846 passed / 9 skipped | PASS |
| 静态分析 | `flutter analyze --no-pub lib` | 0 errors / 383 warnings+infos（既有基线，新增代码无 error） | PASS（warnings 未清理） |
| Java/Kotlin 编译 | JDK21 `:app:compileDebugJavaWithJavac :app:compileDebugKotlin --offline` | BUILD SUCCESSFUL | PASS |
| Release 构建 | CMake 3.22.1 + `gradlew :app:assembleRelease --offline --console=plain --no-daemon` | APK 41,866,303 B；10m45s；664 tasks / 42 executed | PASS |

说明：

- 环境：JDK21=`D:\dev\jdk21`、Android SDK=`D:\dev\android-sdk`、Flutter=`D:\dev\flutter\bin\flutter.bat`；Flutter 测试需把 `flutter_js-0.8.7\windows\shared` 放入 PATH；首次因默认 JDK17 无法编译 `:kernel`，已改用 JDK21；Release 因 SDK 缺 CMake 3.22.1，安装 `cmake;3.22.1` 后构建成功。
- 测试模式回环仅 `*SelfTest` 使用 package-private `setAllowLoopbackForTest`；生产 Release 默认关闭；测试未删除/屏蔽断言。
- `UpstreamTransportSelfTest` 2 skipped 原因：`example.com` 在测试环境解析到 `198.18.0.0/15`，被 SSRF 规则拦截，保留 SKIP 语义。
- `git diff --check` 对既有 CRLF 文件的新增行报告 CR（不是功能错误）；`flutter analyze` 的 383 条既有 warning/info 未在本阶段扩大清理。

---

## N. Fold6 内外屏真机验收

设备：`SM-W9025`、Android 15、内屏 1856×2160（约 707.0×822.9 dp）、外屏 968×2376（约 368.8×905.1 dp）；外屏通过 `adb shell cmd device_state state 0` 切换为真实外屏，截图 `2376×968` 横屏（系统外屏面板，非人工物理合盖）。APK 为 Release `2507`（已实装）。

| 场景 | 结果 | 证据 | 状态 |
|---|---|---|---|
| 内屏 HLS 代理 | Apple HLS master/variant/31 segments，画面 PTS 推进，manifest/segment 全经代理 | `p10d_final_apple_hls.png`、`device_logs/diag_final_apple_hls.jsonl` | PASS |
| 内屏 DASH 代理 | Akamai MPD 3060→10150 B，31 segments，画面 PTS 10.2s，`manifest_rewrite template=22` | `p10d_final_dash_play.png`、`device_logs/diag_final_dash2.jsonl` | PASS |
| 内屏 HLS 直连 | 应用对 HLS 强制 `needsProxy`，没有直连路径 | 代码策略 + 日志 | NOT TESTED（不可在现有策略下测试） |
| 内屏 DASH 直连 | 应用对 DASH 强制 `needsProxy` | 代码策略 + 日志 | NOT TESTED（同上） |
| 线路切换 | 「更多→切换线路」从苹果 HLS 切到公网 DASH，fixture play_requests 记录两次请求，px-1149 kind=dash，`player_initialized` 5151ms | `p10d_final_line_switch3.png`、`device_logs/diag_final_line_switch3.jsonl`、fixture `/__state` | PASS |
| 网络故障 | `netfail` 线路：传输超时、8 次 `manifest_request`、2 次 `playback_error ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT`；55s 内同代理 URL 重试但无新解析 | fixture state n=1；`device_logs/diag_final_network2.jsonl`（23 行，无 segment_response） | PARTIAL |
| 地址刷新 | 苹果刷新线路：首次 404 触发三次错误→重新 `proxyDecision`（px-1203）→成功播放；`play_requests n=1,n=2` | `p10d_final_refresh_play.png`、`device_logs/diag_final_refresh.jsonl` | PASS |
| 外屏 HLS 代理 | 外屏状态下 Apple HLS 画面 PTS 至 49s；258 行、38 segments | `p10d_final_outer_hls2.png`、`device_logs/diag_final_outer_hls.jsonl` | PASS |
| 外屏 DASH 代理 | 外屏 DASH 画面帧 PTS 5:35.733；持续播放至 42→88 segments | `p10d_final_outer_dash4.png`、`device_logs/diag_final_outer_dash4.jsonl`、`device_logs/diag_final_outer_dash6.jsonl` | PASS |
| 外屏连续播放 | DASH 从内屏折到外屏继续播放；`outer_dash4` 42 segments（PTS 5:35.733）→ `outer_dash6` 88 segments，日志无 playback_error | `device_logs/diag_final_outer_dash4.jsonl`、`device_logs/diag_final_outer_dash6.jsonl` | PASS |
| 外屏进度/控制栏 | 暂停后 `paused` 与 3s 后截图完全相同（同一帧 PTS 6:10.7）；继续后 PTS 6:18.867；进度条/选集/更多弹出正常 | `p10d_final_outer_dash_paused.png`、`p10d_final_outer_dash_resumed.png`、`p10d_final_outer_dash_resumed2.png`、`p10d_final_outer_more_sheet2.png` | PASS |
| 音频轨道/焦点（真机） | 播放期间 MediaRouter `active=true`、`MediaFocusControl requestAudioFocus`、创建 `com.m3catvod` AudioTrack（`USAGE_MEDIA`/`CONTENT_TYPE_MOVIE`），视频帧 PTS 同步前进；未抓音频波形或做听感采样 | `device_logs/logcat_hls_active.txt` 及设备 `dumpsys audio` 输出 | PASS（轨道/焦点证据） |
| 折叠切换 | DASH 内屏→外屏→内屏连续，内屏帧 PTS 7:02.300，109 segments | `p10d_final_dash_unfold.png`、`device_logs/diag_final_dash_unfold.jsonl` | PASS |
| 安全阻断（设备） | `local-should-be-blocked.m3u8` → `BLOCKED_BY_SECURITY blocked address 127.0.0.0/8`；fixture blocked_hits=0，无 manifest 请求 | `diag_final_sec.jsonl`、fixture `blocked_hits=0` | PASS |

补充：

- 设备内屏/外屏切换通过系统 `device_state` 实现，未做人工物理合盖；外屏截图分辨率 2376×968（设备外屏物理 968×2376 的横向画面）。
- `切换线路` 会按当前 episode 名称在下一线路中找同集；若当前播放的是「苹果地址刷新」而非「第1集」，切换到公网 DASH 时正确提示「目标线路没有找到当前集，已保持当前播放」，这是线路匹配语义，不是代理失败。
- 外屏「切换线路」的最后一步已通过「从详情页选择公网 DASH 第1集 → 折到外屏」完成 DASH 代理播放；未强制在播放中再次切换线路（内屏已有同功能证据）。

**状态：真机主路径 PASS；直连两项 NOT TESTED（策略不可达）；网络故障自动恢复 PARTIAL。**

---

## O. 性能指标（实测/对照，不宣称提速）

测量条件：Fold6 Release 2507、设备当前网络、公网源；指标来自 `playback_diag.jsonl` 的 `manifest_response`/`segment_response`，总量/吞吐为日志内总和，不代表墙钟吞吐。

| 测试 | 规模 | Manifest 延迟 | Segment 延迟（median / p95 / max） | 吞吐（合计） | 最大并发 |
|---|---|---|---|---|---|
| Apple HLS 代理（内屏） | 31 segments / 54,183,482 B | 5 次：median 176 ms，max 453 ms | 70 / 259 / 758 ms | 13.97 MB/s | 2 |
| DASH 代理（内屏） | 31 segments / 6,593,021 B | 1 次 1386 ms（另一段 MPD 755 ms） | 1186 / 1953 / 6142 ms | 0.16 MB/s | 2 |
| Apple HLS 代理（外屏） | 38 segments / 94,091,551 B | 未单列 | 98.5 / 257 / 289 ms | 20.03 MB/s | 2 |
| DASH 代理（外屏） | 74 segments / 18,224,445 B | 1059 ms | 1300 / 2317 / 5582 ms | 0.17 MB/s | 2 |

设备 `/system/bin/curl` 直连对照（非 app 策略，仅网络基线；段大小/码率不同，不能直接得出代理加速结论）：

- Apple HLS v5 `main.mp4` Range 1,508,000 B：3 次 total 0.497/0.262/0.143 s，TTFB 0.271/0.195/0.074 s，3.04/5.76/10.55 MB/s。
- Apple HLS v5 `prog_index.m3u8` 6307 B：total 0.226/0.094/0.076 s。
- DASH MPD 3060 B：total 0.985/0.936/0.989 s。
- DASH 640x360_1000k 分片 371,770 B：total 2.560/2.662/2.580 s，TTFB 1.903/1.266/1.040 s，约 140 KB/s（单次 404 验证 `_00001` 不存在，`_0` 为 706 B init）。

内存（`dumpsys meminfo com.m3catvod`，单次采样）：播放中 PSS 431,435 KB / RSS 600,860 KB；停止后 PSS 438,710 KB / RSS 610,872 KB；Native Heap PSS 70,527→71,199 KB；Dalvik Heap 40,362→19,247 KB。

**状态：PARTIAL。** 已获得实际清单/分片/内存数据与直连网络基线；未做隔离的 CPU/代理自身开销基准、长时间稳定性、4K/多路并发吞吐统计；不同源的码率与分片组合不同，不将数值差异解释为加速。

---

## P. 生命周期

代码审计结论：

- `ProxyDispatch.reply` 用 `try/finally` 配对 `ProxyDiag.beginRequest`/`endRequest`，异常不丢失请求上下文。
- HLS/DASH 清单响应由 `try/finally` 关闭；`ProxyBody.readManifest` 在解码后关闭输入；不写临时媒体文件。
- `MediaStreamProxy` 对 HEAD 提前关闭响应流；流式响应通过 `ProxyDispatch.StreamReply.stream` 负责完成/关闭；取消 token 断开上游；上游 4xx/5xx 路径也走 finally。
- `UpstreamTransport.open` 重定向关闭旧 socket；`Response.abort` 可在取消时关闭连接。
- `ProxyUrls` 只从 request context 读 `pr`，不外泄全局状态；`ProxyDiag` 使用 ThreadLocal/每请求 map。
- 播放停止后不再产生分片请求；代理监听生命周期仍由应用会话持有，未单独验证监听销毁。

设备实测：

- 在 DASH 播放中点返回并停止播放，`segment_request` 计数在 2s 与 10s 均固定为 197，无继续请求；进程仍存活（无崩溃）。
- 播放中 DASH/ HLS 并发请求峰值 2；重试由 Media3/播放恢复流程发起，代理侧不无限递归。
- SharedPreferences 测试前后恢复：备份 SHA-256 `1BA00F325EC61FB1F468E1B18FB4495E7A7555A995E1437A3D8A386AD7DBE07A`，恢复后设备 SHA-256 相同；测试未污染真实观看历史。

**状态：代码/控制面 PASS；停止播放 PASS；长时间泄漏/压力测试 NOT TESTED。**

---

## Q. APK 构建

| 项 | 值 |
|---|---|
| 版本 | versionCode `2507` / versionName `0.1.0` |
| 文件 | `build/app/outputs/flutter-apk/app-release.apk` |
| 大小 | 41,866,303 B |
| SHA-256 | `E0858BA2F7357DA4618F4DF77B323AC3CA616EC93C853328BC7D7B1657220540` |
| 构建方式 | Flutter/Android Release；JDK21；`cmake;3.22.1` 安装到 `D:\dev\android-sdk\cmake\3.22.1`；`gradlew :app:assembleRelease --offline --console=plain --no-daemon` |
| 安装验证 | Fold6 `adb install -r` 成功；`dumpsys package com.m3catvod` 显示 versionCode 2507 |

APK 为最终源码（含 `DashProxy.traceFields` 修复）构建；设备验证使用的是该 APK，未使用旧 2506/旧 2507 包冒充。

---

## R. Git 与远端核验

- 基线：`dead165e64cb7bf84e2a99b3a4649072b6eec2ae`（开工前 `HEAD=origin/main=ls-remote`）。
- P10-D 代码提交：
  - `2c85819` — `P10-D: complete HLS/DASH proxy pipeline and unified decision`（16 files，2212 insertions / 39 deletions）
  - `6174d8bb00e92586ca2b7403f2289b7c6744a117` — `P10-D: wire unified proxy decision and playback diagnostics`（9 files，1011 insertions / 55 deletions）
- 本报告提交：待本文件完成后生成；推送后以交付消息中的最终 SHA 为准。
- P9 保护：代码提交前后逐项核对 `_p10d_work/p9_before_commit.txt`（27 项）与工作区；P9 文件未进入任何 P10-D commit。
- 暂存纪律：全部 commit 使用显式文件 `git add -- <paths>`；未使用 `git add -A`/`git add .`/force push/reset/clean。
- 远端：https://github.com/zuopie2024/MAZHA.git `refs/heads/main`；最终 `HEAD=origin/main=git ls-remote` 的三方比对结果见最终交付回复（本文件自身提交后会产生新的 HEAD，故不在文内回填自引用 SHA）。

**状态：P10-D 代码提交与本地集成验证 PASS；本报告随独立提交推送，最终 HEAD/远端三方比对见交付消息。**

---

## S. 未解决问题与风险

1. **Mux CDN 超时（真机）**：测试过程中 Mux HLS 多次出现 8s connect timeout / `SocketTimeoutException` 与代理 502；Apple 与 DASH 源可稳定播放。当前 `UpstreamTransport.openPinned` 对多地址顺序尝试且单地址 connect timeout 为 8s，在 IPv6/IPv4 混合解析或高丢包下会放大首屏延迟。建议后续引入 Happy Eyeballs/自适应连接超时，但未在本阶段改动。
2. **网络故障自动恢复（PARTIAL）**：`netfail` 线路在 55s 内仅重试同一代理 URL，没有新的 Spider 解析；`苹果地址刷新` 线路可在 404/HTTP 错误后重新解析并恢复。是否需要更积极的地址刷新策略待产品/故障恢复策略确认。
3. **DASH dynamic/live MPD + UTCTiming**：本阶段只验证静态 MPD；live/动态更新、多 Period、`UTCTiming` 时钟同步未做真机验证。
4. **HLS AES-128 / 复杂密钥**：代码处理 `EXT-X-KEY`/`MAP` 并记录安全路径，但公网真机样本是 fMP4（无加密），未做 AES-128 真机播放与密钥请求验证。
5. **多 BaseURL / 多 Period**：DASH 只对当前选中 BaseURL 链改写，未实现多个备用 BaseURL 的客户端故障切换；多 Period 场景未做设备测试。
6. **DNS Rebinding 独立竞态演练**：代码已全量解析、逐跳复检、`openPinned` 对 peer 核对；但未在本阶段用攻击性 DNS 切换做实时竞态演练；现有自动化覆盖解析结果变化与混合地址。
7. **性能与内存**：未做隔离的代理自身 CPU/GC 基准、长时间播放/重复切换泄漏测试；当前内存数据为单次采样；DASH 源段大小与 Apple 不同，吞吐对比不可直接推断加速。
8. **应用内直连 HLS/DASH**：`MediaPlanBuilder` 对 HLS/DASH 强制代理，因此无法在现有产品路径验证直连；仅用 `curl` 做了网络基线，不计入产品直连验收。
9. **高并发多站点 Session**：每请求 Header/Cookie 作用域与无共享 Cookie Jar 已实现，但 Fold6 未做多站点并行播放压力测试；测试期间 SharedPreferences 已恢复，未污染真实数据。
10. **低风险代码清洁**：`HlsProxy` 存在旧 `readCapped` 未使用与旧注释；`git diff --check` 在既有 CRLF 文件上报告 CR；Flutter analyze 仍有既有 warnings/infos；不阻塞本阶段功能，但建议后续整理。
11. **代理不可用降级语义**：引擎在 runtime/cap 未就绪时返回 `PROXY_UNAVAILABLE` 且可带 `fallback_allowed=true`；Dart 仅在明确允许时直连，安全阻断永不回退；该 runtime-unavailable 真机降级路径未测试，需在后续确认对带自定义头的 HLS/DASH 是否应保持 fail-closed。
12. **设备/源限制**：测试使用 Apple/DASH 公共测试源与小规模 fixture；没有真实授权业务源、DRM/付费签名源、长时播放和弱网矩阵，结论不代表所有商业源。

---

## 最终必答 10 问

1. **HLS 是否真正具备完整代理能力？**
   是，针对 master/variant/fMP4/TS 分片、相对/绝对/签名 URI、Range/206、Header/凭据隔离、错误透传与诊断均已闭环；Apple HLS 在 Fold6 内/外屏实播，185/258 行诊断、31/38 分片。AES-128 真机内容未验证（代码/自动化支持 `EXT-X-KEY`/`EXT-X-MAP`），live/加密源应继续补测。

2. **DASH 是否真正具备完整代理能力？**
   静态 MPD 能力完整：BaseURL 链、SegmentTemplate/Timeline/List/SegmentBase、模板变量、Location、Init/Video/Audio 段、Range/206、错误透传均有实现与自测；Akamai 源在 Fold6 内外屏实播至 5:35+，多 Representation 画面出现。动态/live MPD、UTCTiming、多 BaseURL 故障切换未验证；因此结论是“静态 DASH 完整通过，动态/直播仍 PARTIAL”。

3. **Manifest 和 Segment 是否使用同一套安全决策？**
   是。首跳由 `ProxyDecisionEngine` 统一决定，代理入口 `ProxyUrls` 不能绕过；每个 manifest/variant/segment 请求以及每一次重定向都经过 `ProxySecurity` + DNS/IP 校验、HeaderPolicy 和 SSRF 规则；`request_id` 链贯穿决策→Manifest→Variant→Segment。安全阻断永不直连。

4. **Cookie 和 Header 是否正确隔离？**
   是（实现与自动化层面）：仅白名单头转发；Cookie/Authorization 按 `credentialScopeHost`（有效 Referer Host，否则原始媒体 Host）判定；跨 Host 每跳剥离，重定向复检，历史 Cookie 不进入诊断；无全局共享 Cookie Jar。多站点并发真机压力测试未做，但单请求作用域链路已由 94 项 Media 自测、27 项 Redirect 自测和决策自测覆盖。

5. **Range 请求是否完整？**
   是：segment 层保留 Range/If-Range，支持 206/416，服务器忽略 Range 时返回真实 200；清单请求移除 Range；206/416 与真实 4xx/5xx 透传；本地自测与 Fold6 Apple HLS 206 分片均通过。

6. **SSRF 是否可靠保护？**
   代码与自动化层面较强：scheme/userinfo/端口/域名/IPv4/IPv6/mapped/NAT64/6to4/私网/回环/链路本地/文档/组播预留，DNS 全量解析、逐跳复检、peer 核对、TLS SNI/主机名校验、重定向逐跳拦截均有覆盖；Release 真机回环请求被 BLOCKED_BY_SECURITY 且 fixture `blocked_hits=0`；生产策略未放宽。唯一保留是未做独立 DNS Rebinding 攻击竞态演练，因此不宣称绝对，标 **PASS（实现/自动化/设备安全阻断）+ NOT TESTED（独立竞态实验）**。

7. **代理失败是否正确降级？**
   安全阻断（SSRF/非法 URL/内网/DNS/userinfo）永不降级；决策不可用 fail-closed；仅 `fallback_allowed=true` 的逻辑才允许直连；真实 403/404 区分目标/本地安全拒绝/内部 502 并传播到 Media3；地址刷新线路实测可在 404 后重新决策并恢复。网络传输超时线路未在 55s 内自动重新解析，故降级策略总体 PASS、超时自动恢复 PARTIAL；Mux CDN 稳定性是后续重点。

8. **能否通过日志定位媒体请求失败？**
   能。28 类诊断事件、15 类代理事件、统一 `request_id`/`parent_request_id`/`source_id`/`stage`/`proxy_mode`、状态/字节/耗时/错误分类/决策原因形成可追踪链；4xx 透传、安全阻断、传输失败等均带独立事件。已验证 px-1056→px-1057→variant、px-1001→px-1002→segments、DASH 404 连续失败链；日志不含 Cookie/Authorization/完整 URL。局限是 `sid` 时间窗近似，原生 trace 在慢请求时可能 `sid='-'`，且未做日志性能/磁盘压力测试。

9. **Fold6 是否完成代理播放真机验证？**
   是（主路径）：内屏 HLS 代理、内屏 DASH 代理、公网 HLS/DASH 真实播放与解码；内屏线路切换；404 地址刷新恢复；安全阻断；外屏 HLS/DASH 代理、暂停/继续、进度条/控制栏、内外屏折叠切换连续播放均已验证，截图/日志与 fixture 状态留证。HLS/DASH 直连因应用策略强制代理为 NOT TESTED；网络故障自动恢复为 PARTIAL；操作使用系统 `device_state` 切外屏，不是人工物理合盖。

10. **当前 Media3 是否已满足 MAZHA 生产播放需求？**
   **尚未完全满足，但已达到可继续完善 Media3 的阶段**：静态 HLS/DASH 代理与 Fold6 内外屏播放链路可用，安全/诊断链完整；不足在动态 DASH/live、HLS AES-128、DNS Rebinding 独立竞态、多站点并发、长时间稳定性、弱网超时自动恢复与性能隔离基准，以及 HLS/DASH 直连路径未被产品允许验证。**建议：继续完善 Media3 与现有代理架构，暂不切换到 FongMi Kernel 生产模式；在补齐 live/加密/弱网/长时间证据后，再决定是否启动 FongMi Kernel 双轨预研。** 不建议现在以“全链路已完全生产就绪”作为结论。

---

## 附：提交文件清单

代码提交 1（`2c85819`）：

- `android/catvod/src/main/java/com/m3catvod/proxy/{DashManifest,DashProxy,HlsProxy,MediaStreamProxy,ProxyBody,ProxyDecisionEngine,ProxyDiag,ProxyDispatch,ProxySecurity,ProxyUrls,UpstreamTransport}.java`
- `android/catvod/src/test/java/com/m3catvod/proxy/{DashManifestSelfTest,DashProxySelfTest,HlsManifestSelfTest,MediaStreamSelfTest,ProxyDecisionSelfTest}.java`

代码提交 2（`6174d8b`）：

- `android/app/src/main/kotlin/com/m3catvod/{CatVodBridge,ProxyDiagBridge}.kt`
- `lib/catvod/{catvod_api,catvod_repository}.dart`
- `lib/diag/{diag_event,playback_diag,proxy_diag_channel}.dart`
- `test/{p10_b3_network_format_test,playback_diag_test}.dart`

报告：本文件。

