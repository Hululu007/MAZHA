import 'package:material_ui/material_ui.dart' show Color, ColorScheme;

/// P5-4-R4/R6/R7 播放器 HUD 的**唯一尺寸/材质来源**。
///
/// R4：M3 Expressive 粗型进度条、四段 Toolbar、亮度/音量竖向 Slider、选集胶囊。
///
/// R6：Connected control group（外轮廓 pill、内部 `innerRadius` 小圆角）、
/// 进度条纯色化（删除渐变）+ Stops 接口、亮度/音量 Slider 改 Inset icon / Vertical / Size L。
///
/// R7（本轮）：
/// - 进度条换 M3 Ticked Progress Bar：20dp 粗轨、已播/未播分段 + 手柄间隙、
///   竖向圆角手柄（4→5dp 宽、上下各超出 3→5dp）、Stops 圆点、拖动时间气泡；
/// - 亮度/音量 Slider 换 M3 Vertical Gapped：56×196、上下分体轨道（gap 6、内端小圆角 6）、
///   横向手柄条（宽 0.40→0.52 × 控件宽、高 4→5）、底部 inset icon（20dp 图标 / 40dp well）、
///   顶部百分比气泡（仅拖动显示）、越界过冲上限 10dp；
/// - 颜色一律由**全局** `ColorScheme` 派发，不硬编码颜色值。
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

  /// R6：Connected button group 的**内部连接边界**圆角（各分段靠它拼成连续组）。
  static const double toolbarInnerRadius = 8;

  /// 中央相连播放控制组：高 56，中央段更宽（主操作）。
  static const double groupHeight = 56;
  static const int groupHeroFlexInt = 3;
  static const int groupSideFlexInt = 2;
  static const double groupIcon = 24;
  static const double groupHeroIcon = 30;
  static const double groupSeam = 2;
  static double get groupRadius => groupHeight / 2;

  /// R6：播放控制组的内部连接边界圆角。
  static const double groupInnerRadius = 8;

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

  // ── 进度条（M3 Ticked Progress Bar，R7） ────────────────────
  /// 粗型圆角轨道高度。
  static const double progressTrackHeight = 20;

  /// 已播左端 / 未播右端的大圆角半径（= 轨道半高）。
  static double get progressEndRadius => progressTrackHeight / 2;

  /// 分段内端（靠手柄一侧）的小圆角。
  static const double progressInnerRadius = 6;

  /// 竖向圆角手柄宽：静止 4、拖动 5。
  static const double progressHandleWidth = 4;
  static const double progressHandleWidthGrabbed = 5;

  /// 手柄上下各超出轨道：静止 3（总高 h+6）、拖动 5（总高 h+10）。
  static const double progressHandleOverhang = 3;
  static const double progressHandleOverhangGrabbed = 5;

  /// 分段与手柄之间的间隙：静止 6、拖动 2。
  static const double progressGap = 6;
  static const double progressGapGrabbed = 2;

  /// Stops 圆点半径、距分段端部的内缩、靠大圆角端的隔离比例。
  static const double progressStopRadius = 2.2;
  static const double progressStopInset = 6;
  static const double progressStopEdgeRatio = 0.45;

  /// 命中区 ≥48；画布 = 气泡 30 + 间隙 6 + 轨道 20。
  static const double progressHitHeight = 56;
  static const double progressCanvas = 56;

  /// 拖动时间气泡。
  static const double progressBubbleHeight = 30;
  static const double progressBubbleRadius = 12;
  static const double progressBubblePadH = 8;
  static const double progressBubbleGap = 6;
  static const double progressBubbleFontSize = 12;

  // ── 亮度 / 音量竖向 Slider（M3 Vertical Gapped，R7） ───────
  static const double levelWidth = 56;
  static const double levelSliderHeight = 196;
  static const double levelTrackWidth = 16;

  /// 分体轨道在手指位置上下留出的间隙（总间隙）。
  static const double levelTrackGap = 6;

  /// 分体内端小圆角（外端为轨道半高圆角）。
  static const double levelInnerRadius = 6;

  /// 横向手柄条宽度占控件宽的比例：静止 0.40、拖动 0.52。
  static const double levelHandleWidthFactor = 0.40;
  static const double levelHandleWidthFactorDragging = 0.52;

  /// 横向手柄条高度：静止 4、拖动 5。
  static const double levelHandleHeight = 4;
  static const double levelHandleHeightDragging = 5;

  static const double levelInsetIcon = 20;
  static const double levelInsetWell = 40;

  /// 底部 inset icon well 距滑块底边的留白（dp）。
  static const double levelInsetPad = 8;

  static const double levelValueFontSize = 12;

  /// 轨道顶 / 底与控件边界/底部 well 的距离。
  static const double levelTrackTop = 40;
  static const double levelTrackBottomGap = 8;

  /// 顶部百分比气泡。
  static const double levelBubbleHeight = 26;
  static const double levelBubbleRadius = 10;
  static const double levelBubblePadH = 8;

  /// 越界过冲位移上限（dp）。
  static const double levelOverscrollMax = 10;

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

  /// Stops 圆点色（未播段，低干扰）。
  static Color stopMark(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.55);

  /// Stops 圆点色（已播段：落在 primary 上，用 onPrimary 的 75% 保持对比）。
  static Color stopMarkPlayed(ColorScheme scheme) =>
      scheme.onPrimary.withValues(alpha: 0.75);

  /// 拖动时间气泡（M3 inverse 表面，随动态主题）。
  static Color bubbleFill(ColorScheme scheme) => scheme.inverseSurface;
  static Color bubbleForeground(ColorScheme scheme) => scheme.onInverseSurface;

  /// R6：中央控制组左右段的次级容器。
  ///
  /// 玻璃关：M3 深灰次级容器（`surfaceContainerHighest`）；
  /// 玻璃开：透明——不得用实色盖住整组玻璃表面。
  static Color groupSideFill(ColorScheme scheme, {required bool glass}) =>
      glass ? const Color(0x00000000) : scheme.surfaceContainerHighest;

  /// R6：进度条已播放段的**单一纯色**（不再有渐变端色）。
  static Color played(ColorScheme scheme) => scheme.primary;
}
