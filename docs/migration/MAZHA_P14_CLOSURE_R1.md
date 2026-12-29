# MAZHA P14-CLOSURE-R1 收口报告（A–F）

日期：2026-12-29（Asia/Shanghai）  
工程：`M3CatVod`（MAZHA）  
基线提交：`aea6b5c18d95f7b6c1e892f75e849f070e928bb5`（`main`）  
验证设备：Samsung Galaxy Z Fold6（`SM-W9025`，`RFCX61NMQQM`，Android 15，内屏 1856×2160 / 420dpi = 707.0×822.9dp，外屏 968×2376 = 368.8×905.1dp；折叠态通过 `cmd device_state state 0/3` 切换）  
最终构建：`versionCode 4586`（`build-number 2586`），`app-arm64-v8a-release.apk`，19,798,871 bytes，SHA-256 `2FD975C0058DF9A16916C24CD8AEEC8787C364DEF92E10C6743D331AF2FB50BF`

> 本文所有“PASS”都以 2026-12-29 的 Fold6 真机、真实网络或对应测试证据为限；未做的平台/版本验证明确标为 PARTIAL / NOT TESTED，不用截图或静态推断冒充真机结论。

## 0. 开工保护与结果总表

开工前保存并核对：

- 27 个 P9 受保护文件 SHA-256 快照：`../evidence/p14_closure_r1/p9_sha256_before.txt`，收口时 27/27 与开工快照一致（`P9_DIFF=0`）。
- 既有 P9/P10 未提交 WIP：`../evidence/p14_closure_r1/p9p10_wip_before.patch`（70,216 bytes）与 `p9p10_wip_stat_before.txt`；全程未暂存、未提交、未 reset/clean。
- 从未使用 `git add -A` / `git add .`；本阶段文件按显式路径提交。

| 项 | 结论 | 说明 |
|---|---|---|
| A 开工保护与基线 | PASS | HEAD、远端、P9 快照、WIP 快照、基线 APK 记录齐全；P9 27/27 未动 |
| B Guard/Spider 交互统一 | PARTIAL | Guard 多 provider QR、chooser、Toast、生命周期、官方网盘授权区分已真机验证；Bili/Alllive/Music 自定义输入、Pan 排序、LE 弹幕搜索、权限引导仍是原生 AlertDialog，逐项列为剩余项 |
| C MaterialGlass 播放器生产接入 | PARTIAL | 生产 HUD 已切到统一 `MaterialGlass`，真实视频、暂停/快退快进、悬浮菜单、内/外屏、关闭回退均真机验证；低版本 Android、低端机 GPU/长时热、TalkBack 实测未完成，不标 PASS |
| D B 站 invalid URL | PASS | 从原始订阅真实播放成功（真实 DASH 媒体帧、暂停/±10s/恢复）；非 mock/静态 URL，安全校验、P12 代理、逐跳校验未放松 |
| E QuickJS Windows DLL | PASS | 测试环境配置落库；5 个 JS 测试文件 +44 通过；不删测试、不改断言 |
| F 回归与交付 | PARTIAL | P14 定向、P13 组、全量测试、analyze（0 error）、Release 2586 构建完成；普通源「荐片」VIP 线路上游 `IOException`/HTTP 502（非本次改动引入），网盘真实播放本轮未复测；报告与证据已归档，提交/推送见文末 |

## A. 开工保护（PASS）

- 基线 HEAD：`aea6b5c18d95f7b6c1e892f75e849f070e928bb5`，分支 `main`。
- 既有工作区（P9/P10 WIP）保持未暂存；P9 27 文件逐项哈希与开工快照相同。
- 基线 APK 2577 记录：`../evidence/p14_closure_r1/build_2577_baseline.txt`（19,786,427 bytes，SHA-256 `3530f304e2b564756ce3f2711f8ecff6df69083399de3b733ea91b7f774f329c`）。
- 构建环境：Flutter `D:\dev\flutter\bin\flutter.bat`；Android SDK `D:\dev\android-sdk`；adb `D:\dev\android-sdk\platform-tools\adb.exe`；设备 `RFCX61NMQQM`。

