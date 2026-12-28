# MAZHA-P14-B：Lumora 上游源码与许可证审计

- 日期：2026-12-28
- 仓库：<https://github.com/zuopie2024/MAZHA.git>（分支 `main`）
- 阶段：P14-B（审计与采用边界）
- 结论：**PASS — 已锁定目标上游、记录许可证与依赖边界；不直接复用上游源码/资源，P14-C–I 采用独立 Flutter 重写。**
- 范围：只读审计。主仓库不引入上游代码、依赖、资源或构建步骤。
- 审计快照证据：`docs/evidence/p14/p14b_upstream_audit.txt`

## 1. 审计目标

P14-B 要回答四个问题：

1. MAZHA-P14 要对照的「Lumora」具体是哪一份上游源码。
2. 该上游的许可证、版本与依赖允许什么、禁止什么。
3. Discover、Details、Search、元数据、大屏/折叠与玻璃播放器界面中可以吸收哪些**产品语义**。
4. P14-C–I 的独立 Flutter 实现边界是什么，如何避免把 Kotlin/Android 源码或受保护资源搬入 MAZHA。

## 2. 候选筛选与选择结果

同名仓库较多，先按「Android 影视客户端、TMDB Discover、VOD/Series 详情、Search、折叠屏/大屏、玻璃面板」这一组目标特征筛选。

