# MAZHA-ADAPTIVE-ICON-R1 — Android 动态取色应用图标改造

日期：2026-12-21
范围：仅 Android 启动图标资源 + Manifest + 资源守卫测试 + 文档/证据；未触碰播放器、首页、导航或其他业务模块。

设计基准：Google Material Symbols **Rounded**，**FILL=1 / WGHT=700 / GRAD=200 / OPSZ=24**。
保留完整图形轮廓，圆润厚实现代，不加字母、不加播放三角、不换其它图形。

> **R1 v2（用户指定，2026-12-21）**：字形由 v1 的 `weekend` 改为 **`crop_21_9`**（参数不变：FILL=1 / wght=700 / GRAD=200 / opsz=24，
> Google Fonts 链接：Material Symbols Rounded:crop_21_9:FILL@1;wght@700;GRAD@200;opsz@24）。
> 新矢量 `drawable/crop_21_9_24.xml` 同时作为 adaptive-icon 的 `foreground` 与 `monochrome` 层（用户要求的
> `android:src="@drawable/crop_21_9_24"` 名称）；旧 `drawable/ic_launcher_foreground.xml`、`ic_launcher_monochrome.xml` 删除；
> legacy PNG（方形/圆形 × 5 密度）用新字形重生成。下文 A–J 为 v1 记录（数值/提交为 v1 档案），**v2 差异与重新验收见 §K**。

---

## A. 开工基线与保护情况 — PASS

- 仓库：`https://github.com/zuopie2024/MAZHA.git`，分支 `main`。
- 开工 `HEAD = origin/main = 300f74243b7521b25c2aa9a3ab9a116b38daacb1`（R4.3 收尾提交）。
- 开工 `git status --short` 共 23 行 **既有未提交 WIP（P9 / 并发改动）**：
  `android/app/build.gradle.kts`、`MainActivity.kt`、`docs/p9/P9_1_VISUAL_AUDIT.md`、`lib/l10n/surface_strings.dart`、
  `about_view.dart`、`navigation_dock.dart`、`ref_player_stage.dart`、`scrub_preview.dart`、`player_stage.dart`、
  `test/p9_1_scrub_preview_test.dart`（M）；`ScrubPlayerBridge.kt`、`docs/evidence/p91/*`、`docs/reference/`、
  `docs/roadmap/*`、`test/p9_1_*.dart`（??）。
- 本任务**未修改、未暂存、未提交**上述任何 P9/并发文件；只写入了图标相关文件、新增测试与文档/证据。
- P9 清单保护核对：`C:\pt\p4\p9_manifest_before.txt`（27 条）在提交前后按 `sha256` 复核，工作区 P9 修改保持原样。

## B. 原有图标资源审计 — PASS

- `android/app/src/main/res/` 原只有默认 Flutter 模板图标：`mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`
  （48/72/96/144/192 px，调色板 PNG，Flutter 蓝色 F logo）。
- **没有** `mipmap-anydpi-v26/`（无 Adaptive Icon XML）、**没有** `ic_launcher_round.png`、
  **没有** 图标矢量 drawable（drawable 仅 `launch_background.xml`）。
- `android/app/src/main/AndroidManifest.xml` 的 `<application>` **没有 `android:icon` / `android:roundIcon`**
  （合并清单也只有 `android:label="M3CatVod"`）→ 设备只能使用系统默认/模板图标。
- 构建配置：`android/app/build.gradle.kts` — **无 productFlavors**；`applicationId com.m3catvod`，
  `minSdk 24`、`targetSdk 37`、`compileSdk 37`、`buildTools 37.0.0`；buildTypes：debug（`applicationIdSuffix ".dev"`，不混淆）、
  release（minify + shrinkResources，debug 签名）。
- 品牌色：`lib/theme/theme_style.dart:59 const kDefaultPrimaryColor = 0xFF007AFF;` → 图标背景取 `#007AFF`
  （未新增颜色/形状/字阶/间距/时长 token；图标几何为品牌资产，不是 UI 裸值）。

## C. 新增和修改文件清单 — PASS

