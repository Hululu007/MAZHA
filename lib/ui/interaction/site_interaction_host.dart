import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/interaction/site_interaction_controller.dart';
import 'package:m3_catvod/ui/interaction/spider_interaction_controller.dart';
import 'package:m3_catvod/ui/interaction/spider_interaction_panel.dart';
import 'package:m3_catvod/ui/qr_code.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/typography.dart';

/// 全局交互展示宿主。站源扫码（Guard 原始 QR）与 SpiderHost 表单共用同一
/// 模态外壳，但各自保留自己的控制器、协议和原生回调生命周期。
class SiteInteractionHost extends StatefulWidget {
  const SiteInteractionHost({
    super.key,
    required this.child,
    this.controller,
    this.spiderController,
  });

  final Widget child;
  final SiteInteractionController? controller;
  final SpiderInteractionController? spiderController;

  @override
  State<SiteInteractionHost> createState() => _SiteInteractionHostState();
}

class _SiteInteractionHostState extends State<SiteInteractionHost> {
  SiteInteractionController get _controller =>
      widget.controller ?? SiteInteractionController.instance;
  SpiderInteractionController get _spiderController =>
      widget.spiderController ?? SpiderInteractionController.instance;

  Route<void>? _route;
  NavigatorState? _navigator;
  bool _retryScheduled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _spiderController.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onChanged());
  }

  @override
  void didUpdateWidget(covariant SiteInteractionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    final SiteInteractionController oldController =
        oldWidget.controller ?? SiteInteractionController.instance;
    final SpiderInteractionController oldSpiderController =
        oldWidget.spiderController ?? SpiderInteractionController.instance;
    final bool changed =
        !identical(oldController, _controller) ||
        !identical(oldSpiderController, _spiderController);
    if (!identical(oldController, _controller)) {
      oldController.removeListener(_onChanged);
      _controller.addListener(_onChanged);
    }
    if (!identical(oldSpiderController, _spiderController)) {
      oldSpiderController.removeListener(_onChanged);
      _spiderController.addListener(_onChanged);
    }
    if (changed) _onChanged();
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _spiderController.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    final bool active =
        _controller.active != null || _spiderController.active != null;
    if (active) {
      if (_route == null) _open();
    } else if (_route != null) {
      _close();
    }
  }

  void _scheduleRetry() {
    if (_retryScheduled) return;
    _retryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _retryScheduled = false;
      if (mounted) _onChanged();
    });
  }

  void _open() {
    final NavigatorState? navigator = appNavigatorKey.currentState;
    if (navigator == null) {
      _scheduleRetry();
      return;
    }
    final bool disableAnimations = ExpressiveSpringProfile.reduceMotionOf(
      navigator.context,
    );
    final ColorScheme colors = Theme.of(navigator.context).colorScheme;
    final RawDialogRoute<void> route = RawDialogRoute<void>(
      barrierDismissible: false,
      barrierColor: colors.scrim.withValues(alpha: ExpressiveTokens.scrim),
      barrierLabel: '站源交互',
      transitionDuration: disableAnimations
          ? Duration.zero
          : ExpressiveTokens.durationDialog,
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        if (disableAnimations) return child;
        return FadeTransition(
          opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
          child: child,
        );
      },
      pageBuilder: (context, animation, secondaryAnimation) =>
          SiteInteractionPanel(
            controller: _controller,
            spiderController: _spiderController,
          ),
    );
    _route = route;
    _navigator = navigator;
    unawaited(
      navigator.push<void>(route).whenComplete(() {
        if (identical(_route, route)) {
          _route = null;
          _navigator = null;
        }
      }),
    );
  }

  void _close() {
    final Route<void>? route = _route;
    final NavigatorState? navigator = _navigator;
    _route = null;
    _navigator = null;
    if (route == null || navigator == null) return;
    if (route.isActive) {
      if (route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(route);
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 站源交互的统一面板外壳：Guard 原始二维码与 SpiderHost 表单共用位置与
/// 动效，但各自由自己的控制器驱动。短边不足时用底部面板，窗口充足时用右下
/// 卡片；站源扫码优先显示，关闭后与排队中的 Spider 表单衔接。
class SiteInteractionPanel extends StatefulWidget {
  const SiteInteractionPanel({
    super.key,
    required this.controller,
    this.spiderController,
  });

  final SiteInteractionController controller;
  final SpiderInteractionController? spiderController;

  @override
  State<SiteInteractionPanel> createState() => _SiteInteractionPanelState();
}

class _SiteInteractionPanelState extends State<SiteInteractionPanel> {
  SiteQrInteraction? _interaction;
  SpiderDialogData? _spiderDialog;

  SpiderInteractionController? get _spiderController =>
      widget.spiderController ?? SpiderInteractionController.instance;

  @override
  void initState() {
    super.initState();
    _interaction = widget.controller.active;
    _spiderDialog = _spiderController?.active;
    widget.controller.addListener(_onChanged);
    _spiderController?.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant SiteInteractionPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final SpiderInteractionController oldSpider =
        oldWidget.spiderController ?? SpiderInteractionController.instance;
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
    if (!identical(oldSpider, _spiderController)) {
      oldSpider.removeListener(_onChanged);
      _spiderController?.addListener(_onChanged);
    }
    _interaction = widget.controller.active ?? _interaction;
    _spiderDialog = _spiderController?.active ?? _spiderDialog;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _spiderController?.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    final SiteQrInteraction? site = widget.controller.active;
    final SpiderDialogData? spider = _spiderController?.active;
    setState(() {
      if (site != null) {
        _interaction = site;
        _spiderDialog = spider;
      } else if (spider != null) {
        _interaction = null;
        _spiderDialog = spider;
      }
      // 路由退出动画期间两个 controller 都已清空；保留最后一帧避免闪空。
    });
  }

  @override
  Widget build(BuildContext context) {
    final SiteQrInteraction? interaction = _interaction;
    final SpiderDialogData? spider = _spiderDialog;
    if (interaction == null && spider == null) {
      return const SizedBox.shrink();
    }
    final ColorScheme colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (interaction != null) {
          unawaited(widget.controller.dismiss());
        } else if (spider != null && spider.cancelable) {
          unawaited(_spiderController?.dismiss());
        }
      },
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool compact =
                constraints.maxWidth < 600 || constraints.maxHeight < 480;
            final double width = math.min(
              ExpressiveTokens.sheetMaxWidth,
              constraints.maxWidth,
            );
            final double qrSize = math.max(
              96,
              math.min(240, width - ExpressiveTokens.space6 * 3),
            );
            final ShapeBorder shape = compact
                ? AppShape.top(ExpressiveTokens.cornerSheet)
                : AppShape.xxl;
            final Widget body = interaction != null
                ? _PanelBody(
                    controller: widget.controller,
                    interaction: interaction,
                    qrSize: qrSize,
                  )
                : SpiderInteractionBody(
                    controller: _spiderController!,
                    dialog: spider!,
                    maxWidth: width - ExpressiveTokens.space6 * 2,
                  );
            final Widget surface = Material(
              color: colors.surfaceContainerHigh,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: width,
                  maxHeight: compact
                      ? constraints.maxHeight
                      : math.max(
                          0,
                          constraints.maxHeight - ExpressiveTokens.space6 * 2,
                        ),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveTokens.space6,
                    ExpressiveTokens.space5,
                    ExpressiveTokens.space6,
                    ExpressiveTokens.space6,
                  ),
                  child: body,
                ),
              ),
            );
            if (compact) {
              return SafeArea(
                top: false,
                child: Align(alignment: Alignment.bottomCenter, child: surface),
              );
            }
            return SafeArea(
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.all(ExpressiveTokens.space6),
                  child: surface,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PanelBody extends StatelessWidget {
  const _PanelBody({
    required this.controller,
    required this.interaction,
    required this.qrSize,
  });

  final SiteInteractionController controller;
  final SiteQrInteraction interaction;
  final double qrSize;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool busy = controller.busy;
    final bool choice = interaction.isChoice;
    final String status = switch (interaction.mode) {
      SiteQrMode.accelerate => '使用${interaction.scanAppLabel} 再扫一次，为当前站源加速。',
      SiteQrMode.input => '使用${interaction.scanAppLabel} 扫码完成当前站源输入。',
      SiteQrMode.login => '使用${interaction.scanAppLabel} 扫码登录当前站源。',
    };
    final String modeLabel = switch (interaction.mode) {
      SiteQrMode.accelerate => '加速',
      SiteQrMode.input => '输入',
      SiteQrMode.login => '登录',
    };
    final bool qrFits = QrCodeView.fits(interaction.qrData);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: ExpressiveTokens.controlHeightMd,
              height: ExpressiveTokens.controlHeightMd,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: colors.primaryContainer,
                shape: AppShape.md,
              ),
              child: GlyphIcon(
                AppGlyphs.qrCode,
                size: ExpressiveTokens.iconMd,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: ExpressiveTokens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      choice ? '选择站源验证方式' : '站源验证',
                      style: AppTextStyle.title2.of(context, emphasized: true),
                    ),
                  ),
                  const SizedBox(height: ExpressiveTokens.space1),
                  Text(
                    choice
                        ? interaction.siteLabel
                        : '${interaction.siteLabel} · ${interaction.providerLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: ExpressiveTokens.space2),
            ExpressiveIconButton(
              icon: const GlyphIcon(
                AppGlyphs.close,
                size: ExpressiveTokens.iconLg,
              ),
              tooltip: '关闭站源验证',
              onPressed: busy ? null : () => unawaited(controller.dismiss()),
            ),
          ],
        ),
        const SizedBox(height: ExpressiveTokens.space4),
        if (choice) ...<Widget>[
          Text(
            '选择任意网盘扫码后即可播放',
            textAlign: TextAlign.center,
            style: AppTextStyle.subheadline.of(context),
          ),
          const SizedBox(height: ExpressiveTokens.space4),
          for (final SiteChoiceOption option
              in interaction.options) ...<Widget>[
            ExpressiveButton(
              variant: ExpressiveButtonVariant.outlined,
              expand: true,
              icon: const GlyphIcon(
                AppGlyphs.qrCode,
                size: ExpressiveTokens.iconSm,
              ),
              label: option.label,
              onPressed: busy
                  ? null
                  : () => unawaited(controller.selectChoice(option.id)),
            ),
            const SizedBox(height: ExpressiveTokens.space2),
          ],
          const SizedBox(height: ExpressiveTokens.space2),
          Text(
            '选择后会继续显示该网盘自己的站源验证二维码；'
            '这不是 MAZHA 的网盘账号授权。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.onSurfaceVariant),
          ),
        ] else ...<Widget>[
          if (qrFits)
            Center(
              child: Container(
                padding: const EdgeInsets.all(ExpressiveTokens.space3),
                decoration: ShapeDecoration(
                  color: colors.surfaceContainerLowest,
                  shape: AppShape.xl,
                ),
                child: Semantics(
                  image: true,
                  label:
                      '${interaction.providerLabel}站源'
                      '$modeLabel'
                      '二维码，请使用对应 APP 扫描',
                  child: ExcludeSemantics(
                    child: QrCodeView(data: interaction.qrData, size: qrSize),
                  ),
                ),
              ),
            )
          else
            Text(
              '二维码内容过长，站源验证暂不可用。',
              textAlign: TextAlign.center,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: colors.error),
            ),
          const SizedBox(height: ExpressiveTokens.space4),
          Text(
            status,
            textAlign: TextAlign.center,
            style: AppTextStyle.subheadline.of(context),
          ),
          const SizedBox(height: ExpressiveTokens.space2),
          Text(
            '这是站源自己的验证，不是 MAZHA 的网盘账号授权。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: ExpressiveTokens.space1),
          Text(
            '扫码无反应时，可在设置里检查 DoH 或 DNS。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.onSurfaceVariant),
          ),
        ],
        if (controller.errorMessage case final String error) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space3),
          DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.errorContainer,
              shape: AppShape.md,
            ),
            child: Padding(
              padding: const EdgeInsets.all(ExpressiveTokens.space3),
              child: Text(
                error,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colors.onErrorContainer),
              ),
            ),
          ),
        ],
        const SizedBox(height: ExpressiveTokens.space5),
        ExpressiveButton(
          variant: ExpressiveButtonVariant.outlined,
          expand: true,
          loading: busy,
          icon: const GlyphIcon(AppGlyphs.close, size: ExpressiveTokens.iconSm),
          label: '关闭',
          onPressed: busy ? null : () => unawaited(controller.dismiss()),
        ),
      ],
    );
  }
}
