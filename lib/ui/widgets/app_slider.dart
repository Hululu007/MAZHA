import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/typography.dart';

/// R1.1 全站统一滑块轨道：圆角胶囊，激活段按 `thumbCenter` 裁剪。
///
/// 设计来源：ImageToolbox 的 `SliderType` 外观（胶囊轨道 + 小圆点刻度），
/// 在 MAZHA 里统一由 `buildAppTheme` 的 `sliderTheme` 应用到全站 Slider。
class AppSliderTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  const AppSliderTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    if (sliderTheme.trackHeight == null || sliderTheme.trackHeight! <= 0) {
      return;
    }
    final Rect rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final Color active = ColorTween(
      begin: sliderTheme.disabledActiveTrackColor,
      end: sliderTheme.activeTrackColor,
    ).evaluate(enableAnimation)!;
    final Color inactive = ColorTween(
      begin: sliderTheme.disabledInactiveTrackColor,
      end: sliderTheme.inactiveTrackColor,
    ).evaluate(enableAnimation)!;
    final Radius radius = Radius.circular(rect.height / 2);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = inactive,
    );
    final double dx = thumbCenter.dx.clamp(rect.left, rect.right).toDouble();
    final Rect activeRect = switch (textDirection) {
      TextDirection.ltr => Rect.fromLTRB(rect.left, rect.top, dx, rect.bottom),
      TextDirection.rtl => Rect.fromLTRB(dx, rect.top, rect.right, rect.bottom),
    };
    if (!activeRect.isEmpty) {
      context.canvas.drawRRect(
        RRect.fromRectAndRadius(activeRect, radius),
        Paint()..color = active,
      );
    }
  }

  @override
  bool get isRounded => true;
}

/// 全站统一的 `SliderThemeData`（由 `buildAppTheme` 注入）。
SliderThemeData appSliderTheme(ColorScheme colorScheme) {
  final Color disabledTrack = colorScheme.onSurface.withValues(alpha: 0.12);
  return SliderThemeData(
    trackHeight: 6,
    activeTrackColor: colorScheme.primary,
    inactiveTrackColor: colorScheme.surfaceContainerHighest,
    secondaryActiveTrackColor: colorScheme.primary.withValues(alpha: 0.5),
    disabledActiveTrackColor: disabledTrack,
    disabledInactiveTrackColor: disabledTrack,
    activeTickMarkColor: colorScheme.onPrimary.withValues(alpha: 0.75),
    inactiveTickMarkColor: colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
    disabledActiveTickMarkColor: disabledTrack,
    disabledInactiveTickMarkColor: disabledTrack,
    thumbColor: colorScheme.primary,
    disabledThumbColor: colorScheme.onSurface.withValues(alpha: 0.28),
    overlayColor: colorScheme.primary.withValues(alpha: 0.14),
    valueIndicatorColor: colorScheme.primary,
    valueIndicatorTextStyle: AppTextStyle.footnote
        .spec(emphasized: true)
        .copyWith(color: colorScheme.onPrimary),
    trackShape: const AppSliderTrackShape(),
    thumbShape: const RoundSliderThumbShape(
      enabledThumbRadius: 10,
      disabledThumbRadius: 8,
      elevation: 0,
      pressedElevation: 0,
    ),
    overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
    tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2),
  );
}

/// 全站统一滑块（R1.1）：
///
/// 在 Material `Slider` 之上补一层「标签 + 当前数值」标题行，
/// 轨道/滑块/刻度的观感由 `buildAppTheme` 里的全局 `sliderTheme` 统一给出，
/// 页面只需要通过本组件使用，不再各自拼 Row + Slider。
class AppSlider extends StatelessWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.minAllowed,
    this.maxAllowed,
    required this.onChanged,
    this.divisions,
    this.label,
    this.valueLabel,
    this.semanticLabel,
  });

  final double value;
  final double min;
  final double max;
  final double? minAllowed;
  final double? maxAllowed;
  final int? divisions;
  final ValueChanged<double>? onChanged;
  final String? label;
  final String? valueLabel;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double lo = minAllowed ?? min;
    final double hi = maxAllowed ?? max;
    final double safe = (lo > hi) ? lo : value.clamp(lo, hi);
    final String shown = valueLabel ?? safe.toStringAsFixed(2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (label != null || valueLabel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label ?? '',
                    style: AppTextStyle.subheadline.of(context),
                  ),
                ),
                if (valueLabel != null)
                  Text(
                    shown,
                    style: AppTextStyle.footnote.of(context).copyWith(
                      color: cs.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        Semantics(
          label: semanticLabel,
          slider: true,
          value: shown,
          child: ExcludeSemantics(
            child: Slider(
              value: safe,
              min: lo,
              max: hi,
              divisions: divisions,
              label: shown,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