新增（资源）：
- `android/app/src/main/res/values/ic_launcher_background.xml`
- `android/app/src/main/res/drawable/ic_launcher_foreground.xml`
- `android/app/src/main/res/drawable/ic_launcher_monochrome.xml`
- `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`
- `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml`
- `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_round.png`（48/72/96/144/192 px）

修改（资源）：
- `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`（默认 Flutter logo → MAZHA 沙发彩色图标）
- `android/app/src/main/AndroidManifest.xml`（`<application>` 增加 `android:icon="@mipmap/ic_launcher"`、
  `android:roundIcon="@mipmap/ic_launcher_round"`）

新增（测试）：
- `test/r1_adaptive_icon_test.dart`（5 组资源守卫，全部通过）

新增（文档 / 证据）：
- `docs/MAZHA_ADAPTIVE_ICON_R1.md`（本文）
- `docs/evidence/adaptive_icon_r1/`（26 文件：真机截图、裁剪特写、`device_acceptance.txt`、`sha256_index.txt`、aapt2 结构摘录）

## D. Adaptive Icon 实现 — PASS

- 图形来源：`MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf`（Google Material Symbols，Apache-2.0），
  用 `fonttools.varLib.instancer` 取实例 **FILL=1 / wght=700 / GRAD=200 / opsz=24**，取 `weekend` 字形轮廓
  （该实例 bounds = (-3,111,964,849)，advance 960）。
- 归一化：按轮廓相对包围盒中心的最大径向 544.97 font units 缩放；`scale = (33 − 1.5) / 544.97 = 0.057801…`，
  字形宽 55.89dp、高 42.66dp，居中于 108×108dp 画布 `(54,54)`。
  最大墨迹半径 **31.5dp < 33dp**（Material adaptive 图标 66dp 安全圆），保证圆形 / squircle 遮罩不裁切。
- `drawable/ic_launcher_foreground.xml`：`<vector>` 108dp / viewport 108，单 `<path android:fillColor="#FFFFFFFF" android:pathData="M 33.28 41.99 … Z"/>`。
  透明背景，未内嵌任何位图。
- `values/ic_launcher_background.xml`：`<color name="ic_launcher_background">#FF007AFF</color>`（= `kDefaultPrimaryColor`）。
- `mipmap-anydpi-v26/ic_launcher.xml` 与 `ic_launcher_round.xml`：
  `<adaptive-icon>` → `<background @color/ic_launcher_background>`、`<foreground @drawable/ic_launcher_foreground>`、
  `<monochrome @drawable/ic_launcher_monochrome>`。
- 旧版 Android（< API 26）：保留彩色 PNG——`mipmap-*/ic_launcher.png`（5 密度，squircle 圆角方形 `rx=24/108`）与
  `mipmap-*/ic_launcher_round.png`（5 密度，圆形）；由 Edge 无头渲染 1024px SVG → PIL LANCZOS 下采样到 48/72/96/144/192 px。
- `AndroidManifest.xml`：`android:icon="@mipmap/ic_launcher"`、`android:roundIcon="@mipmap/ic_launcher_round"`。

## E. Themed Icon 实现 — PASS

- `drawable/ic_launcher_monochrome.xml`：与前景**完全同几何**的单 `<path>` 矢量（白色 `#FFFFFFFF`），透明背景；
  **无** `<bitmap>`、**无** `android:src`、**无** `.png` 引用、**无** `<gradient>`、**无** `<solid>`、**无** `@color` 背景。
- Adaptive Icon XML 中通过 `<monochrome android:drawable="@drawable/ic_launcher_monochrome" />` 声明
  （Android 13+ 的 Themed App Icon 入口）。
- 单色层是"alpha 形状"，由 Launcher 用系统 Monet / 调色板着色，**不是**固定黑色 PNG 假动态取色。
- 守卫测试验证：单 `<path>`、fillColor 仅白、无 bitmap/gradient/solid/@color、无小写命令、与前景 pathData 逐字符一致、
  采样最大半径 ≤33dp 且 >29dp、包围盒中心 (54,54)±0.75dp。

## F. 动态取色真机验证 — PASS

