# MAZHA R1.1 · 首次启动「开始使用」流程

> 任务：MAZHA-R1.1-UI-REORGANIZATION-AND-HOME-REDESIGN（m207277 / m207325 / m207910）
> 口径：PASS / PARTIAL / NOT TESTED

## 1. 目标

- 全新安装（没有任何订阅、没有可用站点配置）启动后，先进入「开始使用」引导页：输入或粘贴订阅地址 → 解析校验 → **只有解析出有效站点后才进入主界面**。
- 空白输入、无法解析、解析出 0 个站点、网络异常：留在引导页并给出可读提示；失败的订阅地址被撤销，不污染订阅列表。
- **老用户兼容**：已保存订阅地址，或已有配置站点（例如覆盖注入的 `subscriptionProvider`），或已有本地单文件站源，都直接进主界面，不再走引导；不引入新的持久化标记键，避免迁移状态。
- 不破坏既有 `IndexedStack` 五 tab 保活、导航栏（dock）与 `app_smoke_test` / `p3_shell_keepalive_test` 的测试路径。

## 2. 结构

| 文件 | 角色 |
|---|---|
| `lib/providers/start_flow_providers.dart`（新） | `StartFlowState { bool busy }`；`StartFlowNotifier.markBusy(bool)`（同值不通知）；`startFlowProvider`（不持久化） |
| `lib/ui/onboarding/start_view.dart`（新） | 引导页 `StartView`（`ConsumerStatefulWidget`）：输入、粘贴、提交、错误提示、成功放行 |
| `lib/l10n/start_r11_strings.dart`（新） | 7 语（zh/en/es/fr/ja/ko/ru）文案表 + `startR11String(s, key)`；键：title / subtitle / fieldLabel / hint / paste / add / parsing / empty / invalid / failed / privacy |
| `lib/ui/shell/app_shell.dart`（改） | `build()` 开头的门控逻辑（见 §3） |
| `lib/ui/subscription/subscription_view.dart`（改） | `_submit()` 中 `reloadCurrent()` → `switchTo(input)`（修复首次添加时空 active 不解析的缺陷，见 §6） |
| `lib/providers/catvod_providers.dart`（无改动） | `activeSourceProvider.switchTo` / `forgetSource`、`parsedConfigProvider`（既有） |
| `lib/providers/subscription_providers.dart`（无改动） | `subscriptionListProvider.add / remove / load`（既有） |

## 3. 门控判定（`lib/ui/shell/app_shell.dart:180-207`）

```
startBusy            = ref.watch(startFlowProvider.select((s) => s.busy))
hasSubscriptionUrls  = ref.watch(subscriptionListProvider.select((s) => s.urls.isNotEmpty))
subscriptionAsync    = ref.watch(subscriptionProvider)
hasConfigSites       = subscriptionAsync.value?.sites.isNotEmpty ?? false
hasLocalSites        = ref.watch(singleFileSitesProvider.select((sites) => sites.isNotEmpty))

if (startBusy) return const StartView();
if (!hasSubscriptionUrls && !hasConfigSites && !hasLocalSites) {
  if (subscriptionAsync.isLoading) return const SizedBox.shrink(); // 等首帧解析落定，避免老用户闪一下引导页
  return const StartView();
}
// 否则进入原 AppShell（IndexedStack + _LazyTab + NavigationDock …）
```

| 场景 | `startBusy` | urls | config.sites | 本地单文件站 | subscriptionAsync | 显示 |
|---|---|---|---|---|---|---|
| 全新用户（无任何数据） | false | 空 | 空 | 空 | 非 loading（null） | `StartView` |
| 冷启动解析中（老用户） | false | 空 | 未知 | 空 | loading | `SizedBox.shrink()`（瞬时） |
| 老用户（已保存 urls） | false | 非空 | — | — | — | 主界面 shell |
| 老用户（config 有站点，测试/覆盖） | false | 空 | 非空 | — | — | 主界面 shell |
| 本地单文件站源 | false | 空 | 空 | 非空 | — | 主界面 shell |
| 提交校验中 | true | 可能已加入 | — | — | — | `StartView`（保持） |
| 提交成功 | false | 非空 | 非空 | — | — | 主界面 shell，`shellProvider.index = 0`（点播源 tab） |
| 提交失败 | false | 空（已撤销） | 空 | 空 | 非 loading | `StartView` + 错误提示 |

> 注：`SizedBox.shrink()` 分支同时解决测试环境问题——`test/p3_shell_keepalive_test.dart` 使用 `flutter/material` 的 `MaterialApp`，不提供 `material_ui` 的 `MaterialLocalizations`；如果首帧直接渲染含 `material_ui` `TextField` 的 `StartView`，`_TextFieldState.build` 会断言 `No MaterialLocalizations found.`。转圈结束时 `subscriptionProvider` 已是 `TvBoxConfig(sites: [...])`，直接走主界面，不会渲染 `StartView`。生产环境 `lib/app.dart` 的 `material_ui` `MaterialApp` 自带 `GlobalMaterialLocalizations.delegates`，`StartView` 正常可用。