## B. Guard/Spider 交互统一（PARTIAL）

### 已实现并真机验证

1. **Guard 二维码统一到 Flutter 面板**：新增引擎侧 `guardOpenQrDialogs()` 精确读取当前 Guard 原生 Dialog 的 DecorView；`GuardInteractionBridge` 按真实窗口身份捕获而不是按二维码域名猜测，覆盖：
   - 夸克 `J.SN`（`oE` 选项「夸父扫码登录」/`nQ` 触发）——登录与已保存 Quark 凭据的加速（`accelerate`）两种模式；
   - UC `lF.i`（「优汐扫码登录」）；
   - 百度 `N0.SN`（「嘟嘟扫码登录」）；
   - 阿里云 `i3.tF`。
   
   真机证据（Fold6 2579–2581 QA 构建）：
   `p14r1_chooser2.png`（统一「选择站源验证方式」三项）、`p14r1_quark_qr.png`、`p14r1_quark_accel.png`（「使用夸克 APP 再扫一次，为当前站源加速。」）、`p14r1_uc_qr3.png`、`p14r1_baidu_qr3.png`、`p14r1_aliyun_qr.png`。
2. **Guard `oE.SN()` 原生选择器不再绕过**：桥接识别标题「选择任意网盘扫码后即可播放」及三项，隐藏原窗并用统一面板展示；用户点选后通过原 `ListView.performItemClick`/「取消」按钮驱动 Guard 自己的真实回调，让 Guard 自己弹出所选 provider 的 QR，不伪造二维码、不代走网络授权。真机验证：
   - 选 UC → `P14 guard interaction shown ... provider=uc`；
   - 选夸克 → `provider=quark mode=login`；
   - 选百度 → `provider=baidu`；
   - 关闭 → `P14 guard choice dismissed`、原 chooser 结束（`p14r1_choice_closed.png`）。
3. **生命周期与取消**：统一面板关闭调用 Guard 原生 `Dialog.dismiss()`；日志可见 `P14 guard QR dismissed provider=uc`、`P14 guard interaction closed`，原 Guard 回调保留（`p14r1_uc_closed.png`）；`updated` 事件路径覆盖二维码刷新/过期，节流约 900ms，只转发内存、不写日志、不落盘。
4. **Toast 不再绕过统一面板**：`GuardToastRouter` 从夸克单 provider 泛化为按 Guard 文案识别（含 Doh/DNS 与夸克/UC/百度/阿里/优汐/夸父/嘟嘟/网盘），真机 UA 不出现原生 Toast；日志 `P14 guard toast suppressed`。非扫码提示仍走原 Handler，不吞其它 Toast。
5. **官方网盘授权区分**：`PanLoginCenter`/`showPanLoginDrawer` 仍独立展示官方账号授权（`p14r1_pan_quark_official.png`、`p14r1_pan_baidu_official.png`、`p14r1_pan_uc_official.png`），与 Guard 的「站源验证」文案和协议隔离，不合并、不混用。
6. **模式与错误路径测试**：Dart 交互 controller/UI 增加 `choice`、`input` 模式、provider 标签、`updated`；`test/p14_site_interaction_test.dart` 9 项、`test/p14_spider_interaction_test.dart` 8 项全部通过（`test_d_and_interaction.log` 前缀 +17 部分）。
7. **Spider 普通交互**：既有统一面板（确认/二维码/文本密码/单多选/草稿/队列）测试继续通过，未改变协议；`SpiderHostUi` 在 presentation 未就绪或通道失败时保留原生 fail-safe（原有设计）。

### 剩余项（不得声称已全量消灭）

本轮静态盘点并分类了 Guard/Spider jar 内仍使用原生 `AlertDialog.Builder` 的位置；以下为**未迁移但有明确原因或待后续**：

