# P10-H 逐站兼容性矩阵（真实订阅源 RSC-20261224-7C4AE60E）

- 站点总数：49
- `COMPAT_SWEEP_DONE`：`{"count": 49, "visited": 49, "from": 1, "to": 999, "resume_from": 50, "ms": 533826}`
- 阶段状态统计（49 站）：`{"home": {"PASS": 30, "EMPTY": 16, "FAIL": 3}, "cat": {"PASS": 24, "FAIL": 3, "NOT_APPLICABLE": 19, "EMPTY": 3}, "search": {"NOT_APPLICABLE": 17, "EMPTY": 9, "PASS": 15, "FAIL": 8}, "detail": {"EMPTY": 2, "FAIL": 2, "PASS": 25, "NOT_APPLICABLE": 20}, "play": {"NOT_TESTED": 34, "PASS": 11, "FAIL": 4}}`
- 线路解析成功/尝试：30/73；播放尝试次数：23；**真实播放 PASS：11/49**

| # | site_case | 站点 | home | cat | search | detail | line ok/try | play | kind | 备注 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `SITE-f8e43dd` | 点我切源 | PASS | PASS | NOT_APPLICABLE | EMPTY | 0/0 | NOT_TESTED | - |  |
| 2 | `SITE-b55d576` | MDrive | PASS | PASS | EMPTY | FAIL | 0/0 | NOT_TESTED | - | detail:PlatformException(catvod, java.lang.IllegalStateException: Expected BEGIN_OBJECT but was NUMBER at line 1 column 5 path $ See <url> null, null) |
| 3 | `SITE-9714892` | 玩偶 | PASS | PASS | PASS | PASS | 0/13 | NOT_TESTED | - | line:g0:需要登录夸克网盘：需要一次夸克网盘授权 |
| 4 | `SITE-040e779` | alllive | PASS | FAIL | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | cat:PlatformException(catvod, End of input at character 0 of , null, null) |
| 5 | `SITE-8fe5252` | MTV1 | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile |  |
| 6 | `SITE-6c3e220` | 爱刷 | PASS | PASS | NOT_APPLICABLE | PASS | 0/3 | NOT_TESTED | - | line:g0:empty player result |
| 7 | `SITE-a00ea96` | AiDj | PASS | PASS | PASS | PASS | 0/3 | NOT_TESTED | - | line:g0:empty player result |
| 8 | `SITE-1e7658f` | seed | PASS | PASS | EMPTY | EMPTY | 0/0 | NOT_TESTED | - |  |
| 9 | `SITE-1b23dd4` | 粤迷 | PASS | PASS | PASS | PASS | 0/3 | NOT_TESTED | - | line:g0:empty player result |
| 10 | `SITE-fb61dc8` | 韩剧 | PASS | PASS | EMPTY | PASS | 2/2 | PASS | hls |  |
| 11 | `SITE-e219a3e` | 光影 | PASS | PASS | PASS | PASS | 1/1 | PASS | hls |  |
| 12 | `SITE-523024b` | 厂长 | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | search:PlatformException(catvod, 源站 10 秒没有响应（站点可能已宕机或换域名）, null, null) |
| 13 | `SITE-798e137` | 立播 | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | search:PlatformException(catvod, 源站 10 秒没有响应（站点可能已宕机或换域名）, null, null) |
| 14 | `SITE-71c2090` | 瓜子 | PASS | PASS | PASS | PASS | 1/1 | PASS | hls |  |
| 15 | `SITE-c38a89a` | 比特 | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 16 | `SITE-85ef9a5` | 花生 | PASS | PASS | PASS | PASS | 3/3 | FAIL | - | play:HTTP_403 / PLAYER init failed: PlatformException(VideoError, Video player had error vy: Source error, null, null) |
| 17 | `SITE-750ee4a` | 糯米 | FAIL | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | home:PlatformException(catvod, bound must be positive, null, null) |
| 18 | `SITE-e07a50b` | 文采 | FAIL | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | home:PlatformException(catvod, 源站 20 秒没有响应（站点可能已宕机或换域名）, null, null) |
| 19 | `SITE-fd1a9f9` | 奶酪 | PASS | PASS | PASS | PASS | 1/1 | PASS | hls |  |
| 20 | `SITE-14f9d6d` | 剧迷 | PASS | PASS | PASS | PASS | 0/6 | NOT_TESTED | - | line:g0:empty player result |
| 21 | `SITE-ffebaba` | 热播 | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 22 | `SITE-5bd6f61` | 风云 | PASS | PASS | PASS | PASS | 4/4 | PASS | hls |  |
| 23 | `SITE-ecaee73` | 荐片 | PASS | FAIL | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | cat:PlatformException(catvod, java.lang.IllegalStateException: Expected BEGIN_OBJECT but was STRING at line 1 column 1 path $ See <url> null, null) |
| 24 | `SITE-c51659d` | 皮蛋 | PASS | PASS | PASS | PASS | 4/5 | PASS | unknown | line:g4:empty player result |
| 25 | `SITE-037e90c` | 新6V | PASS | PASS | FAIL | PASS | 0/3 | NOT_TESTED | - | search:PlatformException(catvod, length=1; index=1, null, null) |
| 26 | `SITE-6f56db7` | Dm84 | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 27 | `SITE-6815061` | 九五 | PASS | PASS | NOT_APPLICABLE | PASS | 3/3 | FAIL | - | play:HTTP_404 / PLAYER init failed: PlatformException(VideoError, Video player had error vy: Source error, null, null) |
| 28 | `SITE-cb9a441` | 多多 | PASS | PASS | NOT_APPLICABLE | PASS | 3/3 | FAIL | - | play:HTTP_404 / PLAYER init failed: PlatformException(VideoError, Video player had error vy: Source error, null, null) |
| 29 | `SITE-b3e5913` | 吃瓜 | PASS | FAIL | NOT_APPLICABLE | FAIL | 0/0 | NOT_TESTED | - | cat:PlatformException(catvod, 源站忙：上一次请求仍在执行，请稍后重试, null, null) |
| 30 | `SITE-801cb64` | MTV | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 31 | `SITE-dde71c4` | 有声小说 | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile |  |
| 32 | `SITE-fb1844b` | Aid | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile |  |
| 33 | `SITE-d73a30b` | 虎牙js | PASS | PASS | PASS | PASS | 3/3 | FAIL | - | play:playback_timeout |
| 34 | `SITE-e268bb3` | 斗鱼js | PASS | PASS | EMPTY | PASS | 1/1 | PASS | hls |  |
| 35 | `SITE-4244b82` | ZPan | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | search:PlatformException(catvod, 源站 10 秒没有响应（站点可能已宕机或换域名）, null, null) |
| 36 | `SITE-f987894` | JPan | EMPTY | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | search:PlatformException(catvod, 源站 10 秒没有响应（站点可能已宕机或换域名）, null, null) |
| 37 | `SITE-6e8e4ef` | YpanSo | PASS | EMPTY | PASS | PASS | 0/3 | NOT_TESTED | - | line:g0:夸克分享链接需要先解析成播放地址，MAZHA 这一版还没有接这条链路。可在「我的 → 网盘账号」用扫码登录后走站点自带的转存线路。 |
| 38 | `SITE-0f52df8` | BpanSo | PASS | EMPTY | PASS | PASS | 0/3 | NOT_TESTED | - | line:g0:这条线路属于百度网盘，MAZHA 目前只接入了夸克网盘；百度网盘的解析器还没实现，不会借用夸克接口硬播。 |
| 39 | `SITE-48323df` | 抠搜 | EMPTY | NOT_APPLICABLE | PASS | PASS | 0/1 | NOT_TESTED | - | line:g0:PlatformException(catvod, Attempt to invoke virtual method 'java.lang.Class java.lang.Object.getClass()' on a null object reference, null, n |
| 40 | `SITE-f38aff9` | UC | PASS | EMPTY | PASS | PASS | 0/4 | NOT_TESTED | - | line:g0:媒体地址未通过安全校验（invalid url），已停止加载。 |
| 41 | `SITE-5e032be` | Bili | EMPTY | NOT_APPLICABLE | EMPTY | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 42 | `SITE-5e498bc` | Biliych | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 43 | `SITE-183d7e7` | dr_兔小贝 | PASS | PASS | NOT_APPLICABLE | PASS | 1/1 | PASS | directFile |  |
| 44 | `SITE-1be67da` | 少儿教育 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 45 | `SITE-3604ec8` | 小学课堂 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 46 | `SITE-a16f842` | 初中课堂 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 47 | `SITE-8860ff7` | 高中教育 | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 48 | `SITE-87852b2` | push_agent | EMPTY | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 0/0 | NOT_TESTED | - |  |
| 49 | `SITE-660b4ac` | cc | FAIL | NOT_APPLICABLE | FAIL | NOT_APPLICABLE | 0/0 | NOT_TESTED | - | home:PlatformException(catvod, Attempt to read from field 'java.util.LinkedHashMap com.github.catvod.spider.merge.j.a.h' on a null object reference in |
