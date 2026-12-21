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
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/liquid_backdrop.dart';

/// R1.1 首次启动「开始使用」页。
///
/// 门禁在 `AppShell`：订阅列表为空且没有可用站点配置时显示本页。
/// 这里走的是真实流程 —— 落盘 → 切换并解析 → 等 `parsedConfigProvider`
/// 校验；只有解析出至少一个站点才放行进入主界面，失败留在本页给出原因，
/// 并把刚刚添加的地址撤销，避免无效地址留在订阅列表里让门禁误放行。
class StartView extends ConsumerStatefulWidget {
  const StartView({super.key});

  @override
  ConsumerState<StartView> createState() => _StartViewState();
}

class _StartViewState extends ConsumerState<StartView> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
    final bool dark = cs.brightness == Brightness.dark;
    final Color page = SurfaceLevel.page.colorOf(cs);
    final Color card = SurfaceLevel.card.colorOf(cs);
    final List<Color> heroColors = dark
        ? <Color>[
            Color.lerp(cs.surfaceContainerHigh, cs.primary, 0.40)!,
            Color.lerp(cs.surfaceContainerHigh, cs.tertiary, 0.26)!,
            Color.lerp(cs.surfaceContainerHigh, cs.secondary, 0.20)!,
          ]
        : <Color>[
            Color.lerp(cs.primaryContainer, cs.tertiaryContainer, 0.45)!,
            Color.lerp(cs.primaryContainer, cs.surfaceContainerLowest, 0.55)!,
            Color.lerp(cs.tertiaryContainer, cs.surfaceContainerLowest, 0.55)!,
          ];
    final Color onHero = cs.onSurface;

    return MazhaSystemOverlayRegion(
      surface: page,
      child: Scaffold(
        backgroundColor: page,
        body: Stack(
          children: <Widget>[
            const Positioned.fill(child: LiquidBackdrop()),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: AppRadius.all(ExpressiveTokens.cornerXxl),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: heroColors,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    GlyphIcon(
                                      AppGlyphs.sparkle,
                                      size: 16,
                                      color: onHero,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'MAZHA',
                                      style: AppTextStyle.footnote
                                          .of(context, emphasized: true)
                                          .copyWith(
                                            letterSpacing: 0.8,
                                            color: onHero,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  startR11String(s, 'startR11.title'),
                                  style: AppTextStyle.largeTitle
                                      .of(context, emphasized: true)
                                      .copyWith(color: onHero),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  startR11String(s, 'startR11.subtitle'),
                                  style: AppTextStyle.footnote
                                      .of(context)
                                      .copyWith(
                                        color: onHero.withValues(alpha: 0.76),
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: card,
                          borderRadius: AppRadius.all(
                            ExpressiveTokens.cornerXxl,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                startR11String(s, 'startR11.fieldLabel'),
                                style: AppTextStyle.subheadline
                                    .of(context, emphasized: true),
                              ),
                              const SizedBox(height: 10),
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
                                  hintText: startR11String(
                                    s,
                                    'startR11.hint',
                                  ),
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
                              const SizedBox(height: 10),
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
                              if (_message != null) ...<Widget>[
                                const SizedBox(height: 12),
                                Text(
                                  _message!,
                                  style: AppTextStyle.footnote
                                      .of(context)
                                      .copyWith(color: cs.error),
                                ),
                              ],
                              const SizedBox(height: 14),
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
                                          .copyWith(
                                            color: cs.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
