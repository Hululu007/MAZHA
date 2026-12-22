import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/start_r11_strings.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/start_flow_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart'
    hide ExpressiveIconButton;
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/liquid_backdrop.dart';

/// 首次启动引导（R1.1-FIX：Google Setup Wizard / Material 3 Expressive 风格两屏）。
///
/// 门禁在 `AppShell`：没有有效的订阅源（无已保存地址且无可用站点配置）时显示
/// 本页；已保存订阅的老用户直接进入主界面，不经过这里。
///
/// 第 1 屏（欢迎）：大标题 + 一句说明 + 明确的「开始使用」主操作，不展示导航、
/// Mine 内容或影视内容。第 2 屏（添加订阅源）：只围绕添加订阅源 —— 沿用真实
/// 的订阅添加 → 切换并解析 → `parsedConfigProvider` 校验流程；成功进入完整
/// MAZHA，失败留在当前屏给出原因并可重试，并撤销刚添加的无效地址，避免门禁
/// 误放行。
class StartView extends ConsumerStatefulWidget {
  const StartView({super.key});

  @override
  ConsumerState<StartView> createState() => _StartViewState();
}

class _StartViewState extends ConsumerState<StartView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final TextEditingController _controller = TextEditingController();

  /// 欢迎页全屏入场动画（进入 → 演化 → 收束）。
  late final AnimationController _welcome;

  /// 与动画时间点对齐的触觉会话（[ExpressiveHapticsSession.fire]）。
  ExpressiveHapticsSession? _haptics;
  bool _hapticEntered = false;
  bool _hapticEvolved = false;
  bool _hapticSettled = false;
  bool _reduceMotion = false;
  bool _resumed = true;
  bool _welcomeStarted = false;
  double _lastWelcomeValue = 0;

  /// 0 = 欢迎；1 = 添加订阅源。
  int _step = 0;
  bool _busy = false;
  String? _message;

  static const Duration _welcomeDuration = Duration(milliseconds: 2400);

  @override
  void initState() {
    super.initState();
    _welcome = AnimationController(vsync: this, duration: _welcomeDuration);
    _welcome.addListener(_onWelcomeTick);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = ExpressiveSpringProfile.reduceMotionOf(context);
    if (_reduceMotion) {
      // Reduce Motion：不播放位移/扩散动画，直接停在收束后的静态构图，
      // 也不触发动画节点触觉（按钮自身的按压触觉仍然保留）。
      _welcome.stop();
      _welcome.value = 1.0;
      _welcomeStarted = true;
    } else if (!_welcomeStarted && _step == 0) {
      _welcomeStarted = true;
      _startWelcome();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool resumed = state == AppLifecycleState.resumed;
    if (resumed == _resumed) return;
    _resumed = resumed;
    if (!_reduceMotion && _step == 0) {
      if (!resumed) {
        _welcome.stop(canceled: false);
      } else if (!_welcome.isCompleted) {
        _welcome.forward();
      }
    }
  }

  void _startWelcome() {
    _welcome.stop();
    _hapticEntered = false;
    _hapticEvolved = false;
    _hapticSettled = false;
    _lastWelcomeValue = 0;
    _haptics?.dispose();
    _haptics = ExpressiveHaptics.session();
    _welcome.forward(from: 0);
  }

  /// 在动画经过三个关键节点时各触发一次触觉：入场（0.10）、扩散演化（0.50）、
  /// 收束（0.86）。每节点只响一次，避免连续无意义震动。
  void _onWelcomeTick() {
    if (_reduceMotion || _step != 0 || !_resumed) return;
    final double v = _welcome.value;
    final ExpressiveHapticsSession? session = _haptics;
    if (session == null) return;
    if (!_hapticEntered && _lastWelcomeValue < 0.10 && v >= 0.10) {
      _hapticEntered = true;
      session.fire(ExpressiveHapticLevel.selection);
    }
    if (!_hapticEvolved && _lastWelcomeValue < 0.50 && v >= 0.50) {
      _hapticEvolved = true;
      session.fire(ExpressiveHapticLevel.expand);
    }
    if (!_hapticSettled && _lastWelcomeValue < 0.86 && v >= 0.86) {
      _hapticSettled = true;
      session.fire(ExpressiveHapticLevel.snap);
    }
    _lastWelcomeValue = v;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _haptics?.dispose();
    _haptics = null;
    _welcome.removeListener(_onWelcomeTick);
    _welcome.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _goToAdd() {
    unawaited(ExpressiveHaptics.press());
    _welcome.stop(canceled: false);
    setState(() => _step = 1);
  }

  void _goBack() {
    if (_busy) {
      return;
    }
    unawaited(ExpressiveHaptics.selection());
    setState(() {
      _step = 0;
      _message = null;
    });
    if (!_reduceMotion) {
      _startWelcome();
    }
  }

  Future<void> _paste() async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) {
      return;
    }
    final String text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      return;
    }
    unawaited(ExpressiveHaptics.selection());
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    if (_message != null) {
      setState(() => _message = null);
    }
  }

  Future<void> _submit() async {
    if (_busy) {
      return;
    }
    final AppStrings s = AppStrings.of(context);
    final String input = _controller.text.trim();
    if (input.isEmpty) {
      setState(() => _message = startR11String(s, 'startR11.empty'));
      return;
    }
    unawaited(ExpressiveHaptics.press());
    setState(() {
      _busy = true;
      _message = null;
    });
    final StartFlowNotifier flow = ref.read(startFlowProvider.notifier);
    flow.markBusy(true);
    bool ok = false;
    String? failure;
    try {
      await ref.read(subscriptionListProvider.notifier).add(input);
      // 首次空源起手：reloadCurrent() 拿不到当前 URL，必须显式 switchTo。
      await ref.read(activeSourceProvider.notifier).switchTo(input);
      final parsed = await ref.read(parsedConfigProvider.future);
      if (!mounted) {
        return;
      }
      if (parsed == null || parsed.siteCount <= 0) {
        failure = startR11String(s, 'startR11.invalid');
      } else {
        ok = true;
      }
    } on Object catch (error) {
      failure = startR11String(
        s,
        'startR11.failed',
      ).replaceAll('{error}', '$error');
    } finally {
      if (!ok) {
        // 撤销本次失败尝试，保证列表里只留下解析成功的订阅。
        await ref.read(activeSourceProvider.notifier).forgetSource(input);
      }
      flow.markBusy(false);
      if (mounted) {
        if (ok) {
          ref.read(shellProvider.notifier).select(0);
        }
        setState(() {
          _busy = false;
          _message = failure;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color page = SurfaceLevel.page.colorOf(cs);
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    final Duration switchDuration = reduce
        ? ExpressiveTokens.durationFast
        : ExpressiveTokens.durationTransition;

    return MazhaSystemOverlayRegion(
      surface: page,
      child: Scaffold(
        backgroundColor: page,
        body: Stack(
          children: <Widget>[
            if (_step == 1) const Positioned.fill(child: LiquidBackdrop()),
            if (_step == 0)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _welcome,
                  builder: (BuildContext context, Widget? child) {
                    return CustomPaint(
                      painter: _WelcomeFieldPainter(
                        progress: _reduceMotion ? 1.0 : _welcome.value,
                        scheme: cs,
                        reduceMotion: _reduceMotion,
                      ),
                    );
                  },
                ),
              ),
            SafeArea(
              child: AnimatedSwitcher(
                duration: switchDuration,
                switchInCurve: AppMotionCurves.enter,
                switchOutCurve: AppMotionCurves.exit,
                transitionBuilder: (Widget child, Animation<double> animation) {
                  final Animation<Offset> offset = Tween<Offset>(
                    begin: const Offset(0.04, 0),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: offset, child: child),
                  );
                },
                child: _step == 0
                    ? KeyedSubtree(
                        key: const ValueKey<String>('start-welcome'),
                        child: _buildWelcome(context, s, cs, reduce),
                      )
                    : KeyedSubtree(
                        key: const ValueKey<String>('start-add-source'),
                        child: _buildAddSource(context, s, cs, reduce),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 全屏 Welcome：品牌标识（描线入场 + 光晕）+ 标题/一句说明 + 底部开始使用。
  ///
  /// 整屏只保留品牌展示与主入口；动效由 [AnimationController] 驱动（进入 →
  /// 演化 → 收束），Reduce Motion 时直接静态收束。
  Widget _buildWelcome(
    BuildContext context,
    AppStrings s,
    ColorScheme cs,
    bool reduce,
  ) {
    Animation<double> interval(double begin, double end, Curve curve) {
      if (reduce) return const AlwaysStoppedAnimation<double>(1.0);
      return CurvedAnimation(
        parent: _welcome,
        curve: Interval(begin, end, curve: curve),
      );
    }

    final Animation<double> textIn = interval(0.55, 0.88, Curves.easeOutCubic);
    final Animation<double> actionIn = interval(0.74, 1.0, Curves.easeOutCubic);

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      AnimatedBuilder(
                        animation: _welcome,
                        builder: (BuildContext context, Widget? child) {
                          return SizedBox(
                            width: 208,
                            height: 208,
                            child: CustomPaint(
                              painter: _WelcomeMarkPainter(
                                progress: reduce ? 1.0 : _welcome.value,
                                scheme: cs,
                                reduceMotion: reduce,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                      AnimatedBuilder(
                        animation: textIn,
                        builder: (BuildContext context, Widget? child) {
                          return Opacity(
                            opacity: textIn.value,
                            child: Transform.translate(
                              offset: Offset(0, 10 * (1 - textIn.value)),
                              child: child,
                            ),
                          );
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              startR11String(s, 'startR11.welcomeTitle'),
                              textAlign: TextAlign.center,
                              style: AppTextStyle.display
                                  .of(context, emphasized: true)
                                  .copyWith(
                                    color: cs.onSurface,
                                    letterSpacing: -0.8,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              startR11String(s, 'startR11.welcomeSubtitle'),
                              textAlign: TextAlign.center,
                              style: AppTextStyle.body.of(context).copyWith(
                                color: cs.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: actionIn,
            builder: (BuildContext context, Widget? child) {
              return Opacity(
                opacity: actionIn.value.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, 14 * (1 - actionIn.value)),
                  child: child,
                ),
              );
            },
            child: SizedBox(
              width: double.infinity,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Center(
                  child: ExpressiveButton(
                    label: startR11String(s, 'startR11.startAction'),
                    variant: ExpressiveButtonVariant.filled,
                    size: ExpressiveButtonSize.large,
                    expand: true,
                    trailingIcon: const GlyphIcon(
                      AppGlyphs.chevronForward,
                      size: 18,
                    ),
                    onPressed: _goToAdd,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddSource(
    BuildContext context,
    AppStrings s,
    ColorScheme cs,
    bool reduce,
  ) {
    final Color card = SurfaceLevel.card.colorOf(cs);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: <Widget>[
                  ExpressiveIconButton(
                    icon: const GlyphIcon(AppGlyphs.arrowBack),
                    label: startR11String(s, 'startR11.back'),
                    tooltip: startR11String(s, 'startR11.back'),
                    foreground: cs.onSurface,
                    containerColor: cs.surfaceContainerHigh,
                    visualSize: 44,
                    onPressed: _busy ? null : _goBack,
                  ),
                  const Spacer(),
                  _StepDots(step: 1, reduce: reduce),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                children: <Widget>[
                  Text(
                    startR11String(s, 'startR11.addTitle'),
                    style: AppTextStyle.display
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurface, letterSpacing: -0.5),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    startR11String(s, 'startR11.addSubtitle'),
                    style: AppTextStyle.body
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    startR11String(s, 'startR11.fieldLabel'),
                    style: AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: AppRadius.all(ExpressiveTokens.cornerXxl),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          TextField(
                            controller: _controller,
                            enabled: !_busy,
                            minLines: 2,
                            maxLines: 4,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) {
                              if (!_busy) {
                                unawaited(_submit());
                              }
                            },
                            style: AppTextStyle.body.of(context),
                            decoration: InputDecoration(
                              hintText: startR11String(s, 'startR11.hint'),
                              hintMaxLines: 3,
                              filled: true,
                              fillColor: cs.surfaceContainerHighest,
                              contentPadding: const EdgeInsets.all(14),
                              border: OutlineInputBorder(
                                borderRadius: AppRadius.all(
                                  ExpressiveTokens.cornerMd,
                                ),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: AppRadius.all(
                                  ExpressiveTokens.cornerMd,
                                ),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: AppRadius.all(
                                  ExpressiveTokens.cornerMd,
                                ),
                                borderSide: BorderSide(
                                  color: cs.primary,
                                  width: ExpressiveTokens.strokeThin,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          ExpressiveButton(
                            label: startR11String(s, 'startR11.paste'),
                            variant: ExpressiveButtonVariant.text,
                            size: ExpressiveButtonSize.small,
                            icon: const GlyphIcon(AppGlyphs.paste, size: 16),
                            onPressed: _busy ? null : _paste,
                          ),
                          if (_message != null) ...<Widget>[
                            const SizedBox(height: 10),
                            Text(
                              _message!,
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(color: cs.error),
                            ),
                            const SizedBox(height: 4),
                            ExpressiveButton(
                              label: startR11String(s, 'startR11.retry'),
                              variant: ExpressiveButtonVariant.text,
                              size: ExpressiveButtonSize.small,
                              icon: const GlyphIcon(
                                AppGlyphs.refresh,
                                size: 16,
                              ),
                              onPressed: _busy ? null : _submit,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ExpressiveButton(
                    label: startR11String(
                      s,
                      _busy ? 'startR11.parsing' : 'startR11.add',
                    ),
                    variant: ExpressiveButtonVariant.filled,
                    size: ExpressiveButtonSize.large,
                    expand: true,
                    loading: _busy,
                    icon: const GlyphIcon(AppGlyphs.check, size: 18),
                    onPressed: _busy ? null : _submit,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      GlyphIcon(
                        AppGlyphs.lock,
                        size: 14,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          startR11String(s, 'startR11.privacy'),
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 两步流程指示：当前步为拉长的胶囊，另一步为小圆点。
class _StepDots extends StatelessWidget {
  const _StepDots({required this.step, required this.reduce});

  final int step;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    Widget dot(int index) {
      final bool active = index == step;
      return AnimatedContainer(
        duration: reduce ? Duration.zero : ExpressiveTokens.durationFast,
        curve: AppMotionCurves.morph,
        width: active ? 24 : 8,
        height: 8,
        decoration: BoxDecoration(
          color: active ? cs.primary : cs.outlineVariant,
          borderRadius: AppRadius.all(ExpressiveTokens.cornerFull),
        ),
      );
    }

    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[dot(0), const SizedBox(width: 6), dot(1)],
      ),
    );
  }
}

/// 欢迎页的全屏演化背景：主题色光层从中心缓慢扩散、环波外扩、收束为柔和光晕。
///
/// 真正的全屏绘制（覆盖状态栏与导航栏区域）；颜色只取当前主题 `ColorScheme`，
/// 随动态色 / Emoji 主色 / 配色方案 / 深浅 / AMOLED 自动变化。非位移动画：
/// 光层与环波只做低幅度位置/半径/透明度演化，不使用廉价缩放旋转特效。
class _WelcomeFieldPainter extends CustomPainter {
  const _WelcomeFieldPainter({
    required this.progress,
    required this.scheme,
    required this.reduceMotion,
  });

  final double progress;
  final ColorScheme scheme;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double p = progress.clamp(0.0, 1.0);
    final bool dark = scheme.brightness == Brightness.dark;
    final Offset center = Offset(size.width / 2, size.height * 0.40);
    final double shortest = size.shortestSide;

    final double enter = Curves.easeOutCubic.transform(
      (p / 0.32).clamp(0.0, 1.0),
    );
    final double evolve = Curves.easeInOutCubic.transform(
      ((p - 0.20) / 0.55).clamp(0.0, 1.0),
    );
    final double settle = Curves.easeOutCubic.transform(
      ((p - 0.72) / 0.28).clamp(0.0, 1.0),
    );

    // 1) 三大片主题色光层：从中心向外漂移，收束时减弱为背景氛围。
    final List<Color> palette = <Color>[
      scheme.primary,
      scheme.tertiary,
      scheme.secondary,
    ];
    const List<Offset> dirs = <Offset>[
      Offset(0.55, -0.25),
      Offset(-0.62, -0.10),
      Offset(0.02, 0.68),
    ];
    final double layerAlpha =
        (dark ? 0.22 : 0.16) * enter * (1 - 0.45 * settle);
    for (int i = 0; i < 3; i++) {
      final double drift = evolve * 0.34 + 0.05 * math.sin(evolve * math.pi + i * 1.2);
      final Offset c = center + dirs[i] * (shortest * drift);
      final double radius = shortest * (0.38 + 0.30 * evolve) * (0.92 + 0.08 * i);
      final Color color = palette[i % palette.length];
      final double alpha = layerAlpha * (0.9 - 0.15 * i);
      final Paint blob = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.5),
            color.withValues(alpha: 0),
          ],
          stops: const <double>[0.0, 0.5, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: radius));
      canvas.drawCircle(c, radius, blob);
    }

    // 2) 从品牌中心扩散的两道环波：半径外扩、线宽与透明度渐隐。
    if (!reduceMotion) {
      for (int i = 0; i < 2; i++) {
        final double t = ((p - 0.16 - i * 0.14) / 0.62).clamp(0.0, 1.0);
        if (t <= 0 || t >= 1) continue;
        final double eased = Curves.easeOutCubic.transform(t);
        final double radius = shortest * (0.12 + 0.58 * eased);
        final Paint ring = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, 2.2 * (1 - eased))
          ..color = (i.isEven ? scheme.primary : scheme.tertiary)
              .withValues(alpha: (1 - t) * (dark ? 0.30 : 0.26));
        canvas.drawCircle(center, radius, ring);
      }
    }

    // 3) 收束阶段的品牌光晕。
    if (settle > 0) {
      final double radius = shortest * 0.36;
      final Paint glow = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            scheme.primary.withValues(alpha: (dark ? 0.20 : 0.14) * settle),
            scheme.primary.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, glow);
    }

    // 4) 6 颗缓慢漂浮的微粒（稀疏点缀，不做光斑堆积）。
    if (!reduceMotion) {
      const int dots = 6;
      for (int i = 0; i < dots; i++) {
        final double angle =
            (i / dots) * math.pi * 2 + 0.25 * evolve + i * 0.7;
        final double orbit = shortest * (0.30 + 0.06 * (i % 3)) + 30 * evolve;
        final Offset pos =
            center + Offset(math.cos(angle), math.sin(angle) * 0.75) * orbit;
        final double alpha = ((0.18 + 0.18 * math.sin(evolve * math.pi + i)) *
                enter *
                (1 - 0.5 * settle))
            .clamp(0.0, 1.0);
        canvas.drawCircle(
          pos,
          i.isEven ? 2.2 : 1.6,
          Paint()
            ..color = (i.isEven ? scheme.tertiary : scheme.secondary)
                .withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WelcomeFieldPainter old) {
    return old.progress != progress ||
        old.scheme != scheme ||
        old.reduceMotion != reduceMotion;
  }
}

/// 欢迎页品牌标识：M 形主笔画按进度描出（PathMetric 裁切），星芒随后点亮。
class _WelcomeMarkPainter extends CustomPainter {
  const _WelcomeMarkPainter({
    required this.progress,
    required this.scheme,
    required this.reduceMotion,
  });

  final double progress;
  final ColorScheme scheme;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double p = progress.clamp(0.0, 1.0);
    final Offset center = size.center(Offset.zero);
    final double shortest = size.shortestSide;
    final double drawT = reduceMotion
        ? 1.0
        : Curves.easeOutCubic.transform(((p - 0.04) / 0.52).clamp(0.0, 1.0));
    final double starT = reduceMotion
        ? 1.0
        : Curves.easeOutCubic.transform(((p - 0.42) / 0.30).clamp(0.0, 1.0));
    final double settleT = reduceMotion
        ? 1.0
        : Curves.easeOutCubic.transform(((p - 0.66) / 0.34).clamp(0.0, 1.0));

    // 品牌背光：随描线进度出现，收束时最稳定。
    final double glowAlpha = (0.10 + 0.16 * settleT) * drawT;
    canvas.drawCircle(
      center,
      shortest * 0.46,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            scheme.primary.withValues(alpha: glowAlpha),
            scheme.primary.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: shortest * 0.46)),
    );

    // M 形主笔画（归一化坐标，随尺寸自适应）。
    final Path m = Path()
      ..moveTo(center.dx - 0.30 * shortest, center.dy + 0.24 * shortest)
      ..lineTo(center.dx - 0.18 * shortest, center.dy - 0.24 * shortest)
      ..lineTo(center.dx, center.dy + 0.05 * shortest)
      ..lineTo(center.dx + 0.18 * shortest, center.dy - 0.24 * shortest)
      ..lineTo(center.dx + 0.30 * shortest, center.dy + 0.24 * shortest);
    final Path visible = _trimPath(m, drawT);
    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = shortest * 0.055 * (0.96 + 0.04 * settleT)
      ..color = scheme.primary;
    canvas.drawPath(visible, stroke);

    if (starT <= 0) return;
    final Offset starCenter = Offset(
      center.dx + 0.27 * shortest,
      center.dy - 0.30 * shortest,
    );
    final double starSize = shortest * 0.085 * starT;
    canvas.drawCircle(
      starCenter,
      shortest * 0.17,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            scheme.tertiary.withValues(alpha: 0.32 * starT),
            scheme.tertiary.withValues(alpha: 0),
          ],
        ).createShader(
          Rect.fromCircle(center: starCenter, radius: shortest * 0.17),
        ),
    );
    final Path star = Path()
      ..moveTo(starCenter.dx, starCenter.dy - starSize)
      ..quadraticBezierTo(
        starCenter.dx + starSize * 0.18,
        starCenter.dy - starSize * 0.18,
        starCenter.dx + starSize,
        starCenter.dy,
      )
      ..quadraticBezierTo(
        starCenter.dx + starSize * 0.18,
        starCenter.dy + starSize * 0.18,
        starCenter.dx,
        starCenter.dy + starSize,
      )
      ..quadraticBezierTo(
        starCenter.dx - starSize * 0.18,
        starCenter.dy + starSize * 0.18,
        starCenter.dx - starSize,
        starCenter.dy,
      )
      ..quadraticBezierTo(
        starCenter.dx - starSize * 0.18,
        starCenter.dy - starSize * 0.18,
        starCenter.dx,
        starCenter.dy - starSize,
      )
      ..close();
    canvas.drawPath(star, Paint()..color = scheme.tertiary);
  }

  Path _trimPath(Path source, double t) {
    if (t >= 1.0) return source;
    final PathMetric? metric = source.computeMetrics().isEmpty
        ? null
        : source.computeMetrics().first;
    if (metric == null || metric.length <= 0) return source;
    return metric.extractPath(0, metric.length * t.clamp(0.0, 1.0));
  }

  @override
  bool shouldRepaint(covariant _WelcomeMarkPainter old) {
    return old.progress != progress ||
        old.scheme != scheme ||
        old.reduceMotion != reduceMotion;
  }
}