| 位置 | 用途 | 本轮处理 |
|---|---|---|
| `Bili.java` `Dr()` 二维码 + `xa()` 输入框 | Bili 登录 QR/验证码输入，共用 `g1` | QR 可由桥按能解码成功捕获；输入框仍为原生（未迁移，工作区/生命周期复杂，需要单独 UX 设计） |
| `Alllive.java` / `Music.java` 输入弹窗 | 自定义输入（EditText） | 保留原生；不在此轮统一面板协议内 |
| `Pan.java` `showInputQRCode()`（`Pan.OW`） | 站源输入/代理二维码（`ProxyOrigin.getInternalIP()`） | 引擎已允许 `paninput` provider 读取；未做真机操作验收，标记未完成 |
| `Pan.java` `showPanSourceSortDialog()` / `yq.java` | 网盘排序列表 | 保留原生（简单单选排序，非验证/授权） |
| `merge/LE.java` | 弹幕搜索输入（双 EditText） | 保留原生（播放器辅助功能，不属于站源验证） |
| `merge/C0208uC.java` | 存储权限引导 | 保留原生（系统权限说明，必要时原生提示） |

结论：B = **PARTIAL**。主要扫码/选择/取消/Toast 已统一并经真机验证；上表剩余输入/排序/权限弹窗不宣称“全部原生弹窗已消失”。

## C. MaterialGlass 播放器生产接入（PARTIAL）

### 实现

- 新增生产可复用组件 `lib/ui/material_glass.dart`：从 P14-H 原型提升为正式组件，外壳统一使用 HUD 现有圆角；启用玻璃时 `LiquidGlassStyle.tinted(scheme, scheme.surfaceContainerHigh)`（82% 暗色低透明表面，避免亮场发灰），禁用玻璃或 `forceFallback` 时回退 `SurfaceLevel.block` 实色。
- `lib/ui/player/stage_v2/ref_hud_surface.dart` 的 `PlayerHudSurface` 在 glass 分支统一委托 `MaterialGlass`，保留原有形状/尺寸/触控热区/按压动画/自动隐藏；不改 P9 受保护文件，不玻璃化普通列表/卡片/页面按钮，更多菜单仍为不透明 Expressive Sheet。
- 设计偏离登记：`docs/design-system/MAZHA_M3_ADAPTATION.md` 新增 D-19。
- 新增测试 `test/p14_closure_r1_material_glass_test.dart`（5 项）；与既有 HUD 对照测试合计 +124 通过。定向 analyze 0 issue（`analyze_c_material_glass.log`、`analyze_c_material_glass.status.txt`）。

### Fold6 真机验收（build 2586）

