# MAZHA 主题系统现状审计（R1 迁移前基线）

> 阶段：MAZHA-ITB-CUSTOMIZATION-MIGRATION-R1 · 文档 C
> 审计日期：2026-12-21（本地）
> 基线：仓库 `D:\Programs\DeepSeek Harness\ANDMD3\M3CatVod`，`git rev-parse HEAD` = `7dd1b4291000d2b51495a82f8ae2e3346bd5cb69`（= origin/main）
> 工作区保护：P9 阶段 23 行未提交改动（10 个 M + 13 个 ??）全程未触碰
> 说明：本审计记录 R1 改动之前的现状；R1 之后的形态见 `MAZHA_ITB_CUSTOMIZATION_MAPPING.md`。

---

## 1. 主题装配链路（R1 前）

```
AppearanceSettings（appearanceProvider · SharedPreferences: appearance_settings）
        │
        ▼
M3CatVodApp.build (lib/app.dart)
  seed = primaryColor==null ? (systemAccentProvider ?? kDefaultPrimaryColor)
                           : colorOfInt(effectivePrimaryColor)
  lightScheme / darkScheme = resolveColorScheme(brightness, seed,
                                style: appearance.colorStyle,
                                pureBlack: appearance.pureBlack)
  MaterialApp(
    theme: buildAppTheme(lightScheme, Brightness.light, fontFamily),
    darkTheme: buildAppTheme(darkScheme, Brightness.dark, fontFamily),
    themeMode: appearance.themeMode,
    themeAnimationStyle: AnimationStyle.noAnimation,
    builder: ThemeCrossFade → AppFrame → Stack[child, QuarkWebHost],
  )
```

`AppFrame`（lib/app_frame.dart）：`MediaQuery`（合成文本缩放）→ `MazhaSystemOverlayRegion` → `MeasureScope` → `ViewScope` → `LiquidGlassScope` → `LiquidGlassHost` → `child`。R1 之前它没有任何背景层。

`buildAppTheme`（lib/theme/app_theme.dart）：
`ThemeData(useMaterial3: true, pageTransitionsTheme: FadeForwards(android, background=SurfaceLevel.page), actionIconTheme, colorScheme, fontFamily, extensions: [ElevatedColorScheme(dark)]).withAppShapes.withAppSurfaces.withAppTypography`。

## 2. 文件与职责清单（R1 前）

| 文件 | 职责 | 关键事实 |
|---|---|---|
| `lib/theme/theme_style.dart` | 外观枚举 + 颜色工具 | `ColorStyle { vivid(鲜明), tinted(柔和着色), soft(低饱和), monochrome(单色) }`，variant：vivid/tinted→content、soft→tonalSpot、monochrome→monochrome；`LiquidGlassMode { none, standard, ultra }`；`TabAnimation { slide, fade }`；`NavigationBarStyle { floating, docked }`；`kDefaultPrimaryColor=0xFF007AFF`；`kDefaultPrimaryColors` 12 色；`parseHexColor / hexOfColor / colorOfInt`；`kFontFamilies` |
| `lib/theme/color_scheme.dart`（29 行） | scheme 解析 | `ColorScheme.fromSeed(seedColor, brightness, dynamicSchemeVariant: style.variant)`；`pureBlack` 且 dark 时只把 `surface/surfaceContainerLowest/Low/Container` 改为 #000 / #0A0A0A / #101010 |
| `lib/theme/app_theme.dart` | ThemeData 组装 | `buildAppTheme({colorScheme, brightness, fontFamily})`；`withAppShapes → withAppSurfaces → withAppTypography`；页面转场 FadeForwards；暗色额外 `ElevatedColorScheme` 扩展 |
| `lib/app.dart` | App 接线 | 监听 `appearanceProvider` 与 `systemAccentProvider`；`ThemeCrossFade`；`AppFrame`；`KeyboardInsetHold`；`QuarkWebHost` 叠层；`themeAnimationStyle: noAnimation`（切主题靠 ThemeCrossFade） |
| `lib/app_frame.dart` | 全局壳层 | 文本缩放、insets 顶档、系统 overlay 亮度、ViewScope、LiquidGlassScope/Host |
| `lib/providers/app_providers.dart` | 唯一外观状态源 | `AppearanceSettings`：`themeMode/primaryColor/primaryColors/colorStyle/pureBlack/liquidGlassMode/navigationBarStyle/tabAnimation/textScale/fontFamily/sidebarBlur/localeCode/regionCode/navMode/floatNavHorizontal/floatNavVertical/navOrder/navHidden/discoverOrder/discoverHidden`；JSON 持久化 `appearance_settings`；`AppearanceNotifier` 全套 setter + `reset()` |
| `lib/ui/theme/theme_center_view.dart`（676 行） | 外观中心页 | `ThemeLivePreview` → 外观模式三态 → 纯黑模式（当时仅 开/关 二段 `CapsuleSegmented<bool>`）→ 主题色 `_ColorSection`（跟随系统 swatch + 12 色 swatch + 添加/编辑/删除 + 4 个 `ExpressiveChip` 配色风格）→ 导航栏样式 → 切换动画 → 液态玻璃 → 导航栏自定义 → 字体 → 文字大小 Slider 0.8..1.5 → DiagSection |
| `lib/ui/theme/theme_preview.dart` | 外观页实时预览 | `watch(appearanceProvider)` + `systemAccentProvider`；`resolveColorScheme` light/dark；三态拆左右浅/深分屏；高度 196（R1 前） |
| `lib/ui/theme_cross_fade.dart` | 主题切换过渡 | `didChangeDependencies` 检测 `Theme.of` 变化后抓旧帧 RepaintBoundary 快照并 `dstOut + plus` 淡出 |
| `lib/ui/surface.dart` | 表面层级 | `SurfaceLevel.page/card/block/inset`；`colorOf(cs)`（page=dark?surface:surfaceContainer，card=dark?surfaceContainer:surfaceBright，block=dark?surfaceContainerHigh:surfaceContainer，inset=surfaceContainerHighest）；`withAppSurfaces` 配置 divider/card/dialog/popupMenu/navigationBar/bottomSheet/按钮 focus ring；`ElevatedColorScheme` |
| `lib/ui/shape.dart` | 形状 Token | `AppCorner xs4/sm8/md16/lg20/xl24/xxl28/alert34/full1000`；`AppShape.xs..xxl/full/circle/all/top/vertical/of` → `RoundedSuperellipseBorder`；`AppInputBorder`；`withAppShapes` |
| `lib/ui/typography.dart` / `lib/ui/expressive/*` | 字阶 / Expressive 基础件 | `AppTextStyle`；`ExpressiveButton`（`lib/ui/expressive/expressive_buttons.dart`）、`ExpressiveChip`、`CapsuleSegmented`（`lib/ui/widgets/segmented_capsule.dart`）等 |
| `lib/common/poster_palette.dart` | 海报主色提取（P1） | `PosterPalette` 静态缓存（SharedPreferences `poster_palette_v1`）、`warm / cached / of`；详情页 `DetailAccent` 使用；R1 前无全局消费者 |
| `lib/ui/color.dart` | 另一份重复枚举（历史遗留） | 存在同名独立 `enum ColorStyle` 与未使用的 `seededColorScheme`（本次未动，避免影响引用方；见 §5） |
| `lib/l10n/surface_strings.dart` | 外观等用例文案表 | **P9 WIP 受保护文件**：R1 全程不改动；theme_center_view / mine_view / about_view 的 `id('...')` 键会受 l10n_coverage_test 7 语覆盖检查 |

