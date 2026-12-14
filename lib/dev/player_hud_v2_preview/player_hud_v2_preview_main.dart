// MAZHA P5-4-R2 —— 播放器 HUD 视觉方案预览（独立开发入口，不参与正式包路由）。
//
// 运行：flutter run -t lib/dev/player_hud_v2_preview/player_hud_v2_preview_main.dart
// 构建：flutter build apk --release -t lib/dev/player_hud_v2_preview/player_hud_v2_preview_main.dart
//
// 这里**不是**设计稿，也不是代码截图：它就是 P5-4-R2 规范里的组件在真实 Flutter
// 渲染管线里跑出来的样子（真实字号、真实描边、真实模糊、真实图标字形），
// 用来在动正式 HUD 之前先看效果、先评审。
//
// 五页：
//   1 中央控制簇（暗场播放 / 暗场暂停 / 亮场播放）
//   2 顶部工具区（暗场 / 亮场）+ 状态胶囊
//   3 底部工具区 + 进度条三态（静止 / 缓冲 / 拖动）
//   4 状态矩阵（主 / 辅 / 工具 × 默认 / 按压 / 激活 / 禁用）
//   5 玻璃材质方案对比（模糊 on/off）+ 图标尺寸阶梯
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:m3_catvod/ui/player/stage_v2/ref_glyph.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const _PreviewApp());
}

// ─────────────────────────────────────────────────────────────────────────────
// R2 Token（预览版；评审通过后原样落到 lib/ui/player/stage_v2/ref_hud_tokens.dart）
// ─────────────────────────────────────────────────────────────────────────────
abstract final class HudV2Tokens {
  // 尺寸
  static const double minHit = 48;
  static const double primarySize = 64;
  static const double primaryCorner = 21;
  static const double primaryIcon = 30;
  static const double assistSize = 52;
  static const double assistIcon = 23;
  static const double toolSize = 44;
  static const double toolIcon = 22;
  static const double closeIcon = 23;
  static const double aspectIcon = 21;
  static const double gearIcon = 22;
  static const double clusterGap = 16;

  static const double pillHeight = 36;
  static const double pillPadH = 12;
  static const double pillFont = 12.5;
  static const double pillCorner = pillHeight / 2;

  // 玻璃材质：**深色玻璃**（黑底提透明度）而不是白色蒙层。
  // 白色蒙层在亮画面（白墙/雪景）上会把白图标洗掉 —— 真机 R1 就栽在这里。
  // 黑底 + 白色 sheen + 细描边，亮暗两场都能活。
  static const Color primaryBase = Color(0x7A000000); // 48% 黑
  static const Color primaryBasePressed = Color(0x87000000);
  static const Color primarySheen = Color(0x1FFFFFFF); // 12% 白（左上高光）
  static const Color primarySheenPressed = Color(0x29FFFFFF);

  static const Color assistBase = Color(0x70000000); // 44%
  static const Color assistBasePressed = Color(0x7D000000);
  static const Color assistSheen = Color(0x17FFFFFF); // 9%
  static const Color assistSheenPressed = Color(0x1FFFFFFF);

  static const Color toolBase = Color(0x66000000); // 40%
  static const Color toolBasePressed = Color(0x73000000);
  static const Color toolSheen = Color(0x14FFFFFF); // 8%
  static const Color toolSheenPressed = Color(0x1CFFFFFF);

  static const Color pillBase = Color(0x66000000);
  static const Color pillSheen = Color(0x14FFFFFF);

  static const Color primaryBorder = Color(0x4DFFFFFF); // 30%
  static const Color assistBorder = Color(0x3DFFFFFF); // 24%
  static const Color toolBorder = Color(0x33FFFFFF); // 20%
  static const Color pillBorder = Color(0x2EFFFFFF);

  /// 明亮画面上的暗底：极淡一层，保证白图标不“化”进画面。
  static const Color underlay = Color(0x33000000); // 20% 黑

  static const double blurSigma = 10;
  static const double pressScale = 0.95;

  // 前景
  static const Color foreground = Color(0xF2FFFFFF);
  static const Color foregroundMuted = Color(0xB3000000); // 未用（占位，避免误用）
  static const Color muted = Color(0xE6FFFFFF); // 剩余时间