- 真实播放：B 站原始订阅《暴雪》DASH 真实视频帧、字幕、控制条均显示；日志 `PLAYER init ok dur=2:29:10.000000 size=853x480 aspect=1.7770833333333333`（`p14r1_c_2586_bili_player.log`）。
- 视觉与可读性：MaterialGlass 高质量 HUD 顶栏像素 `#B4B5B9`，旧版 2585 `#8C8C8C`；中央 `#A6B0BD` vs 旧 `#DFE4E9`。真实视频亮场/暗场可读（截图 `p14r1_c_2586_hud_inner.png`、`p14r1_c_2586_bili_playing.png`）。
- 交互回归（截图与日志在证据目录）：
  - 暂停：21:44 停住；等待后仍为 21:44（`p14r1_c_2586_paused2.png`）；点击主按钮恢复，播放图标/暂停图标变化正常。
  - +10s：暂停态 21:44→21:54（`p14r1_c_2586_skip10.png`）；恢复后继续前进。
  - -10s：25:33→25:24（`p14r1_c_2586_before_back.png` / `after_back.png`，有缓冲字样属于正常重新加载）。
  - 锁屏：`p14r1_c_2586_locked.png`（仅锁按钮 + 「已锁定 · 点按左下角解锁」）；点空白不误显，左下角按键可解锁（`p14r1_c_2586_unlocked.png`）。
  - 更多面板：`p14r1_c_2586_more.png`、`p14r1_c_2586_more2.png`；速度行点击后 1.00x→1.25x（再次打开确认），时间前进加快。
  - 字幕/音轨/比例/选集：字幕面板「还没有字幕」+ 外挂字幕搜索/字号/延迟（`subtitle.png`）；音轨面板 3 条 B 站音轨、当前音轨 3（`audio.png`）；比例切换后图标与画面比例变化（`aspect.png`）；选集面板 B站·共1集（`episodes2.png`）。
  - 内/外屏：内屏 1856×2160；`cmd device_state state 0` 外屏 2376×968 横屏继续播放，HUD 完整（`outer_hud.png`）；`state 3` 回内屏，未丢失播放进度（`inner_return.png`）。注：系统 `screencap -d 1` 在本次返回 Status -2，外屏截屏通过默认 `screencap -p` 获得；属系统工具行为，不影响播放。
  - 关闭玻璃回退：外观页切「关闭」立即生效（导航实色，`glass_off_player.png` 顶栏像素 `#898A8E` vs 高质量 `#B4B5B9`）；关闭下重播 B 站 init 正常；验证后已恢复「高质量」（`glass_restored.png`）。
- 性能采样（`perf_2586_surface_latency_raw.txt`）：
  - `SurfaceView` layer：127 帧 / 3.04s，帧间隔中位数 24.69ms（≈40.5 次/秒 buffer 更新），均值 24.12ms，min 5.38ms，max 41.77ms。说明：这是 SurfaceFlinger 提交节奏，不等于解码掉帧率；FFmpeg/MediaCodec 丢帧、GPU 负载无可靠数据，不做无依据结论。
  - thermal_zone0 37.7℃（37700）；battery temp 31.3℃（313）、level 91；`meminfo` TOTAL PSS 706113 KB≈689.6MB、RSS 873996 KB≈853.5MB。
  - `dumpsys gfxinfo` 对 Flutter Vulkan 返回 0 帧，不能作为 Flutter 帧率证据（`perf_2585_gfxinfo.txt`）。
  - 采样为短时（约 8–10 分钟包含浏览/播放/切屏），不构成长期热稳定性报告。

### 未完成/风险

- Android 14 以下老设备未实机验证；`LiquidGlass` 自身有 shader-renderTarget 不支持回退路径（静态源码 `lib/ui/liquid_glass.dart`），但本报告不把静态回退当老设备 PASS。
- 低端机 GPU/帧率/长时间热稳定、功耗、无障碍 TalkBack、200% 字号下的 HUD、分屏/自由窗口边界未做本轮全量实测。
- 悬浮工具栏/更多面板只在真实视频上做触控回归；未做拖拽滑动手势/中断反向连续性专项基准。
- 结论：C = **PARTIAL**（主路径生产接入和 Fold6 真机回归完成，未做平台/低端/无障碍全覆盖）。

## D. B 站 invalid URL 根因与修复（PASS）

### 失败链（修复前）

1. 原始订阅源：`Bili`（Guard 取码后 `playerContent`），真实返回样例（脱敏结构）：
   `player[Bili] shape=s{parse=0,jx=0,url=[n=4],danmaku=url(scheme=https,host=bilibili.com,ext=so,qk=oid,len=56),header=s(len=484),format="application/dash+xml"}`
   - `url` 是 4 元素 JSON 数组（成对 label/value）；`header` 是 JSON 字符串；`format=application/dash+xml`。
