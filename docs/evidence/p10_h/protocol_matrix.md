# P10-H 协议兼容矩阵（真实配置 + 基线与 fixture 对照）

- 真实配置事实：`{"cache_file": "5c6ba601dab38aa13b8a4a4320ae5bdf0d0b57ec1abdc9fb73cd962e1151c534.json", "site_count": 49, "type_counts": {"3": 49}, "api_kinds": {"csp": 46, "js": 3, "other": 0}, "parses": 0, "lives": 5, "live_types": {"0": 5}, "hosts": 2, "ext_kinds": {"none": 21, "json": 19, "base64_or_text": 5, "url": 4}, "config_keys": ["hosts", "lives", "logo", "parses", "sites", "spider", "wallpaper"]}`
- 阶段 PASS：home=30, category=24, Media3 play=11 {"directFile": 4, "hls": 6, "unknown": 1}

| ID | 协议 | 真实配置样本 | 状态 | 证据 |
|---|---|---|---|---|
| P-01 | TVBox JSON 配置（sites/parses/lives/hosts） | 49 站已解析执行；parses=0；lives=5（type {'0': 5}）；hosts=2 | PASS | real_source_identity.json; site_test_matrix.json |
| P-02 | type=3 Spider JAR（csp_* 守护类） | 46 站 | PASS | 全站逐站执行；46 站均完成内核加载与阶段调用，逐站结果见 site_test_matrix.json |
| P-03 | JS 站点（js_*/.js；FongMi QuickJS 优先、drpy2 legacy 回退、ESM 依赖加载与 req 对象契约） | 3 站：虎牙js/斗鱼js/dr_兔小贝；home PASS 3/3，detail PASS 3/3，play PASS 2/3 | PARTIAL | 斗鱼js、dr_兔小贝 Media3 真实播放 PASS；虎牙js 线路 3/3 解析但上游 FLV 直播流 Media3 无法推进（playback_timeout） |
| P-04 | 网盘分享 detail 旁路（夸克/百度分享链接合成） | YpanSo/BpanSo：detail 通过；线路播放未接入自动分享解析 | BLOCKED_AUTH | R7 全 49 站 sweep 无 ABORTED；YpanSo/BpanSo 线路均被分类为 BLOCKED_AUTH（夸克分享需先解析/百度网盘未实现） |
| P-05 | 直播源（lives type=0 远程列表） | 5 条（全部 type=0） | NOT_TESTED | 配置读取与 live 运行时由既有基线测试覆盖；本轮 49 站 sweep 不包含 live 源播放 |
| P-06 | Media3 HLS | 真实站点播放 PASS 6 个 | PASS | PLAYER state playing=true 且 pos 递增；PLAYER init ok size/dur；AndroidXMedia3/1.9.2 |
| P-07 | Media3 directFile（mp4/m4a 等） | 真实站点播放 PASS 4 个 | PASS | PLAYER state playing=true 且 pos 递增（MTV1/有声小说音频、Aid/dr_兔小贝视频）；另有 1 站返回无扩展名 HTTPS 媒体（kind=unknown），Media3 实测播放成功 |
| P-08 | Media3 DASH | 真实配置中没有 DASH 站点样本 | NOT_APPLICABLE | dash_compatibility_test.dart / media3_compatibility_test.dart 通过（本地 fixture） |
| P-09 | 本地代理 handoff（127.0.0.1 /proxy do=m3u8|mpd，P10-G 回归） | 光影等站点经 127.0.0.1 Media3 播放 | PASS | proxy_handoff_compatibility_test.dart；P10-G 修复未关闭 SSRF/环回拦截 |
| P-10 | HTTP 站点 type=0 XML / type=1 JSON / type=4 单文件模板 | 本轮真实配置 49 站全为 type=3；真实样本不包含这些类型 | NOT_APPLICABLE | site_api_compatibility_test.dart（本地 HttpServer fixture）通过；P10-E/F 基线覆盖 |
| P-11 | parse 0/1/2/3/4 解析链 | 真实配置 parses=0 | NOT_APPLICABLE | parse_compatibility_test.dart 与 P10-E 基线通过；本轮无真实 parse 样本 |
| P-12 | 磁力/BT 等非 HTTP 媒体协议 | 新6V/UC 的磁力线路在安全校验阶段被拒绝 | FAIL | invalid url（invalid scheme）保护生效；Media3 链路不支持磁力 |
| P-13 | Python 蜘蛛运行时 | 真实配置没有 Python 站点 | NOT_APPLICABLE | P10-E 基线 BLOCKED_DEPENDENCY；本轮不涉及 |
