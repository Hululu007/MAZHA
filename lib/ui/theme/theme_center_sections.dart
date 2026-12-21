import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/appearance_r1_strings.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/theme/app_background.dart';
import 'package:m3_catvod/theme/app_background_palettes.dart';
import 'package:m3_catvod/theme/color_tuple.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/theme/color_editor_dialog.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/app_slider.dart';
import 'package:m3_catvod/ui/widgets/choice_menu.dart';
import 'package:m3_catvod/ui/widgets/color_selection_row.dart';
import 'package:m3_catvod/ui/widgets/emoji_catalog.dart';
import 'package:m3_catvod/ui/widgets/segmented_capsule.dart';

/// 统一的设置区块容器（标题 + 图标 + 说明 + 内容）。
///
/// R1 时是 `theme_center_view.dart` 的私有 `_Section`；R1.1 单页化后各分块
/// 拆到本文件，`_Section` 提升为公共 [ThemeSectionCard] 供主题中心复用。
class ThemeSectionCard extends StatelessWidget {
  const ThemeSectionCard({
    super.key,
    required this.title,
    required this.glyph,
    required this.child,
    this.subtitle,
  });

  final String title;
  final Glyph glyph;
  final Widget child;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Material(
      color: SurfaceLevel.card.colorOf(colorScheme),
      borderRadius: AppRadius.all(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GlyphIcon(glyph, size: 18, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyle.headline.of(context, emphasized: true),
                  ),
                ),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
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

/// 一行开关设置（标题 + 说明 + Switch）。
class _SwitchSettingRow extends StatelessWidget {
  const _SwitchSettingRow({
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
    final colorScheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyle.subheadline.of(context)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ),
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

/// 小标题（卡内分组用）。
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyle.caption1
          .of(context)
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    );
  }
}

/// 应用背景渐变/场景预览（与 ImageToolbox AppBackground 的角度语义一致）。
class _BackgroundPreview extends StatelessWidget {
  const _BackgroundPreview({required this.settings});

  final AppBackgroundSettings settings;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final colors = settings.resolveColors();
    final rad = settings.angle * math.pi / 180;
    final alignment = Alignment(math.cos(rad), math.sin(rad));
    return ClipRRect(
      borderRadius: AppRadius.all(12),
      child: SizedBox(
        height: 72,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-alignment.x, -alignment.y),
              end: alignment,
              colors: colors.length == 1
                  ? <Color>[colors.first, colors.first]
                  : colors,
            ),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
        ),
      ),
    );
  }
}

/// ── 主题与配色：配色方案（FlClash 弹出菜单）、配色元组（Simple Variants）、
/// 主题模式、AMOLED 三档、对比度 ─────────────────────────────────────────
class ThemePaletteSection extends ConsumerWidget {
  const ThemePaletteSection({super.key});