2. 旧 `PlayerContent.fromJson` 直接 `_str(json['url'])`，把 List 用 `toString()` 拼成非法 URL → SHA 校验报 `媒体地址未通过安全校验（blocked address 127.0.0.0/8）`（2583 截图 `p14r1_2583_bili_player.png`）。
3. 修好 Dart 解析后，URL 为真正的本地回环代理（`http://127.0.0.1:9978/...`，query `aid|cid|do|qn|type`）；但 native `rememberGuardPlayerUrl` 用 `root.optString("url")` 读数组得到字符串，未登记精确 URL，`isGuardProxyUrl` 误判 false。
4. 修复登记后进入本地代理，Media3 得到 400：日志 `PROXY request do=bili url_len=0 status=400`；原因是 MAZHA `ProxyDispatch` 原来只认 `m3u8/mpd/segment/jar/...`，不认 Guard 的 `do=bili` 路由，并非上游 400。

### 修复

- Dart `lib/catvod/catvod_models.dart`：
  - `PlayerContent` 新增 `format`，所有 with/copy 方法保留；
  - `url` 兼容字符串、偶数数组（FongMi 语义取第 1 组 URL；保留多组）、`{values:[{n,v}],position}`；坏形态回空串不再 stringify；
  - `header` 兼容 Map 与 JSON 字符串（`jsonDecode`）；非法 JSON 回空 Map；
  - `catvod_repository.dart` 将 `format` 作为 `mimeHint` 传入 `MediaPlanBuilder.build` 与 guard handoff 探测，保持 DASH MIME 与回环 handoff。
- Native `CatVodEngine.java`：
  - 新增 `rememberGuardUrlValue/rememberGuardUrlCandidate` 递归读取 JSON 字符串/数组/对象中的精确回环 URL（上限 32，去重，不落盘）；只登记本次 Guard 返回的 `isLoopbackHttp` 地址，**不**放宽 host 白名单。
- Native `ProxyDispatch.java`：
  - 新增 `GuardProxyDelegate`、`setGuardProxyDelegate`；
  - 主 app 代理的 `do=bili` 委派 `CatVodEngine.guardProxy(params)`，反射调用已加载 Guard jar 的 `com.github.catvod.spider.ProxyOrigin.proxy(Map)`（仅允许 `bili` 路由）；`handle` 的 guard 6678 缓冲路径对 `bili` 返回 501，避免大流物化；
  - 把 Guard 返回 `Object[]{status, contentType, body(InputStream/byte[]/String), headers}` 转成 `StreamReply`（未知长度流式传输，安全转发 Range/If-Range、过滤 hop-by-hop/Content-Length 等）；异常 502，只记录 do/状态/大小，不记录 URL/票据。
- `CatVodEngine` 构造函数注册 delegate；`setConfig` 清空 `guardProxyLoader`；按 spider/loader 解析 `ProxyOrigin` 并缓存 loader。
- 相关测试：`test/p14_closure_r1_player_content_test.dart`（5 项）+ 原回归 +39 全通过。

### 真机验证（真实 B 站订阅，build 2585/2586）

- 路径：搜索「暴雪2026」→ 筛选「哔哔合集 | 弹幕」→ 打开「【电影推荐】暴雪 폭설 (2026)…」→ 播放。
- 日志：
  - `player[Bili] shape=s{parse=0,jx=0,url=[n=4],...,header=s(len=484),format="application/dash+xml"}`；
  - `guard proxy check ... port=9978,...qk=aid|cid|do|qn|type,len=86 ... match=true`；
  - `guard proxy loader ready`；
  - `PLAYER init ok dur=2:29:10.000000 size=853x480 aspect=1.7770833333333333`（2585 11:27:00；2586 11:49:27；2586 玻璃关闭后 11:59:19 同样成功）。
- 画面证据：`p14r1_2585_bili_player.png`、`p14r1_2585_bili_controls1.png`（00:26）、`controls2.png`（00:33）；`p14r1_c_2586_bili_playing.png`（真实画面、字幕、HUD）；`p14r1_c_2586_hud_inner.png`（21:12）。视频播放进度持续推进，暂停后时间停住；`PLAYER init ok` 为真实 Media3 解码初始化成功，非 mock/静态 URL。
- 未取消 URL 安全校验、Host 白名单、P12 代理票据/TTL/请求预算；所有 loopback 只放行本次真实生产返回的精确 URL，重定向仍在原校验链。
- 结论：D = **PASS**。