## 3. 能力差距矩阵（MAZHA R1 前 vs ImageToolbox Customization）

| ITB 能力 | R1 前 MAZHA | 结论 |
|---|---|---|
| 9 种 PaletteStyle | 4 个 `ColorStyle`（vivid/tinted/soft/monochrome），且 vivid 与 tinted 映射同一 variant | 缺失 / 映射简化 |
| 16 默认 ColorTuple + 自定义六槽 tuple | 无（只有 12 个单主色 swatch） | 缺失 |
| 对比度档位 −1..1 | 无（固定 0） | 缺失 |
| 反色主题 | 无 | 缺失 |
| 色盲模拟 8 型 | 无 | 缺失 |
| Emoji 主色 | 无 | 缺失 |
| 系统动态色 Material You | 仅 `systemAccentProvider`（壁纸强调色），非完整 dynamic scheme | 部分 |
| Image Monet（图片取色） | 海报取色仅用于详情页局部主题 | 部分，无全局开关 |
| AMOLED 两档（标准 + 扩展） | 只有 `pureBlack` 布尔，四个表面置黑 | 部分 |
| 应用背景（渐变/照片/透明度/模糊/背景取色） | 无 | 缺失 |
| 边框厚度 | 无 | 缺失 |
| 6 组阴影开关 | 无 | 缺失 |
| 图标形状（IconShape） | 固定超椭圆 `AppShape` | 缺失 |
| 主屏标题覆盖 | 无 | 缺失 |
| 主题库（保存/应用/删除） | 无 | 缺失 |
| 字体 / 字号 / 深浅色 / 导航、动效、玻璃 | 已有（`fontFamily`、`textScale`、`themeMode`、`LiquidGlassMode`、`TabAnimation` 等） | 复用 |
| 颜色切换过渡 | `ThemeCrossFade` 旧帧淡出（`AnimationStyle.noAnimation`） | 复用 |
| 持久化 | SharedPreferences `appearance_settings` JSON（容错解码） | 复用 + 扩字段 |

## 4. 既有测试契约（R1 必须保持）