  Future<void> _editCustomTuple(
    BuildContext context,
    WidgetRef ref,
    AppearanceSettings settings,
  ) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => ColorEditorDialog(
        initialHex: settings.colorTuple == null
            ? null
            : hexOfColor(settings.colorTuple!.primaryColor),
      ),
    );
    final parsed = result == null ? null : parseHexColor(result);
    if (parsed == null) return;
    final notifier = ref.read(appearanceProvider.notifier);
    final tuple = ColorTuple.fromPrimary(parsed, style: settings.colorStyle);
    notifier.addColorTuple(tuple);
    notifier.setColorTuple(tuple);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    final s = AppStrings.of(context);
    final colorScheme = context.colorScheme;
    final List<ColorTuple> tuples = <ColorTuple>[
      ...kDefaultColorTuples,
      ...settings.colorTuples,
    ];
    final int? selectedPrimary = settings.colorTuple?.primary;
    return ThemeSectionCard(
      title: '主题与配色',
      glyph: AppGlyphs.palette,
      subtitle: '配色方案、配色元组、主题模式与纯黑档位',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Builder(
            builder: (BuildContext anchor) {
              return ChoiceMenuTile<ColorStyle>(
                key: const ValueKey<String>('itb-color-style-tile'),
                label: '配色方案',
                caption: '点击弹出选择菜单，选中即生效',
                valueLabel: settings.colorStyle.label,
                leadingIcon: AppGlyphs.palette,
                onTap: () async {
                  final picked = await showChoiceMenu<ColorStyle>(
                    context: anchor,
                    anchorContext: anchor,
                    options: <ChoiceMenuOption<ColorStyle>>[
                      for (final style in ColorStyle.values)
                        ChoiceMenuOption<ColorStyle>(
                          value: style,
                          label: style.label,
                        ),
                    ],
                    selected: settings.colorStyle,
                    title: '配色方案',
                  );
                  if (picked != null) notifier.setColorStyle(picked);
                },
              );
            },
          ),
          const SizedBox(height: 10),
          const _GroupLabel('配色元组'),
          const SizedBox(height: 6),
          AppColorSelectionRow(
            colors: <int>[for (final tuple in tuples) tuple.primary],
            selected: selectedPrimary,
            onSelected: (int primary) {
              if (primary == selectedPrimary) {
                notifier.setColorTuple(null);
                return;
              }
              final matched = tuples.firstWhere(
                (ColorTuple tuple) => tuple.primary == primary,
                orElse: () => tuples.first,
              );
              notifier.setColorTuple(matched);
            },
            onAdd: () => _editCustomTuple(context, ref, settings),
          ),
          if (settings.colorTuple != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '当前元组主色 ${hexOfColor(settings.colorTuple!.primaryColor)}',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                  ExpressiveButton(
                    variant: ExpressiveButtonVariant.text,
                    size: ExpressiveButtonSize.small,
                    label: '清除元组',
                    onPressed: () => notifier.setColorTuple(null),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          const _GroupLabel('主题模式'),
          const SizedBox(height: 8),
          CapsuleSegmented<ThemeMode>(
            values: const <ThemeMode>[
              ThemeMode.light,
              ThemeMode.dark,
              ThemeMode.system,
            ],
            labels: <String>[
              s.id('appearance.modeLight'),
              s.id('appearance.modeDark'),
              s.id('appearance.modeAuto'),
            ],
            selected: settings.themeMode,
            onChanged: notifier.setThemeMode,
          ),
          const SizedBox(height: 14),
          const _GroupLabel('纯黑模式（AMOLED）'),
          const SizedBox(height: 8),
          CapsuleSegmented<int>(
            key: const ValueKey<String>('amoled-level-segmented'),
            values: const <int>[0, 1, 2],
            labels: <String>[
              appearanceR1String(s, 'amoled.off'),
              appearanceR1String(s, 'amoled.standard'),
              appearanceR1String(s, 'amoled.extended'),
            ],
            selected: settings.amoledLevel,
            onChanged: notifier.setAmoledLevel,
          ),
          const SizedBox(height: 6),
          Text(
            appearanceR1String(s, 'amoled.subtitle'),
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          AppSlider(
            label: '对比度',
            value: settings.contrastLevel,
            min: -1,
            max: 1,
            divisions: 20,
            valueLabel: '${(settings.contrastLevel * 100).round()}%',
            onChanged: notifier.setContrastLevel,
          ),
        ],
      ),
    );
  }
}

/// ── 颜色来源：系统动态取色、图片取色（Image Monet）、Emoji 主色 ───────────
class ThemeColorSourcesSection extends ConsumerWidget {
  const ThemeColorSourcesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    final int emojiIndex =
        (settings.selectedEmojiIndex ?? 0).clamp(0, kEmojiPrimaryOptions.length - 1);
    final EmojiPrimaryOption emoji = kEmojiPrimaryOptions[emojiIndex];
    return ThemeSectionCard(
      title: '颜色来源',
      glyph: AppGlyphs.eyedropper,
      subtitle: '动态取色与 Emoji 主色会优先于配色方案的基础主色',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SwitchSettingRow(
            title: '系统动态取色',
            subtitle: '跟随系统壁纸（Material You）',
            value: settings.dynamicColors,
            onChanged: notifier.setDynamicColors,
          ),
          _SwitchSettingRow(
            title: '图片取色（Image Monet）',
            subtitle: '从已加载的海报中提取主色',
            value: settings.allowImageMonet,
            onChanged: notifier.setAllowImageMonet,
          ),
          const SizedBox(height: 6),
          Builder(
            builder: (BuildContext anchor) {
              return ChoiceMenuTile<int>(
                label: 'Emoji 主色',
                caption: settings.useEmojiAsPrimaryColor
                    ? '当前：${emoji.emoji}'
                    : '点击打开 Emoji 选择器（分类 / 搜索 / 网格）',
                valueLabel: settings.useEmojiAsPrimaryColor ? emoji.emoji : '未启用',
                previewColor:
                    settings.useEmojiAsPrimaryColor ? emoji.argb : null,
                leadingIcon: AppGlyphs.palette,
                onTap: () async {
                  final int? picked = await showEmojiPrimaryPicker(
                    anchor,
                    selectedIndex: emojiIndex,
                  );
                  if (picked == null) return;
                  notifier.setSelectedEmojiIndex(picked);
                  notifier.setUseEmojiAsPrimaryColor(true);
                },
              );
            },
          ),
          _SwitchSettingRow(
            title: '使用 Emoji 作为主色',
            subtitle: '关闭后回退到配色方案',
            value: settings.useEmojiAsPrimaryColor,
            onChanged: (bool value) {
              if (value && settings.selectedEmojiIndex == null) {
                notifier.setSelectedEmojiIndex(emojiIndex);
              }
              notifier.setUseEmojiAsPrimaryColor(value);
            },
          ),
        ],
      ),
    );
  }
}