### 回归附注

- **玩偶哥哥**（普通 Guard 源）真机通过：`PLAYER page create site=玩偶 flag=夸父原1 ...`，`guard proxy check ... port=6678,ext=mp4 ... match=true`，`PLAYER init ok dur=1:28:41.191000 size=1920x1080`（`p14r1_c_2586_wogg_player.png`、`wogg_player.log`）。
- **荐片**（普通源）：VIP 线路 `https://gzlcl.com/...m3u8` 上游拉流失败：`PROXY hls failed url_len=55 err=IOException ms=8091/8112/8495` → `PROXY request do=m3u8 ... status=502`，ExoPlayer `SocketTimeoutException: timeout`（`p14r1_c_2586_regular_full.log`、`regular_player2.png`、`regular_line2_after.png`）。这是原有 `do=m3u8` 路由的上游 IOException，不是 `do=bili` 新委派路径；**普通源荐片结论记为 FAIL（上游）**，未伪造成成功。
- 网盘真实播放本轮未做直播；仅已有官方授权抽屉/Guard 区分截图与 P13 组测试通过。此限制计入 F 的 PARTIAL。

## E. QuickJS Windows 缺 DLL（PASS）

- 新增 `test/flutter_test_config.dart`：测试进程启动前读取工程 `.dart_tool/package_config.json`（向上最多 8 层）定位 `flutter_js` 包根，确认 `windows/shared/quickjs_c_bridge.dll`，调用 `kernel32.dll!SetDllDirectoryW`（`ffi` 的 `toNativeUtf16`）；不写死用户名/版本，不改测试断言，不跳过失败测试。
- `pubspec.yaml` dev_dependencies 增 `ffi: ^2.2.0`（同步 `pubspec.lock`）。
- 复测：5 个 JS 测试文件（`p11_core_p2_transport_test.dart`、`p4_host_dsl_test.dart`、`p4_js_category_filters_test.dart`、`p4_js_http_replay_test.dart`、`p4_js_site_client_test.dart`）直接 `flutter test --no-pub` → `+44: All tests passed!`，`JS_TEST_EXIT=0`（`quickjs_tests_with_test_config.log/.status.txt`）。
- 环境记录：Windows 上必须运行 Flutter 测试入口（自动调用 `flutter_test_config.dart`），并保留 `flutter_js/windows/shared/quickjs_c_bridge.dll`；如 CI 直接调用 `dart test` 不会加载此配置，需等价设置 DLL 搜索路径。未删测试、未改通过标准。
- 结论：E = **PASS**（Windows 测试环境配置落库并与复测对应；不代表非 Windows/旧 Dart 组合已验证）。

## F. 回归、分析与交付（PARTIAL）

### 自动化与静态分析

| 检查 | 结果 | 证据 |
|---|---|---|
| D 播放内容/订阅/交互/playback resolver 定向 | 39 passed | `test_d_and_interaction.log` |
| P14 站点交互 + Spider 交互 | 17 passed（含本次 3 新增） | 同上/既有 P14 证据 |
| QuickJS 5 文件 | 44 passed | `quickjs_tests_with_test_config.log` |
| P13 组（P13 + Playback + Spider failure） | 71 passed | `test_p13_group.log` |
| C MaterialGlass + UI 相关组 | 124 passed | `test_c_material_glass.log` |
| 全量 `flutter test --no-pub` | `+3187 ~9: All tests passed!`，exit 0 | `test_full_2586.log`、`test_full_2586.status.txt` |
| `flutter analyze lib test --no-pub` | 526 issues（414 info + 112 warning，**0 error**），exit 1；与基线存量问题一致 | `analyze_full_2586.log`、`.status.txt` |
| C 定向 analyze | `No issues found!`，exit 0 | `analyze_c_material_glass.log`、`.status.txt` |
| Release build | build 2586，exit 0，Gradle 572.9s | `build_2586.log`、`.status.txt` |