设备：`RFCX61NMQQM / SM-W9025`（Galaxy Z Fold6），Android 15（SDK 35），1856×2160，420dpi；
Launcher `com.sec.android.app.launcher`（One UI Home）；调色板页 `com.samsung.android.app.dressroom`。

| 步骤 | 操作 | 图标底色（原图像素采样） | 截图 |
|---|---|---|---|
| 1 | 初始状态（调色板 ON + “将调色板应用至应用程序图标” ON） | 淡紫 **(122,140,216)** 白沙发（主题图标） | `launcher_themed_lavender_first_look.png` / `launcher_themed_lavender_crop.png` |
| 2 | 关闭“将调色板应用至应用程序图标”+ 应用 | 品牌蓝 **(0,122,255) = #007AFF** 白沙发（彩色 adaptive） | `launcher_color_icon_full.png` / `launcher_color_icon_crop.png` |
| 3 | 重新开启 + 应用 | 淡紫 **(122,140,216)** | `launcher_themed_lavender_full.png` |
| 4 | 更换壁纸（精选第一张 → 完成） | 未重选调色板前仍为淡紫 (122,140,216)；桌面壁纸由深灰旋涡变浅色渐变；调色板页派生色列表随之更新 | `launcher_after_wallpaper_change.png`、`settings_palette_after_wallpaper.png` |
| 5 | 调色板选“壁纸颜色”第 2 个（灰）→ 应用 | 灰紫 **(142,144,159)** | `launcher_themed_grey_full.png` / `launcher_themed_grey_crop.png` |
| 6 | 调色板选“基本颜色”第 1 个（青）→ 应用 | 青 **(68,156,173)** | `launcher_themed_teal_full.png` / `launcher_themed_teal_crop.png` |
| 7 | 复看调色板页（两开关 ON，壁纸颜色#1 选中，预览为青） | (68,156,173) | `settings_palette_teal_applied.png` |

结论：普通彩色图标（#007AFF）与主题图标（系统调色板着色）都已真机显示；同一 APK 在**同一图标**上至少出现
**4 种不同底色**（#007AFF / 122,140,216 / 142,144,159 / 68,156,173），且这些颜色随系统调色板与换壁纸后的派生色变化
→ 动态取色链路真实生效（非固定图标）。

说明/观察：
- 三星 Behavior：**换壁纸后不会自动重新应用**图标色，需在"调色板"页选择颜色并点"应用"；表 4→5→6 即此流程。
- 手动点 Switch 无法切换（uiautomator 显示 `clickable=false`），点整行文字可切换；这是三星设置 UI 行为，与图标无关。

## G. Android 兼容性验证 — PARTIAL

- API 35 真机（本机）：彩色 adaptive 图标（#007AFF）**PASS**；主题图标（monochrome + 调色板）**PASS**；
  换壁纸/换调色板颜色变化 **PASS**。
- API 24–25（< Android 8）：`mipmap-anydpi-v26/` 只在 v26+ 生效；旧系统回退到打包的彩色 PNG（5 密度方形 + 圆形），
  **静态资源与 APK 打包验证 PASS**（`aapt2_icon_resources_excerpt.txt` 可见每资源 5 个 PNG + anydpi-v26 XML）。
  无 API 24/25 实机 → **低版本真机运行 NOT TESTED**。
- 遮罩/裁切：One UI Home 使用 squircle 遮罩；裁剪特写显示沙发完整（约 6–8 原图像素边距），无缺口/裁断 → **PASS**。
  其它遮罩形状（圆/圆角/水滴）本机无切换入口 → **NOT TESTED**；由 66dp 安全圆约束（maxR 31.5dp）+ 单测保证。
- 应用启动冒烟：安装后 `am start com.m3catvod/.MainActivity` → 顶层 Activity = `com.m3catvod/.MainActivity`，pid 8107。

## H. 构建、安装及截图证据 — PASS

- 构建命令：`flutter build apk --release --build-number 2486 --dart-define=MAZHA_HLS_PROBE=true --no-pub`
  （Flutter `D:\dev\flutter\bin\flutter.bat`），成功输出 `build\app\outputs\flutter-apk\app-release.apk`。
