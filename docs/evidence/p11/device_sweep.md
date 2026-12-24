# P11 真实源设备 Sweep（Fold6）

## 环境与包

- 设备：Samsung Galaxy Z Fold6 `SM-W9025`，Android 15 / API 35，展开态（`cmd device_state state 3`）。
- 构建：`flutter build apk --release --build-number 2527 --dart-define=M3_COMPAT_SWEEP=true`，`BUILD_EXIT=0`。
- APK：`harness-p11-final.apk`；大小 42,103,227 B；SHA-256 `39B1CCE80D098198CB927CC10D528296D9DCFA1F950DCCA0F8502489D3B2AB7B`。
- 安装：`adb install -r` 成功，versionCode 2527；保留应用真实订阅、配置、观看进度与既有授权。
- 重置范围：仅用设备 root 删除开发状态文件 `/data/user/0/com.m3catvod/files/compat_sweep_state.json`，随后从 `i=1` 完整重跑；未清空应用数据。
- Sweep 状态：`begin.version=3`，`resume_from=1`；`DONE {count:49, visited:49, ms:543134}`，`fatal=[]`。

## 站点与类型

- 真实配置站点数：49；全部为 `type=3`（Spider/CSP 槽）。
- API 形态：`csp` 46 个，`js-url` 3 个。
- 站点清单与逐站状态（已脱敏，无 URL/凭据）：`p11_matrix.txt`、`p11_matrix.json`。

## 阶段统计

| 阶段 | PASS | FAIL | EMPTY | NOT_APPLICABLE | NOT_TESTED |
|---|---:|---:|---:|---:|---:|
| home | 28 | 5 | 16 | 0 | 0 |
| category | 23 | 2 | 3 | 21 | 0 |
| search | 14 | 10 | 8 | 17 | 0 |
| detail | 23 | 1 | 2 | 23 | 0 |
| play | 11 | 2 | 0 | 0 | 36 |

- 线路尝试：74 次；线路解析成功（`line_ok`）：29。
- 播放运行：21 次；最终播放判定：11 PASS / 2 FAIL / 36 NOT_TESTED。
- 36 个 `NOT_TESTED` 表示该站未产出可尝试的线路或选中集无可播候选，不等同于 PASS。

## 播放 PASS（11）

| i | 站点 key | 名称 | 播放形态 | 截图 |
|---:|---|---|---|---|
| 5 | MTV1 | 🎙️易听┃音乐 | directFile | screenshots/play_i05_directFile_r1.jpg |
| 10 | 韩剧 | 🐱韩迷┃外剧 | hls | screenshots/play_i10_hls_r1.jpg |
| 11 | 光影 | 🌞光影┃不卡 | hls | screenshots/play_i11_hls_r2.jpg |
| 19 | 奶酪 | 🧀奶酪┃秒播 | hls | screenshots/play_i19_hls_r1.jpg |
| 22 | 风云 | ☁️风云┃多线 | hls | screenshots/play_i22_hls_r1.jpg |
| 24 | 皮蛋 | 🏝皮蛋┃多线 | unknown | screenshots/play_i24_unknown_r1.jpg |
| 28 | 多多 | 🏀多多┃回放 | hls | screenshots/play_i28_hls_r2.jpg |
| 32 | Aid | 🚑急救┃教学 | directFile | screenshots/play_i32_directFile_r1.jpg |
| 33 | 虎牙js | 🐯虎牙┃直播 | directFile | screenshots/play_i33_directFile_r2.jpg |
| 34 | 斗鱼js | 🐟斗鱼┃直播 | hls | screenshots/play_i34_hls_r2.jpg |
| 43 | dr_兔小贝 | 📚儿童┃启蒙 | directFile | screenshots/play_i43_directFile_r1.jpg |

## 播放 FAIL（2）

| i | 站点 key | 名称 | 错误摘要 |
|---:|---|---|---|
| 16 | 花生 | 🥜花生┃不卡 | `HTTP_403 | PLAYER init failed: PlatformException(VideoError, ... Source error)`（3 次运行均失败，线路已 RESOLVED/hls） |
| 27 | 九五 | ⚽九五┃看球 | `HTTP_404 | PLAYER init failed: PlatformException(VideoError, ... Source error)`（3 次运行均失败，线路已 RESOLVED/hls） |

以上为上游 CDN 返回 403/404 的播放失败；不是 P11 播放解析代码崩溃。详细错误（已脱敏）见 `p11_matrix.json`。

## 网盘源实测观察

- 第 2 站 `MDrive`（我的云盘）：home/category PASS，detail FAIL，原生 catvod 报 `Expected BEGIN_OBJECT but was NUMBER ... See <url>`（既存外部插件/接口问题）。
- 第 37 站 `YpanSo`（盘她┃夸父）：详情 PASS，3 条网盘线路均失败：`网盘播放失败：上游请求失败（DioException）`（上游/传输失败，未取得可用直链）。
- 第 38 站 `BpanSo`（盘他┃嘟嘟）：详情 PASS 且返回 35 集，说明统一网盘 Provider 分发已接管；3 条线路均明确返回 `百度网盘取直链需要登录，请先在「网盘账号」完成百度登录`（真实设备未配置百度登录，属授权门禁 `auth_required`，非静默泛化错误）。
- 第 40 站 `UC`（优汐┃搜搜）：3 条线路中 2 条被安全校验拒绝（`媒体地址未通过安全校验（invalid url）`），1 组为空；详情/搜索 PASS。该站实际路由不因站名等于 UC 就必定是 UC 分享。

## 限制与结论

- 本 sweep 覆盖真实配置的 49 个站点主页/分类/搜索/详情/线路/播放主流程，但未覆盖 Python runtime（本仓库未接入）、外部 QuickJS runtime APK、原生 kernel-vod 路由及所有网盘登录态。
- 设备未安装真实百度/UC 账号登录态，因此百度/UC 分享的“已登录直链播放”未在本轮真机验收；`auth_required` 与统一 Provider 路由由单元测试与真实 BpanSo 线路门禁记录共同验证。
- 失败项均为可解释的上游 403/404、上游请求失败、安全校验或服务端空结果；本轮 sweep 无应用 FATAL/ANR。
