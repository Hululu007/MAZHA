import 'dart:async';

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

class _StartViewState extends ConsumerState<StartView> {
  final TextEditingController _controller = TextEditingController();

  /// 0 = 欢迎；1 = 添加订阅源。
  int _step = 0;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goToAdd() {
    unawaited(ExpressiveHaptics.press());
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
            const Positioned.fill(child: LiquidBackdrop()),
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

  Widget _buildWelcome(
    BuildContext context,
    AppStrings s,
    ColorScheme cs,
    bool reduce,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: AppRadius.all(ExpressiveTokens.cornerXxl),
                ),
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Center(
                    child: GlyphIcon(
                      AppGlyphs.sparkle,
                      size: 44,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(
                startR11String(s, 'startR11.welcomeTitle'),
                textAlign: TextAlign.center,
                style: AppTextStyle.display
                    .of(context, emphasized: true)
                    .copyWith(color: cs.onSurface, letterSpacing: -0.5),
              ),
              const SizedBox(height: 12),
              Text(
                startR11String(s, 'startR11.welcomeSubtitle'),
                textAlign: TextAlign.center,
                style: AppTextStyle.body
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant, height: 1.4),
              ),
              const SizedBox(height: 36),
              _StepDots(step: 0, reduce: reduce),
              const SizedBox(height: 24),
              ExpressiveButton(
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
            ],
          ),
        ),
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
