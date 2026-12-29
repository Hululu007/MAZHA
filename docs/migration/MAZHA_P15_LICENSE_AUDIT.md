# MAZHA P15 许可审查

日期：2026-12-29
审查范围：P15（MaterialGlass 组件生产化、Discover/Details/Search 固定玻璃层与径向菜单）所参考的外部仓库、页面布局与资源。

## 1. 结论

- P15 未复制 MaterialGlass、Lumora 或任何参考仓库的源码文件、图片、字体、drawable 到 MAZHA 仓库或 APK。
- P15 以既有 MAZHA `LiquidGlass` / `MaterialGlass` 引擎为基础，用 Dart/Flutter 新写了组件库与页面接入代码。
- MaterialGlass 参考仓库为 MIT 许可；其版权与许可文本在本文件保留署名。P15 没有新增第三方包依赖，未修改 `pubspec.yaml`。
- 本地 `_refs/Lumora` 是非目标参考副本（GPL-3.0）；P14-B 审计记录的目标上游 `LumoraPlayer/Lumora` 为 PolyForm Noncommercial 1.0.0。P15 未移植两者代码，不产生新的 Copyleft 或非商业代码分发义务。

## 2. 逐项审查表

| 来源 | 位置 / 版本 | 许可 | P15 使用方式 | 源码/资源复制 | 结论 |
|---|---|---|---|---|---|
| MaterialGlass | `_refs/MaterialGlass`，文档 `docs/appearance.md`、`docs/motion.md`、README 及 `GlassFabMenu`/`GlassRadialMenu`/`GlassMediaControls`/`PressShape`/`PressSpring` 等 | MIT（Copyright (c) 2026 Rikin Marfatia） | 阅读组件几何、按压规则、展开/径向/媒体控制行为后，用 Flutter/Dart 重新实现；弹簧与按压阈值使用既有 `ExpressiveSpringProfile`/新 `MaterialGlassMotion` | 未复制 Kotlin/Compose 源文件、drawable、字体、图片或字符串资源 | 兼容；保留 MIT 署名与许可文本 |
| 本地 Lumora 副本 | `_refs/Lumora`（remote `https://github.com/fahadalijaved/Lumora.git`，HEAD `a1cc950b90f8d57620d7c3ead579abfd9a32d9d5`） | GPL-3.0 | 仅作 Discover/Details/Search 交互与页面节奏研究；P14 已记录其非 P14-B 目标上游；P15 只在 MAZHA 既有页面上加玻璃浮层与入口 | 未复制源码、资源或布局文件 | 无新增 GPL 义务 |
| P14-B 目标上游 Lumora | LumoraPlayer/Lumora（按 `MAZHA_P14B_LUMORA_SOURCE_LICENSE_AUDIT.md` 记录） | PolyForm Noncommercial License 1.0.0 | P14 已实施页面级功能边界；P15 为 MAZHA 自有组件/页面固定层迭代 | 未复制源码、图片、drawable、字体 | 无新增非商业许可代码分发；沿用 P14 边界记录 |
| MAZHA `LiquidGlass` / 既有玻璃 shader | `lib/ui/liquid_glass.dart`、`lib/ui/material_glass.dart` 等 | 本项目既有内部代码 | P15 所有玻璃表面复用该引擎并走 `MaterialGlass`（tinted / 实色回退） | 不涉及外部复制 | 沿用 |
| 运行时海报/封面 | `docs/evidence/p15/*.png` 内截图 | 各自版权归 TMDB/Bilibili/原权利人 | 仅作为真机验收证据；不进入应用资源包、不随源码分发为可复用资产 | 证据截图非应用资源 | 仅测试证据使用 |

## 3. MaterialGlass MIT 许可文本（原文）

MIT License

Copyright (c) 2026 Rikin Marfatia

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## 4. 代码与页面来源核对

- 新增 `lib/ui/material_glass_motion.dart`、`lib/ui/material_glass_components.dart` 为 MAZHA 自有 Dart 实现；没有拷贝 MaterialGlass Kotlin/Compose 文件头、导入或资源引用。
- `lib/ui/player/stage_v2/ref_hud_buttons.dart` 仅调整 `_PressScale` 的缩放值和圆角 morph，保留 P9 守卫结构与既有无障碍/触觉逻辑；`ref_player_stage.dart`、`player_stage.dart` 未修改。
- `lib/ui/discover/discover_view.dart`、`discover_explorer.dart`、`discover_candidates.dart`、`discover_modules.dart`、`detail_shell.dart`、`search_view.dart` 为 MAZHA 生产页面接入；未将 Lumora Compose 代码转写为 Flutter。
- 依赖检查：`pubspec.yaml` 未改，未引入 Media3、Room、OkHttp、Retrofit、QuickJS、ZXing、libtorrent4j 等参考项目依赖。
