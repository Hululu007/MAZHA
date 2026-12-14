import 'package:material_ui/material_ui.dart' show Color, ColorScheme;

/// P5-4-R3 播放器 HUD 的**唯一尺寸/材质来源**。
///
/// 与 P5-4 / P5-4-R1 / P5-4-R2 的差别（用户 2026-12-14 判定）：
/// - 不再有「花瓣形 / Clover / Cookie」这类自创造型；
/// - 不再有 R2 的 Cinema Glass 四类按钮与独立材质表；
/// - 形态一律取 M3 Expressive：横向椭圆（返回）、相连控制组、胶囊、圆角容器；
/// - 材质一律取**全局**液态玻璃设置（`LiquidGlassScope`），这里只给「无玻璃时」的
///   M3 实色回退（`surfaceContainer*` 系列），不另立一套玻璃色板。
abstract final class PlayerHudTokens {
  // ── 基础间距 ────────────────────────────────────────────────
  static const double edge = 12;
  static const double gapXs = 4;
  static const double gapSm = 8;
  static const double gapMd = 12;
  static const double gapLg = 16;

  // ── 尺寸（dp） ──────────────────────────────────────────────
  /// 热区下限：任何可见控件都必须能点到 48×48。
  static const double minTapTarget = 48;

  /// 左上返回：横向椭圆（stadium），高 44、宽随内容（图标 22 + 内边距 15×2）。
  static const double backHeight = 44;
  static const double backPadH = 15;
  static const double backIcon = 22;
  static double get backRadius => backHeight / 2;

  /// 右上 Floating Toolbar：三段相连，整体一个胶囊；每段 48×48 热区。
  static const double toolbarHeight = 48;
  static const double toolbarSegment = 48;
  static const double toolbarIcon = 22;
  static const double toolbarSeam = 2;
  static double get toolbarRadius => toolbarHeight / 2;

  /// 中央相连播放控制组：高 56，中央段明显更宽（主操作）。
  static const double groupHeight = 56;
  static const double groupHeroFlex = 1;
  static const double groupSideFlex = 1;
  static const int groupHeroFlexInt = 3;
  static const int groupSideFlexInt = 2;
  static const double groupIcon = 24;
  static const double groupHeroIcon = 30;
  static const double groupSeam = 2;
  static double get groupRadius => groupHeight / 2;

  /// 左下锁定胶囊：高 40，最小宽 64（图标 + 文字语义靠 Semantics，不排字）。
  static const double lockHeight = 40;
  static const double lockMinWidth = 64;
  static const double lockIcon = 20;
  static double get lockRadius => lockHeight / 2;

  /// 右下画面比例：纯图标，视觉 44 圆形，热区 48。
  static const double aspectSize = 44;
  static const double aspectIcon = 22;

  // ── 进度条（M3 Expressive 粗线性） ───────────────────────────
  static const double progressIdleHeight = 6;
  static const double progressActiveHeight = 8;
  static const double progressThumb = 10;
  static const double progressHitHeight = minTapTarget;
  static const double progressCanvas = 12;

  // ── 字号 ────────────────────────────────────────────────────
  static const double timeFontSize = 12;
  static const double timeFontSizeActive = 13;
  static const double hintFontSize = 12;

  // ── 叠在视频上的文字（锁定提示 / 缓冲提示）：只在有 scrim 的 HUD 上使用 ──
  static const Color overlayForeground = Color(0xFFF5F5F5);
  static const Color overlayForegroundMuted = Color(0xB3FFFFFF);

  // ── 无玻璃时的 M3 实色回退（有玻璃时这些不参与绘制） ─────────
  static Color containerFill(ColorScheme scheme) =>
      scheme.surfaceContainerHigh.withValues(alpha: 0.92);
  static Color barFill(ColorScheme scheme) =>
      scheme.surfaceContainer.withValues(alpha: 0.86);
  static Color foreground(ColorScheme scheme) => scheme.onSurface;
  static Color foregroundMuted(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.72);
  static Color track(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.22);
  static Color buffered(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.42);
}
