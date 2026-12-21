import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/theme/app_background.dart';
import 'package:m3_catvod/theme/app_background_palettes.dart';
import 'package:m3_catvod/theme/color_tuple.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/theme/color_editor_dialog.dart';
import 'package:m3_catvod/ui/theme/theme_preview.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/glass.dart';
import 'package:m3_catvod/ui/widgets/segmented_capsule.dart';
import 'package:material_ui/material_ui.dart';

/// 「自定义外观」—— 把 ImageToolbox 设置里的 Customization 视觉系统
/// （配色方案 / 六槽配色元组 / 对比度 / 反色 / 色盲模拟 / emoji 主色 /
/// 动态取色 · 图片取色 / 应用背景 / 图标形状 / 边框 · 阴影 / 主屏标题 /
/// 主题库）接进 MAZHA 现有外观入口。
///
/// 所有开关都作用在 [appearanceProvider] 这唯一状态源上，改完立即全站生效
/// 并写入 SharedPreferences（`appearance_settings`）。页面只承载设置项，
/// 不改动任何既有页面结构或业务功能。
class ThemeCustomizationView extends ConsumerWidget {
  const ThemeCustomizationView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppearanceSettings settings = ref.watch(appearanceProvider);
    final AppearanceNotifier notifier = ref.read(appearanceProvider.notifier);
    final ColorScheme cs = Theme.of(context).colorScheme;
    final AppBackgroundSettings bg = settings.appBackground;