- APK：**40,780,592 字节**，SHA-256 **`F17B76676F0A6B7DF8BC19918E1A13F34699C87B5F1F2F03411A6D893DF32F03`**，
  构建时间 2026-12-21 08:35:41；`versionCode 2486 / versionName 0.1.0 / minSdk 24 / targetSdk 37`。
- 安装：`adb install -r` → `Success`；`dumpsys package com.m3catvod` → `versionCode=2486`。
- APK 内检查（aapt2 37.0.0，证据见 `docs/evidence/adaptive_icon_r1/aapt2_*.txt`）：
  - `dump badging`：`application-icon-160/240/320/480/640` → `res/BW.xml`；`application: icon='res/BW.xml'`。
  - manifest：`android:icon=@0x7f0e0000`、`android:roundIcon=@0x7f0e0001`。
  - `res/BW.xml`：`adaptive-icon` 含 background `@0x7f060063`、foreground `@0x7f080089`、monochrome `@0x7f08008a`。
  - 资源表：`mipmap/ic_launcher`、`mipmap/ic_launcher_round` 各含 mdpi/hdpi/xhdpi/xxhdpi/xxxhdpi PNG + anydpi-v26 XML。
- 资源守卫测试：`flutter test --no-pub test/r1_adaptive_icon_test.dart` → **+5 All tests passed**。
- 全量测试：`flutter test --no-pub` → **+2663 ~9 -29**（29 条失败全部为既有 `quickjs_c_bridge.dll` 缺失用例，R4.3 基线为 +2658 ~9 -29，差 +5 即本次新增守卫）。
- 静态分析：`flutter analyze --no-pub lib test/r1_adaptive_icon_test.dart` → **0 error**（397 issues = 97 warning + 300 info，均为既有项，与 R4.3 基线一致；新测试 0 issue）。
- 证据目录：`docs/evidence/adaptive_icon_r1/`（26 文件，含 `device_acceptance.txt`、`sha256_index.txt`）；
  截图均为真机 1856×2160 原始 `screencap`（状态栏时间 08:37–08:48），裁剪特写由原图等比放大 2×。

## I. Git 提交及远端同步状态 — PASS

- 基线：`HEAD = origin/main = 300f74243b7521b25c2aa9a3ab9a116b38daacb1`；提交前 `aheadBehind 0 0`。
- 显式 add 提交（未使用 `git add -A` / `git add .`，未触碰 P9/并发 WIP）：
  1. **`0c4ed7d` feat(android): adaptive icon with weekend mono vector + manifest refs**
     — AndroidManifest.xml、values/ic_launcher_background.xml、drawable/ic_launcher_foreground.xml、
     drawable/ic_launcher_monochrome.xml、mipmap-anydpi-v26/ic_launcher.xml、mipmap-anydpi-v26/ic_launcher_round.xml、
     mipmap-*/ic_launcher.png（5 改）、mipmap-*/ic_launcher_round.png（5 新），共 16 文件；
  2. **`89de2f8` test(icon): R1 adaptive/themed icon resource guards**
     — `test/r1_adaptive_icon_test.dart`（+205 行，5 组守卫全部通过）；
  3. **`5effe52` docs(icon): R1 report + device acceptance evidence**
     — `docs/MAZHA_ADAPTIVE_ICON_R1.md` + `docs/evidence/adaptive_icon_r1/`（27 文件）；
  4. 本次回填提交：`docs(icon): R1 推送记录回填`（本文）。
- 提交后 P9 核对：`files=27 same=24 diff=3`（差异仍为 MainActivity.kt / ref_player_stage.dart / player_stage.dart 的既有 P9 WIP），
  `worktreeStatusLines=23`、`aheadBehind 0 3`、`head=5effe52e997886c2d50a242e9d0c905683eb5c23`。
- 远端：`origin = https://github.com/zuopie2024/MAZHA.git`，`main`，不 force、不覆盖历史。
- 推送结果与三方核对记录见最终交付回复（`git push origin main` 后核对 `HEAD = origin/main = git ls-remote origin refs/heads/main`）。