  // 进度
  static const double trackHeight = 3;
  static const double dragTrackHeight = 5;
  static const double handleRadius = 6;
  static const Color track = Color(0x38FFFFFF);
  static const Color buffered = Color(0x5CFFFFFF);
  static const Color handleHalo = Color(0x66000000);
  static const double timeFont = 12.5;
  static const double rowGap = 10;

  // 强调色（MAZHA 默认；预览里同时展示“有 Logo 色”的一档）
  static const Color defaultAccent = Color(0xFFE2564B);
  static const Color logoAccent = Color(0xFFE9A24B);
}

// ─────────────────────────────────────────────────────────────────────────────
// 玻璃底座
// ─────────────────────────────────────────────────────────────────────────────
class HudV2Glass extends StatelessWidget {
  const HudV2Glass({
    super.key,
    required this.size,
    required this.corner,
    required this.base,
    required this.sheen,
    required this.borderColor,
    required this.borderWidth,
    required this.child,
    this.blur = true,
    this.pressed = false,
  });

  final Size size;
  final double corner;
  final Color base;
  final Color sheen;
  final Color borderColor;
  final double borderWidth;
  final Widget child;
  final bool blur;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = BorderRadius.circular(corner);
    Widget surface = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(color: base),
        // 左上到右下的白色 sheen：玻璃的“厚度感”来自这条高光，不是投影。
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[sheen, sheen.withValues(alpha: sheen.a * 0.25)],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: borderColor, width: borderWidth),
          ),
        ),
        Center(child: child),
      ],
    );
    surface = SizedBox(width: size.width, height: size.height, child: surface);
    surface = ClipRRect(
      borderRadius: radius,
      child: blur
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: HudV2Tokens.blurSigma,
                sigmaY: HudV2Tokens.blurSigma,
              ),
              child: surface,
            )
          : surface,
    );
    return AnimatedScale(
      scale: pressed ? HudV2Tokens.pressScale : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      child: surface,
    );
  }
}

Widget _icon(RefGlyph glyph, double size, {bool filled = false}) =>
    RefGlyphIcon(glyph, size: size, filled: filled);

/// A 类：中央主操作按钮（柔和圆角矩形 64 / r21 / 图标 30）。
class HudV2Primary extends StatelessWidget {
  const HudV2Primary({super.key, required this.playing, this.pressed = false, this.buffering = false});

  final bool playing;
  final bool pressed;
  final bool buffering;

  @override
  Widget build(BuildContext context) {
    return HudV2Glass(
      size: const Size(HudV2Tokens.primarySize, HudV2Tokens.primarySize),
      corner: HudV2Tokens.primaryCorner,
      base: pressed ? HudV2Tokens.primaryBasePressed : HudV2Tokens.primaryBase,
      sheen: pressed ? HudV2Tokens.primarySheenPressed : HudV2Tokens.primarySheen,
      borderColor: HudV2Tokens.primaryBorder,
      borderWidth: 1.2,
      pressed: pressed,
      child: buffering
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: HudV2Tokens.foreground),
            )
          : AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (Widget child, Animation<double> a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: Tween<double>(begin: 0.9, end: 1).animate(a), child: child),
              ),
              child: _icon(
                playing ? RefGlyph.pause : RefGlyph.play,
                HudV2Tokens.primaryIcon,
                filled: !playing,
              ),
            ),
    );
  }
}

/// B 类：中央辅助按钮（正圆 52 / 图标 23）。
class HudV2Assist extends StatelessWidget {
  const HudV2Assist({super.key, required this.glyph, this.pressed = false, this.label = ''});

  final RefGlyph glyph;
  final bool pressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: HudV2Glass(
        size: const Size(HudV2Tokens.assistSize, HudV2Tokens.assistSize),
        corner: HudV2Tokens.assistSize / 2,
        base: pressed ? HudV2Tokens.assistBasePressed : HudV2Tokens.assistBase,
        sheen: pressed ? HudV2Tokens.assistSheenPressed : HudV2Tokens.assistSheen,
        borderColor: HudV2Tokens.assistBorder,
        borderWidth: 1,
        pressed: pressed,
        child: _icon(glyph, HudV2Tokens.assistIcon),
      ),
    );
  }
}