| 测试 | 约束 |
|---|---|
| `test/app_smoke_test.dart`、`test/p3_shell_keepalive_test.dart` | `AppearanceSettings` 默认构造（`liquidGlassMode` 可命名参数）可用；`_GlassOffAppearance extends AppearanceNotifier` 覆写 `build()` 返回 `const AppearanceSettings(liquidGlassMode: LiquidGlassMode.none)` |
| `test/theme_preview_test.dart` | `theme_preview.dart` 源码含 `ref.watch(appearanceProvider)`、`resolveColorScheme(`、`Brightness.light`、`Brightness.dark`、`ThemeMode.system`；`theme_center_view.dart` 含 `const ThemeLivePreview()` 并 import `theme_preview` |
| `test/p9_page_migration_test.dart` | `theme_center_view.dart` 含 `ExpressiveChip(`、`ExpressiveButton(` |
| `test/p5_vod_explore_r4_3_test.dart` | `appearanceProvider.notifier.load()`、`liquid-glass-tier-*` / `liquid-glass-blur-*` key、`glassEnabled` / `glassUltra` 语义 |
| `test/l10n_coverage_test.dart` | `mine_view` / `theme_center_view` / `about_view` 中 `id('...')`/`idf('...')` 键须 7 语齐全；**这三页源码不得残留中文字面量**（R1 新增的中文文案通过独立 `appearance_r1_strings.dart` 引用，避免触碰 P9 WIP 的 `surface_strings.dart`） |
| `test/p3_5_guard_self_test.dart`、`test/p9_legacy_scan_test.dart` | 源码守卫 20 条：页面不得手搓 `TextButton` 等 Material 按钮（用 `ExpressiveButton` 等基础件）、不得硬编码 `BorderRadius.circular(36)` 等锚点裸值、不得用 `CircularProgressIndicator`/`RefreshIndicator`/`showModalBottomSheet` 等 |

## 5. 现存问题与 R1 处理策略

| 问题 | R1 策略 |
|---|---|
| `lib/ui/color.dart` 有重复 `ColorStyle` 枚举与未用 `seededColorScheme` | 不动（改动面大、与主题迁移无关）；R1 的 `ColorStyle` 仍位于 `lib/theme/theme_style.dart`，全局由 `appearance_scheme.dart` 消费 |
| 旧存档只有 4 种 `colorStyle` | `ColorStyle.fromLegacyName`：`vivid`/`tinted`→`content`、`soft`→`tonalSpot`、`monochrome`→`monochrome`；未知值回落 `content`（默认观感与旧版一致）；保留静态别名 `ColorStyle.vivid / tinted / soft` |
| 纯黑只压四个表面，容器层不黑 | `pureBlack` 走 ITB `toAmoledScheme`（冻结/降亮全部槽位），`amoledExtended` 再把 surface* 系列压成 #000；外观页二段改为 关/标准/扩展 三段（`setAmoledLevel`） |
| `ThemeCrossFade` 只管旧帧淡出，缺少 300ms 全色板补间 | 复用现有 `ThemeCrossFade` 过渡（不重复造动画），作为「颜色切换过渡」实现 |
| 海报取色只在详情页局部生效 | `PosterPalette.monetSeed`（`ValueNotifier<Color?>`）在不同图片主色提取成功时更新，后续修订让缓存命中（`cached()` / `of()` 命中）也经 `_publishMonet` 发布；`app.dart` watch 它作为 `imageSeed` 传 `resolveAppearanceScheme`，由 `allowImageMonet` 开关控制优先级 |
| 无系统 dynamic scheme | 引入已内置依赖 `dynamic_color` 的 `DynamicColorBuilder`（`lib/app.dart`、`theme_preview.dart`），旧系统自动回退 accent/主色 |
| 页面 Scaffold 显式 `backgroundColor: SurfaceLevel.page.colorOf(cs)` | 应用背景开启时，`resolveAppearanceScheme` 按 ITB `withAppBackground` 口径把 surface 族 alpha 设为 `1 - easeOutQuad(transparency) * (dark ? 0.30 : 0.38)`（背景最大透出 30%/38%，保证文字对比度）；`AppBackgroundLayer` 满不透明绘制背景；`buildAppTheme(appBackgroundEnabled: true)` 将 `scaffoldBackgroundColor` 设透明 |
| 预览小屏在系统主题分屏时 6px 溢出（196 高 vs 竖 dock 需求 202） | `theme_preview.dart` `_buildPreview` 高度 196→208（加注释） |

## 6. 测量与验证基线

- `flutter analyze --no-pub lib test/itb_customization_r1_test.dart`（R1 完成后）：392 issues，0 error（warnings 96 / infos 296），触碰文件的 issue 均为既有（未新增）。
- 相关测试（app_smoke / p3_shell_keepalive / theme_preview / p9_page_migration / p5_vod_explore_r4_3 / l10n_coverage）：+92 全部通过。
- 全量 `flutter test --no-pub`（R1 完成后）：`+2687 ~9 -29`；29 条失败全部来自 `p4_host_dsl_test` / `p4_js_category_filters_test` / `p4_js_http_replay_test` / `p4_js_site_client_test`（宿主环境缺少 `quickjs_c_bridge.dll`，与本任务无关），含新增 24 条 R1 测试全部通过。