### 真机回归清单

- Guard QR provider：夸克登录/加速、UC、百度、阿里云 → 统一面板截图与桥接日志（B 节证据）；chooser 三选项/取消 → 正常。
- 官方网盘授权抽屉：夸克/百度/UC → 独立正常（不混同 Guard）。
- 真实 B 站订阅：D PASS（见 D 节）。
- MaterialGlass：播放、暂停、±10s、锁定/解锁、更多、字幕、音轨、比例、选集、内屏、外屏、关闭玻璃回退、恢复高质量 → C 节证据（C 的未覆盖平台仍 PARTIAL）。
- 玩偶哥哥：真实播放成功（D 节附注）。
- 普通源荐片：VIP 线路 upstream IOException/502，其他线路本轮未得到成功帧；FAIL（上游），见 D 节附注。
- 网盘真实播放：本轮未复测（NOT TESTED）；已有 P13 回归组通过。

### 证据与命令

- 证据目录：`../evidence/p14_closure_r1/`（77 个文件，约 28.5MB，含截图、状态、日志、P9/WIP 快照；清单 `../evidence/p14_closure_r1/README.md`）。
- 关键命令：
  - `flutter test --no-pub`（全量）
  - `flutter test --no-pub test/p14_site_interaction_test.dart test/p14_spider_interaction_test.dart test/p14_closure_r1_player_content_test.dart test/flutter_test_config.dart`（定向）
  - `flutter analyze lib test --no-pub`
  - `flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number 2586 --no-pub`
  - 真机：`adb -s RFCX61NMQQM install -r build\app\outputs\flutter-apk\app-arm64-v8a-release.apk`；`adb shell cmd device_state state 0/3` 切外/内屏。

### 提交与推送

见本报告所在提交与 `git log`；本阶段只暂存以下显式文件（不含 P9 受保护文件与既有 25 项 WIP）：

- Dart/资源/测试/文档：`lib/catvod/catvod_api.dart`、`lib/catvod/catvod_models.dart`、`lib/catvod/catvod_repository.dart`、`lib/ui/interaction/site_interaction_controller.dart`、`lib/ui/interaction/site_interaction_host.dart`、`lib/main.dart`、`lib/ui/material_glass.dart`、`lib/ui/player/stage_v2/ref_hud_surface.dart`、`pubspec.yaml`、`pubspec.lock`、`test/p14_site_interaction_test.dart`、`test/flutter_test_config.dart`、`test/p14_closure_r1_material_glass_test.dart`、`test/p14_closure_r1_player_content_test.dart`、`docs/design-system/MAZHA_M3_ADAPTATION.md`、`docs/migration/MAZHA_P14_CLOSURE_R1.md`、`docs/evidence/p14_closure_r1/**`。
- Android：`android/app/src/main/kotlin/com/m3catvod/CatVodBridge.kt`、`GuardInteractionBridge.kt`、`android/catvod/src/main/java/com/m3catvod/catvod/CatVodEngine.java`、`GuardToastRouter.java`、`android/catvod/src/main/java/com/m3catvod/proxy/ProxyDispatch.java`。

**收口状态**：P14-CLOSURE-R1 主目标（统一交互、B 站真实播放、MaterialGlass 生产接入、QuickJS 环境、回归证据）已完成可交付部分；未覆盖平台/剩余原生弹窗/普通源上游失败已如实标记，不以 PARTIAL 冒充 PASS。后续 P15（MaterialGlass 完整移植 + Lumora Discover/Details/Search 完整迁移）不在本报告宣称完成，按 P15 独立阶段继续。