/// C 类：顶部 / 底部工具按钮（正圆 44，图标按项 21~23）。
class HudV2Tool extends StatelessWidget {
  const HudV2Tool({
    super.key,
    required this.glyph,
    this.iconSize = HudV2Tokens.toolIcon,
    this.selected = false,
    this.pressed = false,
    this.disabled = false,
    this.accent,
    this.label = '',
    this.blur = true,
  });

  final RefGlyph glyph;
  final double iconSize;
  final bool selected;
  final bool pressed;
  final bool disabled;
  final Color? accent;
  final String label;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final Color fg = disabled
        ? HudV2Tokens.foreground.withValues(alpha: 0.38)
        : (selected ? (accent ?? HudV2Tokens.defaultAccent) : HudV2Tokens.foreground);
    return Semantics(
      label: label,
      button: true,
      enabled: !disabled,
      selected: selected,
      child: HudV2Glass(
        size: const Size(HudV2Tokens.toolSize, HudV2Tokens.toolSize),
        corner: HudV2Tokens.toolSize / 2,
        base: pressed ? HudV2Tokens.toolBasePressed : HudV2Tokens.toolBase,
        sheen: pressed ? HudV2Tokens.toolSheenPressed : HudV2Tokens.toolSheen,
        borderColor: selected ? (accent ?? HudV2Tokens.defaultAccent).withValues(alpha: 0.55) : HudV2Tokens.toolBorder,
        borderWidth: 0.9,
        blur: blur,
        pressed: pressed,
        // 字形本身是白色描边画出来的，这里按状态统一染色（激活=强调色/禁用=低透明）。
        child: ColorFiltered(
          colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
          child: _icon(glyph, iconSize),
        ),
      ),
    );
  }
}