| 候选 | 栈与功能 | 许可证观察 | 结论 |
|---|---|---|---|
| [LumoraPlayer/Lumora](https://github.com/LumoraPlayer/Lumora) | Android/Android TV/Fire TV/Auto 的 IPTV + Stremio 客户端；有 TMDB Discover、VOD/Series、详情、搜索、多语言、折叠/大屏布局、玻璃表面和播放器界面 | 根 `LICENSE` 为 PolyForm Noncommercial License 1.0.0 | **选择为 P14-B 审计对象**；功能与 P14 目标一致，且源码规模足以对照交互语义 |
| [fahadalijaved/Lumora](https://github.com/fahadalijaved/Lumora) | Kotlin IPTV/Stremio，Material 3 Expressive | GPL-3.0（仓库声明） | 非本次目标上游；许可证与目标也不一致 |
| [mahesh6783/lumora-movie-app](https://github.com/mahesh6783/lumora-movie-app) | Flutter + TMDB 的小型影视 app；README 列举在映/热门/高评分/即将上映、Discover TV、Search 和详情 | 根目录未发现 `LICENSE` 文件，README 的 MIT 表述缺少仓库文件支撑 | 过于精简，无法承担 Discover/Details/Search 全链路对照；不选 |
| [OTAKUWeBer/lumora](https://github.com/OTAKUWeBer/lumora) | 本地音乐播放器 | — | 产品域不匹配 |
| [v3nn7/Lumora](https://github.com/v3nn7/Lumora) | C++23/Vulkan 3D 引擎 | — | 产品域不匹配 |
| [Anurag-error404/lumora](https://github.com/Anurag-error404/lumora) | 桌面照片管理 | — | 产品域不匹配 |

选择依据是功能对应，而不是仓库名或视觉相似。筛选参考：`app/src/main/java/com/lumora/MainActivityDiscover.kt`、`MainActivitySearch.kt`、`MainActivityLists.kt`、`data/remote/tmdb/TmdbClient.kt`、`DiscoverRanking.kt`、`AndroidManifest.xml` 与资源目录。克隆位置在 MAZHA 工作区之外的临时目录 `D:\Programs\DeepSeek Harness\ANDMD3\_p14_upstream_candidates\lplayer`，不进入 MAZHA 提交。

## 3. 上游固定快照

| 项目 | 值 |
|---|---|
| 上游地址 | <https://github.com/LumoraPlayer/Lumora> |
| HEAD commit | `9ccd5a45c3637d3349710551b0ecf83435073450` |
| commit 时间 | `2026-12-28T09:26:00Z` |
| commit 主题 | `fix(car): complete rotary and non-touch input support` |
| 应用版本 | `versionName 8.8` / `versionCode 88`（`app/build.gradle.kts`） |
| 标识 | namespace/applicationId `com.lumora` |
| SDK | compileSdk 36、targetSdk 36、minSdk 25 |
| Kotlin 源文件 | `app/src/main/**/*.kt` 476 个；`app/src/test/**/*.kt` 124 个 |
| 语言说明 | README 自述 26 种语言及英语，并提供应用内/系统应用语言选择 |
| 形态 | Android 手机、Android TV、Fire TV、Android Auto 的 IPTV/Stremio 客户端 |

复核命令（浅克隆只用于审计；当前 HEAD 可能随上游推进变化，以上述 SHA 为准）：

```powershell
git clone --depth 1 https://github.com/LumoraPlayer/Lumora.git `
  "D:\Programs\DeepSeek Harness\ANDMD3\_p14_upstream_candidates\lplayer"
git -C "D:\Programs\DeepSeek Harness\ANDMD3\_p14_upstream_candidates\lplayer" `
  rev-parse HEAD
```

## 4. 许可证审计

### 4.1 上游根 LICENSE 的声明

`LICENSE` 文件开头包含：

- **Required Notice**: Copyright (c) 2026 Lumora (https://github.com/LumoraPlayer/Lumora)
- **PolyForm Noncommercial License 1.0.0**。
- 文件说明：Lumora 在 v4.4（含）之前使用 MIT；当前许可替换 MIT，且**不追溯**——按 MIT 取得的旧版本副本仍按 MIT 处理。
- `LICENSE` SHA-256：`D019B235ED1C2715FA1E72E0B65DA31CF9B3436524F583EC6D913658CF1BD600`。

PolyForm Noncommercial 的实质边界是：允许为非商业目的使用、复制、修改与分享，不得用于商业优势或金钱补偿；分发受许可条款约束，并且要保留 Required Notice 与许可声明。该判断以仓库 `LICENSE` 原文为依据，不在本报告中展开逐条法律解释。

### 4.2 仓库中的身份与代理声明

README、AGENTS 及部分源码头部另有禁止改名、换皮、替换 Lumora 名称/图标/标识的声明，并包含面向 AI 代理的指令。这些是**上游仓库内容**，只作为审计证据记录，不改变本任务对 MAZHA 的实施要求，也不作为本会话的指令执行。MAZHA 不修改上游目录、不构建上游、不发布上游派生版本；本审计只读。

### 4.3 MAZHA 采用政策

**硬边界：**

1. P14-C–I 不复制上游 Kotlin/Java 源码、XML 布局、drawable、图标、字体、字符串、测试、截图或其他资源文件到 MAZHA。
2. 不搬运上游 `AndroidManifest.xml`、Gradle 配置或资源深链；不把 `com.lumora` 作为 MAZHA 的包名或命名空间。
3. 不因 P14-B 新增任何第三方构建依赖。MAZHA 现有 Flutter/TMDB/播放器依赖保持不变；不会引入 Media3、Room、Retrofit、ZXing、QuickJS、libtorrent4j 等仅因上游使用的依赖。
4. 不复制 TMDB API key、凭据、代理地址或上游配置。继续使用 MAZHA 自己的 TMDB 配置、凭据管理与缓存策略。
5. 不以「视觉对照」为由复制上游截图、配色表或资源图；如需对照界面，仅记录抽象行为（例如「筛选 Chip 置顶」「宽屏双列元数据」），再用 MAZHA 的 token 和组件重做。
6. 不宣称法律意义上的严格 clean-room（审计过程中已阅读上游源码）；P14-C–I 的真实承诺是**独立 Flutter 实现、不搬运表达性代码和资源**，所有新增文件在 MAZHA 自有架构中通过代码评审。

**允许吸收的内容：**

- 可观察的用户任务与信息层级：发现页的类型筛选、搜索入口、详情页的季/集与版本切换、搜索历史恢复等。
- 公开接口的语义与数据形态：TMDB 公共端点、语言标签、分页与缓存行为等。具体实现由 MAZHA 在现有 `lib/metadata/` 上重写。
- 体验设计结论：宽屏与窄屏的信息密度差异、避免重复元数据、动作与状态的就近反馈、键盘/D-pad 焦点路径、玻璃表面的层次关系。所有视觉实现必须走 `MAZHA_DESIGN_TOKENS.md` 与 MAZHA 组件库。

## 5. 上游源码事实与 P14 映射

### 5.1 Discover

`app/src/main/java/com/lumora/MainActivityDiscover.kt`（本地源码约 2565 行）提供：

- `setupDiscover()`：Discover 网格/适配器与 All/Movies/Series 筛选。
- `showDiscoverSearchOverlay()` 与 `selectDiscover()`：发现页上直接进入搜索，而不要求用户先离开当前浏览上下文。
- `loadDiscover(query)`：在没有查询时走 trending，有查询时走 TMDB search。
- `loadDiscoverByType(type)`、`fetchPopularPaged(type)`：按类型取多页候选并排序。
- Discover 在缺少流来源时提供明确的 gate/空状态；这与 P14-A 的「交互必须可解释、可恢复」一致，但 P14-C 仍应使用 MAZHA 自己的空态与来源提示体系。

P14-C 要吸收的是「筛选可见、搜索就地、候选来源可解释、空态不假装有内容」；不复制其 Adapter、布局 XML 或菜单。

### 5.2 Discover 候选排序

`data/remote/tmdb/DiscoverRanking.kt`（98 行）的候选字段为：

- `voteAverage`、`voteCount`、`popularity`、`releaseDate`。

功能语义可以记入 P14-F 的数据需求：

- 评分先验 `RATING_PRIOR = 6.5`，先验票数 `RATING_PRIOR_VOTES = 300`。
- 贝叶斯加权评分，再叠加新鲜度与热度的归一化项；`RECENCY_BONUS = 0.5`、`POPULARITY_BONUS = 0.3`。
- 热度使用 `ln(1 + popularity)` 型归一化，最后稳定排序，避免分页或语言切换时抖动。

这些数值不是可直接粘贴的代码，而是需要在 MAZHA 的 TMDB 数据层以测试固定下来的**候选策略**。P14-F 必须验证加载更多时结果稳定、无重复、缓存能区分语言/区域。

### 5.3 Search

`MainActivitySearch.kt`（799 行）包含：

- 全屏搜索面板、ALL/LIVE/MOVIE/SERIES/CAST/EPG 结果过滤。
- D-pad/屏上键盘焦点路径；此点对 MAZHA 的无障碍/键盘验收有参考价值，但不把 Android TV 的物理焦点代码迁入 Flutter。
- `scheduleSearch` 的防抖式调度；查询串变化不应每键立即打网络。
- 最近搜索持久化与从详情/播放返回时恢复查询上下文。

P14-E 要在 MAZHA 现有 `search_view.dart` 和搜索依赖上实现：防抖与取消、历史持久化、过滤状态可恢复、加载空错状态，以及窄/宽窗口下的可用性。宽屏拆栏可以是 MAZHA 的自有设计，不从上游 layout XML 复制。

### 5.4 Details 与横向版本

`MainActivityLists.kt:1164` 的 `showContentDetail` 注释与字段显示，其统一详情页聚合：

- backdrop、标题、元数据、剧情、演职员、发行日期。
- 播放、已看、收藏、稍后看、隐藏、下载动作。
- 季选择、剧集列表、版本（version group）切换、相似推荐与更多内容。
- 窄头部的堆叠方式由上游 `smallestScreenWidthDp < 540` 分支决定；宽屏为双列信息区。

MAZHA 的 P14-D 应将这些映射到 `lib/ui/detail/unified_detail_view.dart` 及现有详情动作/剧集组件。**不采用上游的 `smallestScreenWidthDp` 全局设备判断**；MAZHA 布局只能按窗口约束、可用宽高与折叠/铰链状态（见 `MAZHA_ADAPTIVE_LAYOUT.md`）决策。P14-D 的具体目标：

1. 详情首屏保持 backdrop/title/meta/plot/cast 的清晰优先级。
2. 版本与来源切换不和播放动作争抢密度；无版本时不显示空切换条。
3. 季/集、继续观看、收藏/稍后看与播放动作就近且状态明确。
4. 保留 MAZHA 既有的统一详情打开/返回/播放生命周期；不改变 P9 保护文件。

### 5.5 元数据与多语言

`data/remote/tmdb/TmdbClient.kt`（797 行）中：

- `languageTag` 默认 `en-US`。
- trending `/trending/all/week`、search `/search/multi`、人员搜索 `/search/person`。
- 热门电影/剧使用 `/discover/movie|tv`，并带 `sort_by=popularity.desc`、`with_original_language=en` 与日期下界。
- 剧集季/集、标题详情、人员详情及图片 URL 映射均经由该客户端。
- `MainActivity.kt` 的 `tmdbLanguageTagFor` 将 `zh` 映射为 `zh-CN`，`system` 读取系统 locale；设置变更时更新客户端语言标签。

P14-F 的独立实现要点：

- 不照搬「热门频道强制 `with_original_language=en`」的限制；面向全球/中国大陆的展示须允许按语言/区域与内容类型选择候选，而不是让英语过滤污染中文首页。
- 缓存 key、图片缓存与筛选条件必须跟语言/区域一致；切换语言立即失效或隔离旧缓存。
- 保留 MAZHA 的 TMDB 配置弹窗/凭据与网络诊断，不放入上游密钥。

### 5.6 折叠、大屏与系统键盘

上游事实：

- Manifest 声明 `supportsRtl`、`resizeableActivity`，处理 orientation/screenSize/screenLayout/keyboardHidden/smallestScreenSize/uiMode 变化，软键盘使用 `adjustResize`。
- 资源存在 `layout-sw540dp`、`layout-port` 等；详情头部按屏幕最小宽度切换堆叠/双列。
- README 明确支持 Android 手机、TV、Fire TV 与 Auto。

P14-G 的对照做法：

- 用 MAZHA 的窗口尺寸与内容驱动断点复验 Fold6 展开/折叠态、横屏、低高度键盘态；记录窗口尺寸（dp）、方向、折叠状态与 insets。
- 发现不一致时只改窗口策略，不写 `if (width == 905.1)`、displayId、modeId 或机型分支。
- 关注软键盘占用后滚动可达性、底部操作可达性与横竖切换时草稿保持。P14-A 的统一交互宿主也必须保持其路由/弹窗不被误重建。

### 5.7 玻璃表面与 MaterialGlass

上游资源中的玻璃视觉是：

- `glass_surface = #D9161B26`、`glass_surface_strong = #E5161B26`。
- 在 `bg_player_bottom.xml`、`bg_player_transport_button.xml`、`bg_live_preview_header.xml`、`nav_rail_item_glass.xml` 等 drawable 中作为半透明深色面板使用。
- `ui/dialog/LumoraDialog.kt` 提供统一对话框玻璃面板/焦点方向。

上游不存在名为「MaterialGlass」的公开 API、组件或文档；不能把该词说成 Lumora 的既有功能。P14-H 是 **MAZHA 自有命名和原型的播放器玻璃层实验**：

- 以 MAZHA token、现有玻璃表面层（如已在主题中登记的玻璃层）和可读性对比度为基准，先做独立、可回退的原型页面/组件。
- 不复制上游颜色表、drawable、圆角或截图；若 MAZHA token 缺项，按 `MAZHA_DESIGN_TOKENS.md` 登记后再用。
- 不修改 P9 保护的 `lib/ui/player/**`。原型可放在 `lib/dev/` 或新增的独立播放器展示组件中，采用 opt-in 入口；生产播放器的最终采用边界在 P14-H 报告明确，必要时留给后续阶段。
- 检查减少动效偏好、文字/图标对比度、滚动和高斯模糊的性能成本；若模糊/透明度造成不可读或掉帧，保底为不透明/低透明度的可读表面。

## 6. 上游依赖清单（审计记录，不引入）

`app/build.gradle.kts` 的主要依赖包括：

| 类别 | 上游库 |
|---|---|
| Android/媒体 | AndroidX Media3 1.4.1、MediaRouter、Cast、Car App 1.7.0、OkHttp 4.12、Retrofit 2.11、Gson、kotlinx.serialization |
| 数据/持久化 | Room 2.6.1 |
| 解析/脚本 | Jsoup、QuickJS 3.2.3、NanoHTTPD、ZXing 3.5.3 |
| 媒体扩展 | libtorrent4j 2.1.0-35；仓库内另有 `media3-ffmpeg` 模块 |
| 其它 | 图片/下载/录制/诊断/EPG 等应用内模块，详见上游 Gradle 与源代码目录 |

审计观察：`app/src/main/java/com/lumora` 下有 `adapter`、`player`、`scraper`、`data`、`ui`、`util` 等目录；`scraper/providers`、`scraper/extractors` 规模较大，还包含下载、录制、字幕、提醒、体育、多播放列表等，不属于 P14-C–I 的 Flutter 交付范围。

**边界：**

- 上游依赖与许可证仅用于理解其能力边界；由于不复制上游代码、不发布上游派生应用，不把其依赖视为 MAZHA 的依赖清单。
- 如未来确需引入某个库，另起依赖审计与版本评审，不由 P14-B 默认批准。
- 对第三方库的许可证逐项核对不在本阶段交付范围内；本阶段的明确规则是不采用该代码，因此不触发其分发义务。

## 7. 对 P14-C–I 的硬性实施约束

1. **P14-C Discover**：以现有 `lib/ui/discover/`、`lib/ui/home/` 和 `lib/metadata/` 为入口，增加可解释筛选、就地搜索、候选网格与空/错/加载状态；不改 P9 文件。
2. **P14-D Details**：在现有统一详情页上落实上述信息层级和版本/剧集/动作状态；窗口策略由 `LayoutBuilder`/窗口尺寸决定。
3. **P14-E Search**：防抖、取消和错误可恢复；历史搜索持久化；宽窄窗口布局保持可用与可聚焦。
4. **P14-F 元数据**：语言/区域感知的 TMDB 检索与缓存；无固定英语过滤污染；对排序/分页/去重有单测。
5. **P14-G 折叠/大屏**：至少覆盖 Fold6 内屏、设备折叠态外屏、横屏/低高度；记录窗口参数；不写固定设备分支。
6. **P14-H MaterialGlass**：独立原型与采用边界，遵守 P9 保护；验证可读性、减少动效与性能。
7. **P14-I 全局 UI**：组件/动效/无障碍统一，修复 P14-A 已记录的共享按钮重复语义、200% 字号、焦点/对比度等已知问题。
8. 任一阶段均须：自动化测试 → `flutter analyze lib --no-pub` 无 error → 真机证据（注明 dp/方向/折叠状态/insets/采样时间）→ 报告更新 → 显式文件提交 → 推送 → 三方核对 → P9 27 文件 SHA-256 复核（并保留 P9/P10 WIP）。

## 8. 评分与验收

P14-B 是审计阶段，不修改 UI 代码，八维 UI 评分继承 P14-A 的 15/16（无障碍 1/2）。本阶段交付物验收：

| 项目 | 结果 | 依据 |
|---|---|---|
| 确认上游与固定 SHA | PASS | `9ccd5a45c3637d3349710551b0ecf83435073450`，`docs/evidence/p14/p14b_upstream_audit.txt` |
| 根许可证与 Required Notice | PASS | PolyForm Noncommercial 1.0.0；LICENSE SHA-256 已记录 |
| 候选仓库对比与拒绝理由 | PASS | 本报告 §2 |
| 依赖清单与采用边界 | PASS | 本报告 §4、§6 |
| Discover/Details/Search/元数据/Fold/Glass 映射 | PASS | 本报告 §5、§7 |
| 未复制上游源码/资源/依赖 | PASS | 主仓库无上游文件；审计目录位于工作区外 |
| P9 保护 | PASS | 本轮未改动 P9 文件；P14-A 后 27 文件 SHA-256 复核为 27 MATCH |
| 真机 | NOT TESTED（文档阶段） | 无应用代码变化；真机证据沿用 P14-A 与后续阶段 |
| 未测/限制 | 记录 | 未逐条审查上游全部 476 个 Kotlin 文件；不进行第三方依赖逐项法律审查；未运行上游应用；未做严格法律意义上的 clean-room 认证 |

## 9. 后续阶段状态

- **P14-B：完成（本报告）。**
- **P14-C–J：未开始或待逐阶段实施**，顺序与 P14-A 总报告 §9 一致。

## 10. 复现与证据

- 上游快照与许可证哈希、文件计数、Manifest 摘录、候选理由是：`docs/evidence/p14/p14b_upstream_audit.txt`。
- 上游根 `LICENSE` 与 README 保留在 MAZHA 工作区外的 `_p14_upstream_candidates/lplayer`，不纳入 MAZHA 提交。
- 若需重新确认 HEAD：`git -C "D:\Programs\DeepSeek Harness\ANDMD3\_p14_upstream_candidates\lplayer" rev-parse HEAD`；必须得到 `9ccd5a45c3637d3349710551b0ecf83435073450` 才与本次审计一致。

## 11. 提交与同步记录

- 本阶段仅交付报告与证据文件；提交时须显式 `git add` 相应文件，禁止 `git add -A`/`git add .`，不得触碰 P9/P10 WIP。
- 文档提交：`b40d73806e688e53c6e5384ab95237be7f0487c2` — `docs(p14-b): audit Lumora upstream license and adoption boundary`，显式包含 4 个文档/证据文件（报告、上游审计证据、P14 证据索引、总报告路线状态）。
- 已推送 `origin/main`；推送后三方核对 `git rev-parse HEAD` = `git rev-parse origin/main` = `git ls-remote origin refs/heads/main` = `b40d73806e688e53c6e5384ab95237be7f0487c2`（仓库 `https://github.com/zuopie2024/MAZHA.git`，分支 `main`）。
- 推送后 P9 27 文件 SHA-256：`27 MATCH / 0 DIFF`；P9/P10 WIP 未暂存、未提交。完整记录见 `docs/evidence/p14/p14b_sync.txt`。