## 4. StartView 页面

- 结构：`MazhaSystemOverlayRegion(surface: SurfaceLevel.page)` → `Scaffold` → `Stack[Positioned.fill(LiquidBackdrop()), SafeArea(Center(ConstrainedBox(maxWidth: 560, ListView(padding: fromLTRB(20,24,20,32)))))`。
- 内容：
  1. Hero 渐变卡（`cornerXxl`、主题 `primary/tertiary/secondary` 派生）：`MAZHA` + sparkle 小标、`startR11.title`（「开始使用」）、`startR11.subtitle`。
  2. 输入卡（`SurfaceLevel.card`、`cornerXxl`）：
     - 标题 `startR11.fieldLabel`（订阅地址）；
     - `TextField(controller, enabled: !_busy, minLines: 2, maxLines: 4, textInputAction: done, onSubmitted: _submit)`；`InputDecoration`：`hintText: startR11.hint`（粘贴订阅地址或 TVBox 配置 JSON）、`filled` + `surfaceContainerHighest`、无边框圆角输入框、聚焦时 `primary` 细描边；
     - 「粘贴」文字按钮（`ExpressiveButton` text/small，`GlyphIcon(AppGlyphs.paste)`）→ `Clipboard.getData(kTextPlain)` 填入；
     - 「添加并开始」主按钮（`ExpressiveButton` filled/large/expand，`loading: _busy`，`GlyphIcon(AppGlyphs.check)`）；`_busy` 时文案切到 `startR11.parsing`（正在解析订阅…）并禁用；
     - 错误提示（`_message`，`footnote`、`colorScheme.error`）；
     - 隐私说明行（lock 图标 + `startR11.privacy`：订阅地址只保存在本机）。
  3. 全页底部 `LiquidBackdrop`（无 Timer；reduceMotion / TickerMode / 生命周期暂停）。

## 5. 提交流程（`_submit`）

```
if (_busy) return;
input = _controller.text.trim();
if (input.isEmpty) { _message = startR11.empty; return; }
busy = true; _message = null; startFlow.markBusy(true);
ok = false;
try {
  await subscriptionListProvider.notifier.add(input);           // 去重追加，makeActive 默认 true
  await activeSourceProvider.notifier.switchTo(input);          // 显式激活（首次空 active 时 reloadCurrent 空转）
  final parsed = await ref.read(parsedConfigProvider.future);   // 等解析落定
  if (!mounted) return;
  if (parsed == null || parsed.siteCount <= 0) {
    failure = startR11.invalid;                                  // 没有解析到可用内容，请检查订阅地址
  } else {
    ok = true;
  }
} catch (error) {
  failure = startR11.failed.replaceAll('{error}', '$error');     // 解析失败：<error>
} finally {
  if (!ok) await activeSourceProvider.notifier.forgetSource(input); // 撤销订阅、清 active/health
  startFlow.markBusy(false);
  if (mounted) {
    if (ok) ref.read(shellProvider.notifier).select(0);          // 进入「点播源」首页
    setState(() { _busy = false; _message = failure; });
  }
}
```

- **为什么用 `switchTo(input)` 而不是 `reloadCurrent()`**：`ActiveSourceController.reloadCurrent()` 读取 `state.value?.url`，在全新安装（`activeUrl` 为空）时得到空串，`_activate('')` 直接返回 idle，不会解析新添加的地址。`switchTo(input)` 显式激活目标地址；订阅列表 `add()` 已把 active 设为该地址，`_activate` 成功后 `subscriptions.setActive(url)` 幂等。
- **成功判定**：`parsedConfigProvider` 由 `activeSourceProvider.future` 派生，`ActiveSource.config == null` 返回 null；`siteCount <= 0` 同样视为无效（`_finish` 要求 `config.isValid` 即 `sites` 非空，故实际上 `config != null` 时 `siteCount` 必 > 0，判空双保险）。
- **失败清理**：`forgetSource(input)` 内部：若当前 active 是该地址 → `remove` → `load` → 剩余为空 → `clear()`；若还有其它地址则切换到剩余第一个。失败地址不会留在订阅列表。
- **撤销后重复提示**：`StartView` 的 State 在失败时保持挂载（`flow.busy` 仍为 true 期间 `StartView` 未被替换；`finally` 中先 `forgetSource` 再 `markBusy(false)`，同一帧内完成 `setState`），`_message` 保留显示。
- **防重复提交**：`_busy` 与 `startFlowProvider.busy` 双重门；`finally` 中 `mounted` 检查。
- **作用域**：`startFlowProvider` 只在本次会话内存中存在，不写 SharedPreferences。

## 6. 顺带修复：订阅页面首次添加不解析