/// ── 可访问性：色盲模拟（与 AMOLED 同一胶囊选项组件，横向可滚动）＋反色 ────
class ThemeAccessibilitySection extends ConsumerWidget {
  const ThemeAccessibilitySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    return ThemeSectionCard(
      title: '可访问性',
      glyph: AppGlyphs.eye,
      subtitle: '色盲模拟与反色主题',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _GroupLabel('色盲模拟'),
          const SizedBox(height: 8),
          CapsuleSegmented<ColorBlindType?>(
            key: const ValueKey<String>('color-blind-segmented'),
            scrollable: true,
            values: <ColorBlindType?>[null, ...ColorBlindType.values],
            labels: <String>[
              '关闭',
              for (final ColorBlindType type in ColorBlindType.values)
                type.label,
            ],
            selected: settings.colorBlindType,
            onChanged: notifier.setColorBlindType,
          ),
          const SizedBox(height: 10),
          _SwitchSettingRow(
            title: '反色主题',
            subtitle: '交换明暗与颜色阶',
            value: settings.invertColors,
            onChanged: notifier.setInvertColors,
          ),
        ],
      ),
    );
  }
}

/// ── 应用背景：R1 的 AppBackground 系统（启用 / 模式 / 渐变预设 / 角度 /
/// 透明度 / 模糊 / 用背景取色）──────────────────────────────────────────
class ThemeBackgroundSection extends ConsumerWidget {
  const ThemeBackgroundSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    final bg = settings.appBackground;
    return ThemeSectionCard(
      title: '应用背景',
      glyph: AppGlyphs.liquidGlass,
      subtitle: 'ImageToolbox AppBackground：渐变 / 场景 / 透明度 / 模糊',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SwitchSettingRow(
            title: '启用应用背景',
            subtitle: bg.enabled ? null : '开启后所有页面表面会透出背景',
            value: bg.enabled,
            onChanged: (bool value) =>
                notifier.setAppBackground(bg.copyWith(enabled: value)),
          ),
          if (bg.enabled) ...[
            const SizedBox(height: 10),
            CapsuleSegmented<AppBackgroundMode>(
              values: AppBackgroundMode.values,
              labels: <String>[
                for (final mode in AppBackgroundMode.values) mode.label,
              ],
              selected: bg.mode,
              onChanged: (AppBackgroundMode mode) =>
                  notifier.setAppBackground(bg.copyWith(mode: mode)),
            ),
            const SizedBox(height: 12),
            _BackgroundPreview(settings: bg),
            const SizedBox(height: 12),
            if (bg.mode == AppBackgroundMode.gradient)
              Builder(
                builder: (BuildContext anchor) {
                  return ChoiceMenuTile<String>(
                    label: '渐变预设',
                    valueLabel: bg.gradient,
                    leadingIcon: AppGlyphs.palette,
                    onTap: () async {
                      final String? picked = await showChoiceMenu<String>(
                        context: anchor,
                        anchorContext: anchor,
                        options: <ChoiceMenuOption<String>>[
                          for (final String name in kBackgroundGradientNames)
                            ChoiceMenuOption<String>(value: name, label: name),
                        ],
                        selected: bg.gradient,
                        title: '渐变预设',
                      );
                      if (picked != null) {
                        notifier.setAppBackground(bg.copyWith(gradient: picked));
                      }
                    },
                  );
                },
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final AppBackgroundScene scene
                      in AppBackgroundScene.values)
                    ExpressiveChip(
                      label: scene.label,
                      role: ExpressiveChipRole.choice,
                      selected: bg.scene == scene,
                      onTap: () => notifier.setAppBackground(
                        bg.copyWith(scene: scene),
                      ),
                    ),
                ],
              ),
            if (bg.mode == AppBackgroundMode.gradient) ...[
              const SizedBox(height: 8),
              AppSlider(
                label: '渐变角度',
                value: bg.angle,
                min: 0,
                max: 360,
                divisions: 24,
                valueLabel: '${bg.angle.round()}°',
                onChanged: (double value) =>
                    notifier.setAppBackground(bg.copyWith(angle: value)),
              ),
            ],
            AppSlider(
              label: '透明度',
              value: bg.transparency,
              min: 0,
              max: 1,
              divisions: 20,
              valueLabel: bg.transparency.toStringAsFixed(2),
              onChanged: (double value) => notifier.setAppBackground(
                bg.copyWith(transparency: value),
              ),
            ),
            AppSlider(
              label: '模糊半径',
              value: bg.blurRadius,
              min: 0,
              max: 32,
              divisions: 32,
              valueLabel: bg.blurRadius.round().toString(),
              onChanged: (double value) =>
                  notifier.setAppBackground(bg.copyWith(blurRadius: value)),
            ),
            _SwitchSettingRow(
              title: '用背景取色作为主题主色',
              value: bg.useBackgroundColors,
              onChanged: (bool value) => notifier.setAppBackground(
                bg.copyWith(useBackgroundColors: value),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// ── 边框与阴影、主屏标题、主题库 ─────────────────────────────────────────
class ThemeDetailsSection extends ConsumerWidget {
  const ThemeDetailsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    final colorScheme = context.colorScheme;
    return ThemeSectionCard(
      title: '边框、阴影与主题库',
      glyph: AppGlyphs.layers,
      subtitle: '边框厚度 · 阴影开关 · 主屏标题 · 已保存主题',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSlider(
            label: '边框厚度',
            value: settings.borderWidth,
            min: 0,
            max: 1.5,
            divisions: 15,
            valueLabel: '${settings.borderWidth.toStringAsFixed(1)} dp',
            onChanged: notifier.setBorderWidth,
          ),
          _SwitchSettingRow(
            title: '容器阴影',
            value: settings.shadowContainer,
            onChanged: notifier.setShadowContainer,
          ),
          _SwitchSettingRow(
            title: '应用栏阴影',
            value: settings.shadowAppBar,
            onChanged: notifier.setShadowAppBar,
          ),
          _SwitchSettingRow(
            title: '按钮阴影',
            value: settings.shadowButton,
            onChanged: notifier.setShadowButton,
          ),
          _SwitchSettingRow(
            title: '悬浮按钮（FAB）阴影',
            value: settings.shadowFab,
            onChanged: notifier.setShadowFab,
          ),
          _SwitchSettingRow(
            title: '开关阴影',
            subtitle: '以自定义 Token 记录，供后续组件消费',
            value: settings.shadowSwitch,
            onChanged: notifier.setShadowSwitch,
          ),
          _SwitchSettingRow(
            title: '滑块阴影',
            value: settings.shadowSlider,
            onChanged: notifier.setShadowSlider,
          ),
          const SizedBox(height: 12),
          const _GroupLabel('主屏标题'),
          const SizedBox(height: 6),
          _MainTitleField(
            value: settings.mainScreenTitle,
            onChanged: notifier.setMainScreenTitle,
          ),
          const SizedBox(height: 12),
          const _GroupLabel('主题库'),
          const SizedBox(height: 6),
          _ThemeLibrary(settings: settings),
          if (settings.savedThemes.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '尚未保存主题',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThemeLibrary extends ConsumerStatefulWidget {
  const _ThemeLibrary({required this.settings});

  final AppearanceSettings settings;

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
    final notifier = ref.read(appearanceProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                maxLength: 24,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: '主题名称',
                  isDense: true,
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 10),
            ExpressiveButton(
              label: '保存',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () {
                      notifier.saveAppTheme(_name.text.trim());
                      _name.clear();
                      setState(() {});
                    },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final SavedAppTheme theme in widget.settings.savedThemes)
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

/// 主屏标题输入框：保持与 `settings.mainScreenTitle` 同步。
class _MainTitleField extends StatefulWidget {
  const _MainTitleField({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  State<_MainTitleField> createState() => _MainTitleFieldState();
}

class _MainTitleFieldState extends State<_MainTitleField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value ?? '');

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
      maxLength: 24,
      onChanged: widget.onChanged,
      decoration: const InputDecoration(
        labelText: '页面标题',
        hintText: '我的',
        isDense: true,
        counterText: '',
      ),
    );
  }
}