/// D 类：状态胶囊（比例显示；高 36 / 字号 12.5 / tabular / 宽度自适应）。
class HudV2Pill extends StatelessWidget {
  const HudV2Pill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = BorderRadius.circular(HudV2Tokens.pillCorner);
    return Semantics(
      label: '画面比例 $label，点按切换',
      button: true,
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          height: HudV2Tokens.pillHeight,
          padding: const EdgeInsets.symmetric(horizontal: HudV2Tokens.pillPadH),
          decoration: BoxDecoration(
            color: HudV2Tokens.pillBase,
            borderRadius: radius,
            border: Border.all(color: HudV2Tokens.pillBorder, width: 0.9),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: const TextStyle(
                color: HudV2Tokens.foreground,
                fontSize: HudV2Tokens.pillFont,
                fontWeight: FontWeight.w600,
                fontFeatures: <ui.FontFeature>[ui.FontFeature.tabularFigures()],
                height: 1.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 进度条（三段 + 拖动 + 手柄 + 波形），尺寸与 HUD 一致
// ─────────────────────────────────────────────────────────────────────────────
enum HudV2ProgressState { idle, buffered, dragging, disabled }

class HudV2Progress extends StatelessWidget {
  const HudV2Progress({
    super.key,
    required this.state,
    this.played = 0.32,
    this.bufferedAt = 0.48,
    this.phases = 0,
  });

  final HudV2ProgressState state;
  final double played;
  final double bufferedAt;
  final double phases;

  @override
  Widget build(BuildContext context) {
    final bool dragging = state == HudV2ProgressState.dragging;
    final bool disabled = state == HudV2ProgressState.disabled;
    final double h = dragging ? HudV2Tokens.dragTrackHeight : HudV2Tokens.trackHeight;
    return SizedBox(
      height: 30,
      child: CustomPaint(
        painter: _HudV2ProgressPainter(
          played: played,
          buffered: bufferedAt,
          height: h,
          handle: dragging,
          wave: dragging ? 1 : 0,
          phases: phases,
          opacity: disabled ? 0.38 : 1,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _HudV2ProgressPainter extends CustomPainter {
  _HudV2ProgressPainter({
    required this.played,
    required this.buffered,
    required this.height,
    required this.handle,
    required this.wave,
    required this.phases,
    required this.opacity,
  });

  final double played;
  final double buffered;
  final double height;
  final bool handle;
  final double wave;
  final double phases;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final double cy = size.height / 2;
    final double r = height / 2;
    final Rect trackRect = Rect.fromLTWH(0, cy - r, size.width, height);
    final Paint p = Paint()..isAntiAlias = true;

    // 轨道
    p.color = HudV2Tokens.track.withValues(alpha: HudV2Tokens.track.a * opacity);
    canvas.drawRRect(RRect.fromRectAndRadius(trackRect, Radius.circular(r)), p);

    // 缓冲段（真实数据；与轨道圆角连续）
    final double bw = size.width * buffered.clamp(0.0, 1.0);
    if (bw > 1) {
      p.color = HudV2Tokens.buffered.withValues(alpha: HudV2Tokens.buffered.a * opacity);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, cy - r, bw, height), Radius.circular(r)),
        p,
      );
    }

    // 已播放段（强调色）
    final double fw = size.width * played.clamp(0.0, 1.0);
    final Rect playedRect = Rect.fromLTWH(0, cy - r, fw.clamp(0.0, size.width), height);
    final Paint accent = Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, 0),
        <Color>[
          HudV2Tokens.logoAccent.withValues(alpha: opacity),
          HudV2Tokens.defaultAccent.withValues(alpha: opacity),
        ],
      );
    canvas.drawRRect(RRect.fromRectAndRadius(playedRect, Radius.circular(r)), accent);

    // 拖动波形（只作为交互反馈，叠加在已播放段上；松手即停止）
    if (wave > 0 && fw > 4) {
      final Path path = Path();
      const double lambda = 26;
      const double amp = 2.4;
      for (double x = 0; x <= fw; x += 0.8) {
        final double envelope = 1 - (x / fw).clamp(0.0, 1.0) * 0.25;
        final double y = cy + amp * wave * envelope * math.sin((x / lambda + phases) * 2 * math.pi);
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.45 * opacity),
      );
    }

    // 拖动手柄
    if (handle) {
      canvas.drawCircle(Offset(fw, cy), HudV2Tokens.handleRadius + 2, Paint()..color = HudV2Tokens.handleHalo);
      canvas.drawCircle(Offset(fw, cy), HudV2Tokens.handleRadius, Paint()..color = HudV2Tokens.defaultAccent);
      canvas.drawCircle(Offset(fw, cy), HudV2Tokens.handleRadius - 3, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_HudV2ProgressPainter old) =>
      old.played != played ||
      old.buffered != buffered ||
      old.height != height ||
      old.handle != handle ||
      old.wave != wave ||
      old.phases != phases ||
      old.opacity != opacity;
}

class HudV2TimeRow extends StatelessWidget {
  const HudV2TimeRow({super.key, required this.state});

  final HudV2ProgressState state;

  @override
  Widget build(BuildContext context) {
    final bool drag = state == HudV2ProgressState.dragging;
    const TextStyle base = TextStyle(
      fontSize: HudV2Tokens.timeFont,
      fontFeatures: <ui.FontFeature>[ui.FontFeature.tabularFigures()],
      fontWeight: FontWeight.w500,
      height: 1.1,
    );
    return Row(
      children: <Widget>[
        Text(
          '09:32',
          style: base.copyWith(
            color: drag ? Colors.white : HudV2Tokens.foreground,
            fontWeight: drag ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const SizedBox(width: HudV2Tokens.rowGap),
        Expanded(
          child: HudV2Progress(
            state: state,
            played: drag ? 0.46 : 0.32,
            bufferedAt: 0.52,
            phases: drag ? 0.35 : 0,
          ),
        ),
        const SizedBox(width: HudV2Tokens.rowGap),
        Text('-1:14:32', style: base.copyWith(color: HudV2Tokens.muted)),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 背景（示意“影片画面”：暗场 / 亮场）
// ─────────────────────────────────────────────────────────────────────────────
enum _Scene { dark, bright }

class _SceneBox extends StatelessWidget {
  const _SceneBox({required this.scene, required this.child, this.height = 168, this.caption = ''});

  final _Scene scene;
  final Widget child;
  final double height;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final bool dark = scene == _Scene.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const <Color>[Color(0xFF10151C), Color(0xFF1D2A33), Color(0xFF0A0D11)]
                      : const <Color>[Color(0xFFF3EEE6), Color(0xFFFFFFFF), Color(0xFFD8D2C6)],
                ),
              ),
            ),
            // 亮场里放一块纯白高光，专门检验“按钮会不会化进画面”。
            if (!dark)
              Align(
                alignment: const Alignment(0.15, -0.15),
                child: Container(
                  width: 260,
                  height: 96,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(40),
                  ),
                ),
              ),
            // 生产 HUD 的顶/底渐变蒙层：预览也带上，避免用最坏亮度做设计判断。
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Colors.black.withValues(alpha: 0.55),
                      Colors.black.withValues(alpha: 0.10),
                      Colors.black.withValues(alpha: 0.10),
                      Colors.black.withValues(alpha: 0.62),
                    ],
                    stops: const <double>[0, 0.22, 0.62, 1],
                  ),
                ),
              ),
            ),
            child,
            Positioned(
              left: 10,
              top: 8,
              child: Text(
                caption,
                style: TextStyle(
                  color: dark ? Colors.white70 : Colors.black54,
                  fontSize: 10,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 预览页
// ─────────────────────────────────────────────────────────────────────────────
class _PreviewApp extends StatelessWidget {
  const _PreviewApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MAZHA Player HUD v2 Preview',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFFB3123F),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0B0B0C),
      ),
      home: const HudV2PreviewPage(),
    );
  }
}

class HudV2PreviewPage extends StatefulWidget {
  const HudV2PreviewPage({super.key});

  @override
  State<HudV2PreviewPage> createState() => _HudV2PreviewPageState();
}

class _HudV2PreviewPageState extends State<HudV2PreviewPage> {
  int _page = 0;
  static const int _pages = 5;

  void _go(int delta) => setState(() => _page = (_page + delta + _pages) % _pages);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragEnd: (DragEndDetails d) {
            final double v = d.primaryVelocity ?? 0;
            if (v < -120) {
              _go(1);
            } else if (v > 120) {
              _go(-1);
            }
          },
          child: Column(
            children: <Widget>[
              _Header(page: _page, onPrev: () => _go(-1), onNext: () => _go(1)),
              Expanded(
                child: Stack(
                  children: <Widget>[
                    SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      child: _body(),
                    ),
                    // 左右边缘翻页热区：截图脚本用 adb tap 定位，比手势可靠。
                    Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _go(-1),
                        child: const SizedBox(width: 72, height: double.infinity),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _go(1),
                        child: const SizedBox(width: 72, height: double.infinity),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_page) {
      case 0:
        return _pageCenter();
      case 1:
        return _pageTop();
      case 2:
        return _pageBottom();
      case 3:
        return _pageMatrix();
      default:
        return _pageGlass();
    }
  }

  Widget _sectionTitle(String t, [String s = '']) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Row(
          children: <Widget>[
            Text(t, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
            if (s.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Text(s, style: const TextStyle(color: Colors.white38, fontSize: 11)),
            ],
          ],
        ),
      );

  Widget _cluster({required bool playing, required bool pressed}) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          HudV2Assist(glyph: RefGlyph.replay10, label: '后退 10 秒'),
          const SizedBox(width: HudV2Tokens.clusterGap),
          HudV2Primary(playing: playing, pressed: pressed),
          const SizedBox(width: HudV2Tokens.clusterGap),
          HudV2Assist(glyph: RefGlyph.forward10, label: '前进 10 秒'),
        ],
      );

  Widget _pageCenter() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _sectionTitle('1 · 中央控制簇', '主 64/r21 · 辅 52/圆 · 间距 16'),
          _SceneBox(
            scene: _Scene.dark,
            caption: '暗场 · 播放中（主键 r21 圆角矩形，辅助键正圆）',
            child: Center(child: _cluster(playing: true, pressed: false)),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.dark,
            caption: '暗场 · 暂停（图标 morph，形状不变）',
            child: Center(child: _cluster(playing: false, pressed: false)),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.bright,
            caption: '亮场 · 播放中（暗底 + 玻璃，白图标不化进画面）',
            child: Center(child: _cluster(playing: true, pressed: false)),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.dark,
            caption: '按压态（缩放 0.95 + 填充提高）',
            height: 150,
            child: Center(child: _cluster(playing: true, pressed: true)),
          ),
        ],
      );