`lib/ui/subscription/subscription_view.dart` 的 `_submit()` 在 `add(input)` 之后调用 `reloadCurrent()`；全新安装时 `activeSourceProvider` 的当前值为空（`url` 为空），`reloadCurrent()` 取到空串不解析，导致“首次从订阅页添加订阅后页面无变化”。R1.1 改为 `await ref.read(activeSourceProvider.notifier).switchTo(input)`，并保留后续 `await ref.read(parsedConfigProvider.future)`、成功弹层与 `shellProvider.select(0)` 的既有逻辑。

## 7. 边界与行为

| 情况 | 行为 |
|---|---|
| 空输入 / 仅空白 | 不发起解析；提示 `startR11.empty`（先填一个订阅地址） |
| 重复地址 | `add` 去重；仍执行 `switchTo` 重新激活/解析 |
| 无效地址 / 解析出 0 站点 | 留页 + `startR11.invalid`；`forgetSource` 撤销；订阅列表恢复为空 |
| 解析抛异常 | 留页 + `startR11.failed`（附原始错误）；撤销 |
| 解析中 | 按钮 loading + 文案 `startR11.parsing`；输入框禁用；不可重复提交 |
| 用户清空全部订阅（之后） | 无 urls、无 config sites → 再次显示 `StartView`（无持久化标记；按“以有效订阅为准”口径） |
| 老用户（有 urls / config sites / 本地站源） | 直接进入主界面，不显示引导 |
| 测试环境 | `StartView` 可被 widget 测试渲染（使用 `material_ui` 的 `MaterialApp` + `GlobalMaterialLocalizations.delegates`）；`p3_shell_keepalive_test`（`flutter/material` host）通过 loading 分支规避 MaterialLocalizations 断言 |

## 8. 测试

`test/r1_1_start_flow_test.dart`（5 例，全过）：

1. **全新用户**：无订阅、无站点 → `StartView` 存在、文案「开始使用」/「添加并开始」可见、无 `NavigationDock`、`repo.parsedUrls` 为空（未发起解析）。
2. **空输入**：点「添加并开始」→ 显示「先填一个订阅地址」，仍为 `StartView`，不触发解析。
3. **无效订阅**：`parse` 抛 `StateError` → 留在引导页、无 dock、`repo.parsedUrls` 包含该地址、「没有解析到可用内容，请检查订阅地址」可见、`subscriptionListProvider.urls` 为空（已撤销）。
4. **有效订阅**：`parse` 返回 1 个站点 → 无 `StartView`、`NavigationDock` 存在、`urls` 包含该地址、`activeSourceProvider.value?.ready == true`、`shellProvider.index == 0`（kHomeTabIndex）。
5. **老用户**：prefs 预置 `subscription_urls` → 直接主界面（无 `StartView`，有 `NavigationDock`）。

配套回归：`test/app_smoke_test.dart`、`test/p3_shell_keepalive_test.dart`（都通过 `subscriptionProvider` override 注入站点配置；未加载 `subscriptionListProvider`，验证“老用户兼容”的分支）。

假仓库：`_FakeRepo extends CatVodRepository { parse(input) → ParsedConfig(config: _config, sourceUrl: input, elapsedMs: 5) 或抛 error；applyConfig(config) → config.sites.length; }`。

## 9. 结论

- 首次启动「开始使用」必需有效订阅源才放行：**PASS**
- 空输入/无效订阅留页且不污染订阅列表：**PASS**
- 老用户（已存 urls / 已有 config sites / 本地站源）不重走引导：**PASS**
- 真机走查（全新安装清除数据后的首次启动）：见 `docs/evidence/r1_1/device_acceptance.txt`

## 10. 参考来源审计（sameerasw）与真机补充（2026-12-21 晚）

- **参考对象核对**：抓取 `https://github.com/sameerasw?tab=repositories`（经 `r.jina.ai`）得到公开仓库清单（essentials、Overcast、Balance、essentials-configs、MeDrop、Daily 等约 30 个），未发现名为「Get Started / 开始使用」的独立仓库或页面；抓取 `https://sameerasw.com` 亦未检出独立「开始使用」入口（仅有更新日志式文案）。结论：本页按用户描述与 MAZHA 既有订阅流程实现，不复刻某个具体页面；审计结论为「未检索到可引用的独立参考资源」，如实记录，不计为功能缺口。来源：`https://github.com/sameerasw`、`https://sameerasw.com`。
- **真机补充**（Fold6 内屏 1856×2160 px = 707.0×822.9 dp，420dpi）：
  - `20_returning_user_relaunch.png`：老用户（已有订阅）强制停止后重开 → 直接进主界面（无 `StartView`、dock 出现）。
  - `28_empty_sources_back_to_start.png`：订阅管理删除全部订阅 → 返回后重新显示 `StartView`（无 dock）。
  - `29_readd_after_empty_start.png`：在空源引导重新输入有效订阅 → 约 20s 后再次进入主界面。
- 口径：上述三项 **PASS**。
