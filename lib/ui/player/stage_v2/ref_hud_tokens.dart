import 'package:material_ui/material_ui.dart' show Color;

import 'package:m3_catvod/ui/expressive/expressive_geometry_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';

/// 播放器 HUD 的**唯一 Token 出口**（P5-4 §2）。
///
/// 规则：
/// * 这里只做 `ExpressiveTokens` / `ExpressivePressGeometry` 的**具名别名**，
///   不引入新的形状语汇，也不产生与设计系统无关的裸值；
/// * HUD 代码里不得再出现 `0x33FFFFFF`、`height: 28`、`size: 52` 这类魔法数
///   （`test/p5_4_hud_test.dart` 有源码守卫）；
/// * 视觉尺寸与命中尺寸分开：[minHit] 恒为 48dp，视觉尺寸可以更小。
abstract final class PlayerHudTokens {
  // ── 形状 ────────────────────────────────────────────────────────────────
  /// 主操作键（播放）：播放态是正圆。
  static const double primaryRestCorner = ExpressiveTokens.cornerFull;

  /// 主操作键暂停态：收窄的超椭圆（BunPod `pausedRadius = round * 0.42` 的等价档位）。
  static const double primaryPausedCorner = ExpressiveTokens.cornerMd;

  /// 辅助键（±10）静止为圆、按压收角。
  static const double assistRestCorner = ExpressiveTokens.cornerFull;

  /// 工具键（顶栏 / 底部）静止为圆。
  static const double toolRestCorner = ExpressiveTokens.cornerFull;

  /// 画面比例胶囊：承载文字，保留小圆角（本阶段唯一「非圆」例外，已登记）。
  static const double pillCorner = ExpressiveTokens.cornerSm;

  /// 按下到位后的圆角（轻档：小控件收缩更克制）。
  static double pressedCornerOf(double rest) =>
      ExpressivePressGeometry.pressedFrom(rest, level: ExpressivePressLevel.light);

  // ── 尺寸（视觉 / 图标 / 命中） ───────────────────────────────────────────
  static const double minHit = ExpressiveTokens.minTapTarget; // 48

  static const double primaryVisualSize = 52;
  static const double primaryIconSize = 36;

  static const double assistVisualSize = 44;
  static const double assistIconSize = 24;

  static const double toolVisualSize = 40;
  static const double toolVisualSizeRegular = 48;
  static const double toolIconSize = 22;

  /// 画面比例胶囊的高度与水平内边距。
  static const double pillHeight = 28;
  static const double pillPaddingH = 10;

  // 时间文字
  static const double timeFontSize = 11;
  static const double timeFontSizeActive = 12;

  // ── 进度条 ──────────────────────────────────────────────────────────────
  /// 命中高度（P5-4 由 28 提到 48，视觉高度不变）。
  static const double progressHitHeight = ExpressiveTokens.minTapTarget;

  /// 画布高度：容纳抓取态 6dp 轨道 + 拇指，不参与命中。
  static const double progressCanvasHeight = 14;
  static const double progressTrackHeight = 3;
  static const double progressGrabTrackHeight = 6;
  static const double progressThumbRadius = 6;

  /// 抓取态拇指外圈（暗描边）与内点半径。
  static const double progressThumbHaloExtra = 2;
  static const double progressThumbInnerInset = 3;

  // ── 颜色 ────────────────────────────────────────────────────────────────
  /// 常驻图标与文字。
  static const Color hudForeground = Color(0xF2FFFFFF);

  /// 次要文字（剩余时间、锁定提示、缓冲提示）。
  static const Color hudForegroundMuted = Color(0xB3FFFFFF);

  /// 主操作键表面。
  static const Color primarySurface = Color(0x33FFFFFF);

  /// 辅助键表面（弱于主键）。
  static const Color assistSurface = Color(0x24FFFFFF);

  /// 工具键表面（最弱）。
  static const Color toolSurface = Color(0x1AFFFFFF);

  /// 画面比例胶囊表面。
  static const Color pillSurface = Color(0x33FFFFFF);

  // 进度三段
  static const Color progressTrack = Color(0x38FFFFFF);
  static const Color progressBuffered = Color(0x5CFFFFFF);
  static const Color progressThumbHalo = Color(0x66000000);

  // ── 间距 ────────────────────────────────────────────────────────────────
  /// 中央 transport 三个控件之间的间距。
  static const double transportGap = 34;

  /// 进度行左右与时间文字的间距。
  static const double progressRowGap = 10;

  // ── 动效 ────────────────────────────────────────────────────────────────
  /// 缓冲态交叉淡入（与 BunPod play_button 的 200ms 一致）。
  static const Duration loadingFade = Duration(milliseconds: 200);
}
