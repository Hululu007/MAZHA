# P10-C 真机证据索引

所有设备为同一台 Samsung Galaxy Z Fold6（SM-W9025），Release APK 2505（versionCode 2505 / versionName 0.1.0；41,287,411 B；SHA-256 `0162FFE6E6DE131F76B79D9F6D599AD240BB3BFF4FBDD357DCC883400897B928`）。

媒体全部来自本机回环夹具 `127.0.0.1:8765`（公开测试素材：Mux x36xhzz HLS、DASH bbb_30fps 片段），没有连接真实影片源。设备日志中的原始 URL、Cookie、请求头及 tokens 均已剔除；文本证据只保留经过筛选的诊断字段与计数。完整设备 JSONL 日志留在本地 `_p10c_work/`，不入库。

| 文件 | 场景 | 说明 |
|---|---|---|
| c1_release_404_diag.txt | C1 | csp/js 站线路 D epD2 返回 `/status/404`；Release 原生桥读到 `ERROR_CODE_IO_BAD_HTTP_STATUS` + `httpStatusCode=404`，category=`HTTP_404`，`sourceType=remote`，`errorSource=native_bridge`；同一任务共 3 次请求（初始 + 2 次重解析预算） |
| c2_refresh_403_200.txt | C2-A | epA3 首次返回 `/hls/expired.m3u8` + Cookie gen=1，代理/播放请求 403；重解析后拿到 `/hls/master.m3u8` + Cookie gen=2，master/variant/seg1..5 全部带新 Cookie 成功；`play_counts.epA3=2` |
| c2_line_match_missing.png | C2-B | 线路 B 的「EP02」与当前「第2集」归一化后精确匹配；切到缺第2集的线路 C 时 toast「目标线路没有找到当前集，已保持当前播放」 |
| c2_budget_exhausted.txt / c2_budget_exhausted.png | C2-C | 单线路全 404 的预算测试片：初始 + 2 次自动重解析后停止（`play_counts.epF1=3`，22s 后不再增加） |
| c2_hls_fold_outer.png / c2_hls_fold_inner_after.png | C2-D | HLS 在内屏 → 外屏（折叠态 state 0，968×2376）→ 内屏（state 3，1856×2160）期间持续播放，服务端观察到后续 segment 请求持续增加，Cookie/header 保持 |
| c2_dash_fold_inner_1.png / c2_dash_fold_outer.png / c2_dash_fold_inner_2.png | C2-D | DASH 跨屏播放：帧内时间码 05.467s（内）→ 11.367s（外）→ 17.397s（内），证明会话未重建、时间线连续；manifest/init/视频/音频 segment 均取到 |
| c2_csp_fixture_detail.png / c2_csp_proxy_403.txt | C2（代理路由限制） | 手写 csp jar 站走 `_api.player → _finalizePlayback → _attachProxy → ProxyServer`；上游为回环地址，被生产 SSRF 防护拒绝（`blocked address 127.0.0.0/8`），Media3 收到代理 403；因此本地夹具不能作为「代理成功转发」证据，记录为 BLOCKED，未放行回环 |
| c2_fixture_detail.png | 夹具 | 本地 JS 站「P10C 本地测试片」详情：线路 A–E、C 缺第2集、D/E 全 404、A3 先 403 后刷新、A1 DASH、B2/B3 带 header HLS |
| c2_hls_refresh_playback.png | C2-A | 刷新成功后播放画面 |

## 设备/日志事实边界

- 本轮 Release APK 从含受保护 P9 未提交修改的工作区构建（`RefPlayerStage` 等参考播放器 UI 在 APK 内），因此真机画面外观不是 C2 改动的 UI 设计交付；C2 证据以播放帧推进、服务端分段计数与 Release 诊断字段为准。C2 提交不包含任何 P9 文件。
- `cmd device_state state 0/3` 是系统折叠态切换（真实外屏面板），并非人工合盖；屏幕尺寸来自 `wm size`。
- 错误态 UI：_refStage 在失败时未显示旧 `PlayerErrorView` 卡片；这属于受保护的 P9 参考播放器 UI 现状，C1 证据使用 Release 原生诊断与状态日志。
- Release 错误：`Video player had error ...: Source error` 是 Flutter 侧拿到的字符串；真实 404/403 与 Exo errorCode 来自 C1 新增的原生桥，并非从该字符串猜测。