## J. 遗留问题

- API 24–25 真机回退表现未实机验证（PNG 资源与 v26 隔离已静态验证）。
- 非 squircle 遮罩形状（圆/圆角/水滴）无设备入口实测；以 66dp 安全圆 + 单测约束保证。
- `ic_launcher_foreground.xml`（彩色前景）可进一步改为渐变品牌底或多层；本次按已确定设计保持 #007AFF 纯底。
- 真机验收过程中改动了设备壁纸（深→浅）与调色板（青）且保留"主题图标 ON"；未恢复原壁纸。
- 图标源脚本位于工作区外 `C:\pt\icon_r1\`（`extract_glyph.py` / `compute_fit.py` / `gen_assets.py`；v2 新增 `gen_crop_assets.py`），未入库；矢量 path 已固化在 `ic_launcher_*.xml` / `crop_21_9_24.xml` 中。

---

## K. R1 v2 变更记录（crop_21_9）— PASS

用户指定字形：Google Material Symbols **Rounded** `crop_21_9`，**FILL=1 / wght=700 / GRAD=200 / opsz=24**
（Google Fonts 链接参数 `icon.style=Rounded&selected=Material+Symbols+Rounded:crop_21_9:FILL@1;wght@700;GRAD@200;opsz@24`）。

- 字形来源与归一化（`C:\pt\icon_r1\gen_crop_assets.py`，fontTools instancer，实例参数同上）：
  `crop_21_9` 实例 bounds = (34, 234, 926, 726)，尺寸 892×492 font units，advance 960，最大径向 465.5795；
  `scale = (33 − 1.5) / 465.5795 = 0.06765762…` → 字形 60.35dp × 33.29dp，居中于 108×108 画布 (54,54)，
  最大墨迹半径 **31.5dp ≤ 33dp** 安全圆；pathData 759 字符，起点 `M 33.03 70.64`，全绝对命令。
- 资源变更：
  - 新增 `android/app/src/main/res/drawable/crop_21_9_24.xml`（108dp / viewport 108，单 `<path android:fillColor="#FFFFFFFF">`，透明底，无 bitmap/渐变）；
  - 删除 `drawable/ic_launcher_foreground.xml`、`drawable/ic_launcher_monochrome.xml`（v1 weekend 字形）；
  - `mipmap-anydpi-v26/ic_launcher.xml` 与 `ic_launcher_round.xml`：`<background @color/ic_launcher_background>`（#FF007AFF 不变）、
    `<foreground @drawable/crop_21_9_24>`、`<monochrome @drawable/crop_21_9_24>`（同一矢量同时作彩色前景与主题单色层，
    对应 "android:src=@drawable/crop_21_9_24" 的资源名要求；启动图标在 Android 上是 adaptive-icon，不用 ImageView）；
  - legacy PNG（`mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` 与 `ic_launcher_round.png`，48/72/96/144/192 px）
    以 Edge 无头渲染新字形 1024px → PIL LANCZOS 重生成（squircle `rx=24/108` 与圆形）。
- 守卫测试（`test/r1_adaptive_icon_test.dart`，5 条全过）：adaptive XML 期望 foreground/monochrome = `@drawable/crop_21_9_24`；
  矢量测试改读 `crop_21_9_24.xml`（断言旧两文件不存在、单 path 白色、108dp、无 bitmap/渐变/@color、path 起点 `M 33.03 70.64`、
  无小写命令、maxR ≤33 且 >29、包围盒中心 (54,54)±0.75）。`flutter analyze --no-pub test/r1_adaptive_icon_test.dart` → No issues found。
- 构建：`flutter build apk --release --build-number 2487 --dart-define=MAZHA_HLS_PROBE=true --no-pub` → 成功（Gradle 304.1 s）；
  APK **40,766,440 字节**，SHA-256 **`108DD8E86DE053E51F9E7B8E85F24E6DD3990B5C1737B3913ED630AF259409E6`**，
  构建 2026-12-21 09:19:18；`versionCode 2487 / versionName 0.1.0 / minSdk 24 / targetSdk 37`。
- APK 结构（aapt2 37.0.0，证据 `v2_aapt2_*.txt`）：badging `application-icon-640:'res/BW.xml'`；
  xmltree `res/BW.xml`：background `@0x7f060063`、foreground `@0x7f08007b`、monochrome `@0x7f08007b`（两者同资源）；
  资源表含 `drawable/crop_21_9_24` 与两个 mipmap 的 5 密度 PNG + anydpi-v26。
- 安装：`adb install -r` → Success；`dumpsys package com.m3catvod` → `versionCode=2487`。
- 真机（Fold6 RFCX61NMQQM / SM-W9025，Android 15 API 35，1856×2160，420dpi）：
  1. 调色板页“将调色板应用至应用程序图标” OFF → 应用 → 图标底色采样 **(0,122,255) = #007AFF**，白 crop_21_9 横条完整无裁切
     → `v2_launcher_color_crop.png` / `v2_launcher_color_full.png`；
  2. 重新 ON → 应用 → 主题图标底色 **(68,156,173)** 青、白 crop_21_9 横条（One UI squircle 遮罩，无裁断）
     → `v2_launcher_themed_crop.png` / `v2_launcher_themed_full.png`；
  3. 调色板开关 dump 见 `v2_ui_palette_themed_on.xml`（两 Switch 均 checked=true）。
- 证据：`docs/evidence/adaptive_icon_r1/` 新增 10 个 `v2_*` 文件（2 张 432px 设计预览、4 张真机截图（2 全屏 + 2 裁剪）、
  1 个 UI dump、3 个 aapt2 摘录）；`device_acceptance.txt` 追加 v2 段；`sha256_index.txt` 重新生成（35 条文件散列）。
- v2 提交（显式 add，不触碰 P9/并发 WIP）：
  1. `4a97f20` `feat(android): launcher icon glyph crop_21_9 (Material Symbols Rounded)` — 资源 15 文件（1 新 + 2 删 + 2 XML 改 + 10 PNG 改）；
  2. `8a20bc0` `test(icon): guard crop_21_9_24 adaptive icon vector and cleanup` — `test/r1_adaptive_icon_test.dart`；
  3. 本文档 + 证据提交见 §L。
- v2 限制：已真机验证的只有当前主题（青、ON）与普通色（#007AFF、OFF）两种状态；其它调色板/壁纸组合沿用 v1 机制（同一 monochrome 层）不再重测；API 24/25 仍无实机。

---

## L. v2 推送与三方核对 — PASS

- v2 提交清单（推送前完整清单）：
  1. `4a97f20` feat(android): launcher icon glyph crop_21_9 (Material Symbols Rounded) — 图标资源 15 文件；
  2. `8a20bc0` test(icon): guard crop_21_9_24 adaptive icon vector and cleanup — 守卫测试 1 文件；
  3. `0771b06` docs(icon): R1 v2 crop_21_9 report, evidence and acceptance — 报告 + 证据 13 文件。
- `git push origin main` → `4e35775..0771b06  main -> main`（https://github.com/zuopie2024/MAZHA.git，main，不 force）。
- 推送后三方核对：
  - `git rev-parse HEAD` = `0771b06e5ae575d2bfd9d8491a23e28dbc56557b`
  - `git rev-parse origin/main` = `0771b06e5ae575d2bfd9d8491a23e28dbc56557b`
  - `git ls-remote origin refs/heads/main` = `0771b06e5ae575d2bfd9d8491a23e28dbc56557b`
  - `git rev-list --left-right --count HEAD...origin/main` = `0 0`（aheadBehind）。
- P9 核对（提交与推送后）：`verify_p9` → `files=27 same=24 diff=3`（差异仍为 MainActivity.kt /
  ref_player_stage.dart / player_stage.dart 的既有 P9 WIP）、`worktreeStatusLines=23`、`aheadBehind=0 0`、head=0771b06…。
- 本回填提交（§L）之后的最终 HEAD 以交付回复记录为准；全量测试与 analyze 沿用 §H（v2 仅改资源/测试，未触 lib/）。