    return Scaffold(
      backgroundColor: SurfaceLevel.page.colorOf(cs),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(
                children: <Widget>[
                  GlassIconButton(
                    glyph: AppGlyphs.arrowBack,
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '自定义外观',
                      style: AppTextStyle.pageTitle.of(context, emphasized: true),
                    ),
                  ),
                  GlassIconButton(
                    glyph: AppGlyphs.reset,
                    tooltip: '恢复默认',
                    onPressed: notifier.reset,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
                children: <Widget>[
                  const ThemeLivePreview(),
                  const SizedBox(height: 16),

                  // ── 配色方案（9 种 PaletteStyle）──────────────────────────
                  _Card(
                    title: '配色方案',
                    glyph: AppGlyphs.palette,
                    subtitle: '9 种 Material 3 动态方案（ImageToolbox PaletteStyle）',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final ColorStyle style in ColorStyle.values)
                          ExpressiveChip(
                            key: ValueKey<String>('itb-color-style-${style.name}'),
                            label: style.label,
                            selected: settings.colorStyle == style,
                            onTap: () => notifier.setColorStyle(style),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 配色元组（16 默认 + 自定义）────────────────────────────
                  _Card(
                    title: '配色元组',
                    glyph: AppGlyphs.paintbrush,
                    subtitle: '16 个默认预设与自定义六槽颜色（点选即成为主题种子）',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            for (int i = 0; i < kDefaultColorTuples.length; i++)
                              _TupleSwatch(
                                key: ValueKey<String>('itb-tuple-default-$i'),
                                tuple: kDefaultColorTuples[i],
                                label: '默认配色 ${i + 1}',
                                selected: settings.colorTuple == kDefaultColorTuples[i],
                                onTap: () => notifier.setColorTuple(kDefaultColorTuples[i]),
                              ),
                            for (int i = 0; i < settings.colorTuples.length; i++)
                              _TupleSwatch(
                                key: ValueKey<String>('itb-tuple-custom-$i'),
                                tuple: settings.colorTuples[i],
                                label: '自定义配色 ${i + 1}（长按删除）',
                                selected: settings.colorTuple == settings.colorTuples[i],
                                onTap: () => notifier.setColorTuple(settings.colorTuples[i]),
                                onLongPress: () => notifier.removeColorTuple(settings.colorTuples[i]),
                              ),
                            _AddTupleSwatch(
                              initialSeed: settings.colorTuple?.primary ??
                                  settings.effectivePrimaryColor,
                              onPicked: (ColorTuple tuple) {
                                notifier.addColorTuple(tuple);
                                notifier.setColorTuple(tuple);
                              },
                            ),
                          ],
                        ),
                        if (settings.colorTuple != null) ...<Widget>[
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  '当前元组主色 ${hexOfColor(settings.colorTuple!.primaryColor)}',
                                  style: AppTextStyle.caption1.of(context).copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              ExpressiveButton(
                                label: '清除元组',
                                variant: ExpressiveButtonVariant.text,
                                size: ExpressiveButtonSize.small,
                                onPressed: () => notifier.setColorTuple(null),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 对比度 ────────────────────────────────────────────────
                  _Card(
                    title: '对比度',
                    glyph: AppGlyphs.sliders,
                    subtitle: '对比度档位 −1 ~ 1（0 为 Material 默认）',
                    child: _SliderRow(
                      label: '对比度',
                      value: settings.contrastLevel,
                      min: -1,
                      max: 1,
                      divisions: 20,
                      valueText: settings.contrastLevel.toStringAsFixed(2),
                      onChanged: notifier.setContrastLevel,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 可访问性：反色 + 色盲模拟 ───────────────────────────────
                  _Card(
                    title: '可访问性',
                    glyph: AppGlyphs.eyedropper,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _SwitchRow(
                          title: '反色主题',
                          subtitle: '对所有颜色做反色；系统动态取色开启时不生效',
                          value: settings.invertColors,
                          onChanged: notifier.setInvertColors,
                        ),
                        const SizedBox(height: 8),
                        Text('色盲模拟', style: AppTextStyle.subheadline.of(context)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            ExpressiveChip(
                              label: '关闭',
                              selected: settings.colorBlindType == null,
                              onTap: () => notifier.setColorBlindType(null),
                            ),
                            for (final ColorBlindType type in ColorBlindType.values)
                              ExpressiveChip(
                                key: ValueKey<String>('itb-color-blind-${type.name}'),
                                label: type.label,
                                selected: settings.colorBlindType == type,
                                onTap: () => notifier.setColorBlindType(
                                  settings.colorBlindType == type ? null : type,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── Emoji 主色 ─────────────────────────────────────────────
                  _Card(
                    title: 'Emoji 主色',
                    glyph: AppGlyphs.star,
                    subtitle: '选一个 emoji 的颜色作为主题主色种子（ImageToolbox 同款）',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _SwitchRow(
                          title: '使用 Emoji 作为主色',
                          value: settings.useEmojiAsPrimaryColor,
                          onChanged: notifier.setUseEmojiAsPrimaryColor,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (int i = 0; i < kEmojiPrimaries.length; i++)
                              ExpressiveChip(
                                key: ValueKey<String>('itb-emoji-$i'),
                                label: kEmojiPrimaries[i].emoji,
                                selected: settings.useEmojiAsPrimaryColor &&
                                    settings.selectedEmojiIndex == i,
                                onTap: () {
                                  notifier.setSelectedEmojiIndex(i);
                                  notifier.setUseEmojiAsPrimaryColor(true);
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 动态取色 ───────────────────────────────────────────────
                  _Card(
                    title: '动态取色',
                    glyph: AppGlyphs.bolt,
                    subtitle: 'Android 12+ 系统 Material You 与图片取色',
                    child: Column(
                      children: <Widget>[
                        _SwitchRow(
                          title: '系统动态取色（Material You）',
                          subtitle: '跟随壁纸；开启后忽略手动配色元组与主色',
                          value: settings.dynamicColors,
                          onChanged: notifier.setDynamicColors,
                        ),
                        _SwitchRow(
                          title: '图片取色（Image Monet）',
                          subtitle: '用海报提取到的主色作为主题种子；关闭系统动态色时生效',
                          value: settings.allowImageMonet,
                          onChanged: notifier.setAllowImageMonet,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 应用背景 ───────────────────────────────────────────────
                  _Card(
                    title: '应用背景',
                    glyph: AppGlyphs.blur,
                    subtitle: '渐变或内置场景铺在界面底层；支持透明度、模糊与背景取色',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _SwitchRow(
                          title: '启用应用背景',
                          value: bg.enabled,
                          onChanged: (bool value) =>
                              notifier.setAppBackground(bg.copyWith(enabled: value)),
                        ),
                        if (bg.enabled) ...<Widget>[
                          const SizedBox(height: 8),
                          CapsuleSegmented<AppBackgroundMode>(
                            values: AppBackgroundMode.values,
                            labels: <String>[
                              for (final AppBackgroundMode mode in AppBackgroundMode.values)
                                mode.label,
                            ],
                            selected: bg.mode,
                            onChanged: (AppBackgroundMode mode) =>
                                notifier.setAppBackground(bg.copyWith(mode: mode)),
                          ),
                          const SizedBox(height: 12),
                          _BackgroundPreview(settings: bg),
                          const SizedBox(height: 12),
                          if (bg.mode == AppBackgroundMode.gradient) ...<Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: ShapeDecoration(
                                color: cs.surfaceContainerHighest,
                                shape: AppShape.all(12),
                              ),
                              child: DropdownButton<String>(
                                value: kBackgroundGradientPalettes.containsKey(bg.gradient)
                                    ? bg.gradient
                                    : 'Classic',
                                isExpanded: true,
                                menuMaxHeight: 360,
                                underline: const SizedBox.shrink(),
                                items: <DropdownMenuItem<String>>[
                                  for (final String name in kBackgroundGradientNames)
                                    DropdownMenuItem<String>(
                                      value: name,
                                      child: Text(name, overflow: TextOverflow.ellipsis),
                                    ),
                                ],
                                onChanged: (String? value) {
                                  if (value != null) {
                                    notifier.setAppBackground(bg.copyWith(gradient: value));
                                  }
                                },
                              ),
                            ),
                            const SizedBox(height: 8),
                            _SliderRow(
                              label: '渐变角度',
                              value: bg.angle,
                              min: 0,
                              max: 360,
                              divisions: 24,
                              valueText: '${bg.angle.round()}°',
                              onChanged: (double value) =>
                                  notifier.setAppBackground(bg.copyWith(angle: value)),
                            ),
                          ] else ...<Widget>[
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: <Widget>[
                                for (final AppBackgroundScene scene in AppBackgroundScene.values)
                                  ExpressiveChip(
                                    label: scene.label,
                                    selected: bg.scene == scene,
                                    onTap: () => notifier.setAppBackground(
                                      bg.copyWith(scene: scene),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          _SliderRow(
                            label: '透明度',
                            value: bg.transparency,
                            min: 0,
                            max: 1,
                            divisions: 20,
                            valueText: bg.transparency.toStringAsFixed(2),
                            onChanged: (double value) =>
                                notifier.setAppBackground(bg.copyWith(transparency: value)),
                          ),
                          _SliderRow(
                            label: '模糊半径',
                            value: bg.blurRadius,
                            min: 0,
                            max: 32,
                            divisions: 32,
                            valueText: bg.blurRadius.round().toString(),
                            onChanged: (double value) =>
                                notifier.setAppBackground(bg.copyWith(blurRadius: value)),
                          ),
                          _SwitchRow(
                            title: '用背景取色作为主题主色',
                            subtitle: '以背景第一个色标作为种子（系统动态取色开启时让位）',
                            value: bg.useBackgroundColors,
                            onChanged: (bool value) => notifier.setAppBackground(
                              bg.copyWith(useBackgroundColors: value),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 图标形状 ───────────────────────────────────────────────
                  _Card(
                    title: '图标形状',
                    glyph: AppGlyphs.iconTile,
                    subtitle: '入口/图标的容器形状（ImageToolbox IconShape 适配）',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final AppIconShape shape in AppIconShape.values)
                          ExpressiveChip(
                            key: ValueKey<String>('itb-icon-shape-${shape.name}'),
                            label: shape.label,
                            selected: settings.iconShape == shape,
                            onTap: () => notifier.setIconShape(shape),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 边框与阴影 ─────────────────────────────────────────────
                  _Card(
                    title: '边框与阴影',
                    glyph: AppGlyphs.layers,
                    subtitle: '容器描边宽度与各组件的投影（ImageToolbox BorderThickness / Shadows）',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _SliderRow(
                          label: '边框厚度',
                          value: settings.borderWidth,
                          min: 0,
                          max: 1.5,
                          divisions: 15,
                          valueText: '${settings.borderWidth.toStringAsFixed(1)} dp',
                          onChanged: notifier.setBorderWidth,
                        ),
                        const SizedBox(height: 4),
                        _SwitchRow(
                          title: '容器阴影',
                          value: settings.shadowContainer,
                          onChanged: notifier.setShadowContainer,
                        ),
                        _SwitchRow(
                          title: '应用栏阴影',
                          value: settings.shadowAppBar,
                          onChanged: notifier.setShadowAppBar,
                        ),
                        _SwitchRow(
                          title: '按钮阴影',
                          value: settings.shadowButton,
                          onChanged: notifier.setShadowButton,
                        ),
                        _SwitchRow(
                          title: '悬浮按钮（FAB）阴影',
                          value: settings.shadowFab,
                          onChanged: notifier.setShadowFab,
                        ),
                        _SwitchRow(
                          title: '开关阴影',
                          subtitle: '以自定义 Token 记录，供后续组件消费',
                          value: settings.shadowSwitch,
                          onChanged: notifier.setShadowSwitch,
                        ),
                        _SwitchRow(
                          title: '滑块阴影',
                          subtitle: '以自定义 Token 记录，供后续组件消费',
                          value: settings.shadowSlider,
                          onChanged: notifier.setShadowSlider,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 主屏标题 ───────────────────────────────────────────────
                  _Card(
                    title: '主屏标题',
                    glyph: AppGlyphs.compose,
                    subtitle: '覆盖「我的」页面标题（留空使用默认「我的」）',
                    child: _MainTitleField(
                      value: settings.mainScreenTitle,
                      onChanged: (String text) => notifier.setMainScreenTitle(text),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 主题库 ────────────────────────────────────────────────
                  const _Card(
                    title: '主题库',
                    glyph: AppGlyphs.rulePresets,
                    subtitle: '保存/应用/删除外观快照（ImageToolbox SavedThemes）',
                    child: _ThemeLibrary(),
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

/// 设置区块容器（与外观页 `_Section` 同一视觉语言）。
class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.glyph,
    required this.child,
    this.subtitle,
  });

  final String title;
  final Glyph glyph;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Material(
      color: SurfaceLevel.card.colorOf(cs),
      borderRadius: AppRadius.all(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                GlyphIcon(glyph, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyle.headline.of(context, emphasized: true),
                  ),
                ),
              ],
            ),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: AppTextStyle.caption1.of(context).copyWith(color: cs.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: AppTextStyle.subheadline.of(context)),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: AppTextStyle.caption1.of(context).copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.valueText,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? valueText;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(label, style: AppTextStyle.subheadline.of(context)),
            ),
            Text(
              valueText ?? value.toStringAsFixed(2),
              style: AppTextStyle.footnote.of(context).copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// 配色元组色块（主色/副色/第三色渐变预览）。
class _TupleSwatch extends StatelessWidget {
  const _TupleSwatch({
    super.key,
    required this.tuple,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final ColorTuple tuple;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final List<Color> colors = <Color>[
      for (final int value in tuple.previewColors) Color(value),
    ];
    final Color last = colors.isEmpty ? cs.primary : colors.last;
    final bool dark = ThemeData.estimateBrightnessForColor(last) == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: AppRadius.all(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors.length == 1 ? <Color>[colors.first, colors.first] : colors,
            ),
            border: Border.all(
              color: selected ? cs.onSurface : cs.outlineVariant,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: selected
              ? Center(
                  child: Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: dark ? Colors.white : Colors.black,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// 添加自定义配色元组（用 ColorEditorDialog 选主色，其余槽位按 ITB 规则派生）。
class _AddTupleSwatch extends ConsumerWidget {
  const _AddTupleSwatch({required this.initialSeed, required this.onPicked});

  final int initialSeed;
  final ValueChanged<ColorTuple> onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '添加自定义配色',
      child: GestureDetector(
        onTap: () async {
          final String? result = await showDialog<String>(
            context: context,
            builder: (BuildContext dialogContext) => ColorEditorDialog(
              initialHex: hexOfColor(colorOfInt(initialSeed)),
            ),
          );
          if (!context.mounted) {
            return;
          }
          final int? parsed = result == null ? null : parseHexColor(result);
          if (parsed == null) {
            return;
          }
          final ColorStyle style = ref.read(appearanceProvider).colorStyle;
          onPicked(ColorTuple.fromPrimary(parsed, style: style));
        },
        child: Container(
          width: 42,
          height: 42,
          decoration: ShapeDecoration(
            shape: AppShape.all(14),
            color: cs.surfaceContainerHighest,
          ),
          child: Center(
            child: GlyphIcon(AppGlyphs.add, size: 18, color: cs.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

/// 背景预览条（用当前设置画出真实渐变 + 角度）。
class _BackgroundPreview extends StatelessWidget {
  const _BackgroundPreview({required this.settings});

  final AppBackgroundSettings settings;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final List<Color> colors = settings.resolveColors();
    final double rad = settings.angle * math.pi / 180;
    final Alignment direction = Alignment(math.cos(rad), math.sin(rad));
    return ClipRRect(
      borderRadius: AppRadius.all(12),
      child: SizedBox(
        height: 72,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-direction.x, -direction.y),
              end: direction,
              colors: colors.length == 1 ? <Color>[colors.first, colors.first] : colors,
            ),
            border: Border.all(color: cs.outlineVariant),
          ),
        ),
      ),
    );
  }
}

/// 主屏标题输入（外部值变化时同步；输入即保存到 appearanceProvider）。
class _MainTitleField extends StatefulWidget {
  const _MainTitleField({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String> onChanged;

  @override
  State<_MainTitleField> createState() => _MainTitleFieldState();
}

class _MainTitleFieldState extends State<_MainTitleField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value ?? '');
  }

  @override
  void didUpdateWidget(covariant _MainTitleField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String next = widget.value ?? '';
    if (next != (oldWidget.value ?? '') && next != _controller.text) {
      _controller.text = next;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      onChanged: widget.onChanged,
      maxLength: 24,
      decoration: const InputDecoration(
        labelText: '页面标题',
        hintText: '我的',
        isDense: true,
        counterText: '',
      ),
    );
  }
}

/// 主题库：输入名称保存当前外观快照；点标签应用、点 × 删除。
class _ThemeLibrary extends ConsumerStatefulWidget {
  const _ThemeLibrary();

  @override
  ConsumerState<_ThemeLibrary> createState() => _ThemeLibraryState();
}

class _ThemeLibraryState extends ConsumerState<_ThemeLibrary> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppearanceSettings settings = ref.watch(appearanceProvider);
    final AppearanceNotifier notifier = ref.read(appearanceProvider.notifier);
    final ColorScheme cs = Theme.of(context).colorScheme;
    final String trimmed = _name.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _name,
                maxLength: 24,
                decoration: const InputDecoration(
                  labelText: '主题名称',
                  isDense: true,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            ExpressiveButton(
              label: '保存',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: trimmed.isEmpty
                  ? null
                  : () {
                      notifier.saveAppTheme(trimmed);
                      _name.clear();
                      setState(() {});
                    },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (settings.savedThemes.isEmpty)
          Text(
            '尚未保存主题',
            style: AppTextStyle.caption1.of(context).copyWith(color: cs.onSurfaceVariant),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final SavedAppTheme theme in settings.savedThemes)
                ExpressiveChip(
                  key: ValueKey<String>('itb-saved-theme-${theme.id}'),
                  label: theme.name,
                  role: ExpressiveChipRole.input,
                  onTap: () => notifier.applyAppTheme(theme.id),
                  onRemove: () => notifier.deleteAppTheme(theme.id),
                ),
            ],
          ),
      ],
    );
  }
}