  Widget _pageTop() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _sectionTitle('2 · 顶部工具区', '工具 44/圆 · 图标 21~23 · 胶囊 36'),
          _SceneBox(
            scene: _Scene.dark,
            caption: '暗场 · 关闭 / 比例胶囊 / 比例键 / 设置',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: <Widget>[
                  HudV2Tool(glyph: RefGlyph.close, iconSize: HudV2Tokens.closeIcon, label: '关闭'),
                  const Spacer(),
                  HudV2Pill(label: '自适应'),
                  const SizedBox(width: 8),
                  HudV2Tool(glyph: RefGlyph.aspect, iconSize: HudV2Tokens.aspectIcon, label: '切换画面比例'),
                  const SizedBox(width: 8),
                  HudV2Tool(glyph: RefGlyph.settings, iconSize: HudV2Tokens.gearIcon, label: '更多设置'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.bright,
            caption: '亮场 · 同一组控件（浅玻璃 + 暗底保持可读）',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: <Widget>[
                  HudV2Tool(glyph: RefGlyph.close, iconSize: HudV2Tokens.closeIcon, label: '关闭'),
                  const Spacer(),
                  HudV2Pill(label: '16:9'),
                  const SizedBox(width: 8),
                  HudV2Tool(glyph: RefGlyph.aspect, iconSize: HudV2Tokens.aspectIcon, label: '切换画面比例'),
                  const SizedBox(width: 8),
                  HudV2Tool(glyph: RefGlyph.settings, iconSize: HudV2Tokens.gearIcon, label: '更多设置'),
                ],
              ),
            ),
          ),
          _sectionTitle('胶囊文字宽度', 'tabular figures：切换 自适应/16:9/4:3/充满 不跳动'),
          _SceneBox(
            scene: _Scene.dark,
            height: 90,
            caption: '四档比例状态',
            child: Center(
              child: Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: const <Widget>[
                  HudV2Pill(label: '自适应'),
                  HudV2Pill(label: '16:9'),
                  HudV2Pill(label: '4:3'),
                  HudV2Pill(label: '充满'),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _pageBottom() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _sectionTitle('3 · 底部工具区 + 进度条', '工具 44/圆 · 轨道 3dp→5dp · 手柄 12dp'),
          _SceneBox(
            scene: _Scene.dark,
            height: 210,
            caption: '底部：锁定 / 字幕 / 音轨 + 时间与进度（静止）',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  const HudV2TimeRow(state: HudV2ProgressState.idle),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      HudV2Tool(glyph: RefGlyph.lock, label: '锁定'),
                      const Spacer(),
                      HudV2Tool(glyph: RefGlyph.subtitle, label: '字幕'),
                      const SizedBox(width: 10),
                      HudV2Tool(glyph: RefGlyph.audio, label: '音轨'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.dark,
            height: 120,
            caption: '缓冲中（缓冲段独立于已播放段）',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(child: HudV2TimeRow(state: HudV2ProgressState.buffered)),
            ),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.dark,
            height: 120,
            caption: '拖动中（轨道 5dp + 圆形手柄 + 波形交互反馈）',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(child: HudV2TimeRow(state: HudV2ProgressState.dragging)),
            ),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.bright,
            height: 120,
            caption: '亮场 · 进度条与时间（对比度检查）',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(child: HudV2TimeRow(state: HudV2ProgressState.idle)),
            ),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.dark,
            height: 110,
            caption: '锁定态（图标 morph + 强调色描边，其余分区隐藏）',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: <Widget>[
                  HudV2Tool(
                    glyph: RefGlyph.unlock,
                    selected: true,
                    accent: HudV2Tokens.defaultAccent,
                    label: '解锁',
                  ),
                  const Spacer(),
                  const Text(
                    '已锁定 · 点按左下角解锁',
                    style: TextStyle(color: HudV2Tokens.muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _pageMatrix() {
    Widget cell(String label, Widget child) => Expanded(
          child: Column(
            children: <Widget>[
              SizedBox(height: 76, child: Center(child: child)),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _sectionTitle('4 · 状态矩阵', '默认 / 按压 / 激活 / 禁用'),
        _SceneBox(
          scene: _Scene.dark,
          height: 260,
          caption: '主键 64',
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: <Widget>[
                cell('默认', const HudV2Primary(playing: true)),
                cell('按压', const HudV2Primary(playing: true, pressed: true)),
                cell('暂停', const HudV2Primary(playing: false)),
                cell('缓冲', const HudV2Primary(playing: true, buffering: true)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _SceneBox(
          scene: _Scene.dark,
          height: 220,
          caption: '辅助键 52 / 工具键 44',
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: <Widget>[
                cell('默认', const HudV2Assist(glyph: RefGlyph.replay10)),
                cell('按压', const HudV2Assist(glyph: RefGlyph.replay10, pressed: true)),
                cell('工具默认', const HudV2Tool(glyph: RefGlyph.subtitle)),
                cell('工具按压', const HudV2Tool(glyph: RefGlyph.subtitle, pressed: true)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _SceneBox(
          scene: _Scene.dark,
          height: 200,
          caption: '激活 / 禁用',
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: <Widget>[
                cell('锁激活', const HudV2Tool(glyph: RefGlyph.lock, selected: true)),
                cell('激活-金', const HudV2Tool(glyph: RefGlyph.lock, selected: true, accent: HudV2Tokens.logoAccent)),
                cell('禁用', const HudV2Tool(glyph: RefGlyph.audio, disabled: true)),
                cell('禁用-辅', const HudV2Tool(glyph: RefGlyph.aspect, disabled: true, iconSize: HudV2Tokens.aspectIcon)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _pageGlass() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _sectionTitle('5 · 玻璃材质与图标尺寸', '模糊 on/off 对比 + 图标阶梯'),
          _SceneBox(
            scene: _Scene.bright,
            height: 150,
            caption: '模糊开（BackdropFilter σ=10）',
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const <Widget>[
                  HudV2Tool(glyph: RefGlyph.close, iconSize: HudV2Tokens.closeIcon),
                  SizedBox(width: 10),
                  HudV2Tool(glyph: RefGlyph.settings, iconSize: HudV2Tokens.gearIcon),
                  SizedBox(width: 10),
                  HudV2Primary(playing: false),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _SceneBox(
            scene: _Scene.bright,
            height: 150,
            caption: '模糊关（纯半透明 + 描边，低性能设备兜底）',
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const <Widget>[
                  HudV2Tool(glyph: RefGlyph.close, iconSize: HudV2Tokens.closeIcon, blur: false),
                  SizedBox(width: 10),
                  HudV2Tool(glyph: RefGlyph.settings, iconSize: HudV2Tokens.gearIcon, blur: false),
                  SizedBox(width: 10),
                  HudV2Assist(glyph: RefGlyph.forward10),
                ],
              ),
            ),
          ),
          _sectionTitle('图标阶梯', '30 / 23 / 22 / 21（同一套字形，只改尺寸）'),
          _SceneBox(
            scene: _Scene.dark,
            height: 130,
            caption: 'play 30 · replay10 23 · close 23 · settings 22 · aspect 21',
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const <Widget>[
                  _GlyphCell(glyph: RefGlyph.play, size: HudV2Tokens.primaryIcon, label: '30'),
                  _GlyphCell(glyph: RefGlyph.replay10, size: HudV2Tokens.assistIcon, label: '23'),
                  _GlyphCell(glyph: RefGlyph.close, size: HudV2Tokens.closeIcon, label: '23'),
                  _GlyphCell(glyph: RefGlyph.settings, size: HudV2Tokens.gearIcon, label: '22'),
                  _GlyphCell(glyph: RefGlyph.aspect, size: HudV2Tokens.aspectIcon, label: '21'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '说明：本页背景为示意“影片画面”（暗场/亮场 + 白色高光），\n'
            '控件由真实 Flutter 渲染（真实字号、描边、模糊、字形），可直接测量像素。',
            style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.5),
          ),
        ],
      );
}

class _GlyphCell extends StatelessWidget {
  const _GlyphCell({required this.glyph, required this.size, required this.label});

  final RefGlyph glyph;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(height: 34, child: Center(child: RefGlyphIcon(glyph, size: size))),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.page, required this.onPrev, required this.onNext});

  final int page;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  static const List<String> _titles = <String>[
    '中央控制簇',
    '顶部工具区',
    '底部工具区 + 进度条',
    '状态矩阵',
    '玻璃材质 / 图标阶梯',
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
      child: Row(
        children: <Widget>[
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0x22000000),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24, width: 0.8),
            ),
            child: Text('${page + 1}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
          const SizedBox(width: 10),
          Text(
            _titles[page],
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          IconButton(onPressed: onPrev, icon: const Icon(Icons.chevron_left, color: Colors.white70)),
          IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right, color: Colors.white70)),
        ],
      ),
    );
  }
}
