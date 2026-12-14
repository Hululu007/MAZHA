import 'package:material_ui/material_ui.dart' show Color, ColorScheme;

/// P5-4-R4 播放器 HUD 的**唯一尺寸/材质来源**。
///
/// R4 相对 R3 的变化：
/// - 进度条按 M3 Expressive 粗型 Slider 重新定尺寸（轨道 8/10dp、手柄 14dp）；
/// - 右下角新增「选集」胶囊，画面比例上移到右上 Toolbar（四段）；
/// - 新增亮度/音量竖向 Slider 的尺寸；
/// - 颜色一律由**全局** `ColorScheme` 派发（不再从媒体调色板取控件强调色），
///   保证 HUD 与各面板共用同一套动态取色。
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

  /// 左上返回：横向椭圆（stadium），高 44、宽随内容。
  static const double backHeight = 44;
  static const double backPadH = 15;
  static const double backIcon = 22;
  static double get backRadius => backHeight / 2;

  /// 右上 Floating Toolbar：四段相连（字幕 / 音轨 / 比例 / 更多），每段 48×48 热区。
  static const double toolbarHeight = 48;
  static const double toolbarSegment = 48;
  static const double toolbarIcon = 22;
  static const double toolbarSeam = 2;
  static double get toolbarRadius => toolbarHeight / 2;

  /// 中央相连播放控制组：高 56，中央段更宽（主操作）。
  static const double groupHeight = 56;
  static const int groupHeroFlexInt = 3;
  static const int groupSideFlexInt = 2;
  static const double groupIcon = 24;
  static const double groupHeroIcon = 30;
  static const double groupSeam = 2;
  static double get groupRadius => groupHeight / 2;

  /// 左下锁定胶囊 / 右下选集胶囊：同族形态（横向椭圆胶囊），高 40。
  static const double capsuleHeight = 40;
  static const double capsuleMinWidth = 64;
  static const double capsuleIcon = 20;
  static const double capsuleLabelFontSize = 13;
  static const double capsulePadH = 14;
  static const double capsuleTextGap = 6;
  static double get capsuleRadius => capsuleHeight / 2;

  /// 画面比例（Toolbar 内图标用，点击不弹面板）。
  static const double aspectIcon = 22;

  // ── 进度条（M3 Expressive 粗型 Slider） ─────────────────────
  static const double progressIdleHeight = 8;
  static const double progressActiveHeight = 10;
  static const double progressThumb = 14;
  static const double progressThumbActive = 18;
  static const double progressHitHeight = minTapTarget;
  static const double progressCanvas = 20;

  // ── 亮度 / 音量竖向 Slider ─────────────────────────────────
  static const double levelWidth = 64;
  static const double levelSliderHeight = 168;
  static const double levelTrackWidth = 8;
  static const double levelTrackActive = 10;
  static const double levelThumb = 20;
  static const double levelValueFontSize = 13;

  // ── 字号 ────────────────────────────────────────────────────
  static const double timeFontSize = 12;
  static const double timeFontSizeActive = 13;
  static const double hintFontSize = 12;

  // ── 叠在视频上的文字（锁定提示 / 缓冲提示）：只在有 scrim 的 HUD 上使用 ──
  static const Color overlayForeground = Color(0xFFF5F5F5);
  static const Color overlayForegroundMuted = Color(0xB3FFFFFF);

  // ── 颜色一律来自全局 ColorScheme（全局动态取色） ─────────────
  static Color accent(ColorScheme scheme) => scheme.primary;
  static Color onAccent(ColorScheme scheme) => scheme.onPrimary;

  /// 无玻璃时的 M3 实色回退（有玻璃时这些不参与绘制）。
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
