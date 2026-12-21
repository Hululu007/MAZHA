import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/appearance_r1_strings.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/widgets/glass.dart';
import 'package:m3_catvod/ui/widgets/segmented_capsule.dart';
import 'package:m3_catvod/ui/theme/liquid_glass_picker.dart';
import 'package:m3_catvod/ui/theme/theme_center_sections.dart';
import 'package:m3_catvod/ui/theme/theme_preview.dart';
import 'package:m3_catvod/ui/settings/diag_section.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/widgets/app_slider.dart';
import 'package:m3_catvod/ui/widgets/choice_menu.dart';
import 'package:material_ui/material_ui.dart';

/// 外观中心（R1.1 单页化）：
///
/// 所有外观能力都在本页直接承载，不再跳转「自定义外观」二级页面。
/// 分组顺序：实时预览 → 主题与配色（配色方案弹出菜单 + 配色元组 +
/// 主题模式 + AMOLED 三档 + 对比度）→ 颜色来源（动态取色 / 图片取色 /
/// Emoji 主色）→ 可访问性（色盲胶囊 + 反色）→ 图标形状 → 应用背景 →
/// 边框阴影与主题库 → 导航栏样式 → 切换动画 → 液态玻璃 → 导航栏自定义 →
/// 字体（弹出菜单）→ 文字大小 → 诊断 → 当前风格页脚。
///
/// 每一项都直接驱动 appearanceProvider，改完立刻全站生效并落盘。
class ThemeCenterView extends ConsumerWidget {
  const ThemeCenterView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    final colorScheme = context.colorScheme;
    final s = AppStrings.of(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(
                children: [
                  GlassIconButton(
                    glyph: AppGlyphs.arrowBack,
                    tooltip: AppStrings.of(context).id('common.back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      AppStrings.of(context).id('appearance.toolAppearance'),
                      style: AppTextStyle.pageTitle.of(context, emphasized: true),
                    ),
                  ),
                  GlassIconButton(
                    glyph: AppGlyphs.reset,
                    tooltip: AppStrings.of(context).id('appearance.reset'),
                    onPressed: notifier.reset,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                children: [
                  const ThemeLivePreview(),
                  const SizedBox(height: 16),

                  // 主题与配色：配色方案弹出菜单、配色元组、主题模式、AMOLED、对比度
                  const ThemePaletteSection(),
                  const SizedBox(height: 16),

                  // 颜色来源：动态取色、图片取色、Emoji 主色
                  const ThemeColorSourcesSection(),
                  const SizedBox(height: 16),

                  // 可访问性：色盲模拟、反色主题
                  const ThemeAccessibilitySection(),
                  const SizedBox(height: 16),

                  // 应用背景（R1 的 AppBackground 系统）
                  const ThemeBackgroundSection(),
                  const SizedBox(height: 16),

                  // 图标形状（Simple Variants 风格选项）
                  ThemeSectionCard(
                    title: appearanceR1String(s, 'itb.iconShape'),
                    glyph: AppGlyphs.iconTile,
                    subtitle: appearanceR1String(s, 'itb.iconShapeSubtitle'),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final shape in AppIconShape.values)
                          ExpressiveChip(
                            key: ValueKey<String>('itb-icon-shape-${shape.name}'),
                            label: shape.label,
                            role: ExpressiveChipRole.choice,
                            selected: settings.iconShape == shape,
                            onTap: () => notifier.setIconShape(shape),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 边框与阴影、主屏标题、主题库
                  const ThemeDetailsSection(),
                  const SizedBox(height: 16),

                  // 导航栏样式
                  ThemeSectionCard(
                    title: AppStrings.of(context).id('appearance.navStyle'),
                    glyph: AppGlyphs.dashboard,
                    subtitle: AppStrings.of(context).id('appearance.navFloatHint'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        CapsuleSegmented<NavigationBarStyle>(
                          values: NavigationBarStyle.values,
                          labels: <String>[
                            for (final style in NavigationBarStyle.values) style.label,
                          ],
                          selected: settings.navigationBarStyle,
                          onChanged: notifier.setNavigationBarStyle,
                        ),
                        if (ref.watch(innerDisplayProvider)) ...[
                          const SizedBox(height: 10),
                          CapsuleSegmented<String>(
                            values: <String>['vertical', 'horizontal'],
                            labels: <String>[
                              AppStrings.of(context).id('appearance.navVertical'),
                              AppStrings.of(context).id('appearance.navHorizontal'),
                            ],
                            selected: settings.navMode,
                            onChanged: notifier.setNavMode,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 切换动画
                  ThemeSectionCard(
                    title: AppStrings.of(context).id('appearance.switchMotion'),
                    glyph: AppGlyphs.motion,
                    subtitle: AppStrings.of(context).id('appearance.pageSwitch'),
                    child: CapsuleSegmented<TabAnimation>(
                      values: TabAnimation.values,
                      labels: <String>[
                        for (final animation in TabAnimation.values) animation.label,
                      ],
                      selected: settings.tabAnimation,
                      onChanged: notifier.setTabAnimation,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 液态玻璃
                  ThemeSectionCard(
                    title: AppStrings.of(context).id('appearance.liquidGlass'),
                    glyph: AppGlyphs.liquidGlass,
                    subtitle: AppStrings.of(context).id('appearance.glassQuality'),
                    child: LiquidGlassPicker(
                      selected: settings.liquidGlassMode,
                      onChanged: notifier.setLiquidGlassMode,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 导航栏自定义
                  ThemeSectionCard(
                    title: AppStrings.of(context).id('appearance.navCustom'),
                    glyph: AppGlyphs.dashboard,
                    subtitle: AppStrings.of(context).id('appearance.navCustomHint'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _NavOrderEditor(
                          order: settings.navOrder,
                          hidden: settings.navHidden,
                          onReorder: notifier.setNavOrder,
                          onToggle: (String id, bool next) {
                            final hidden = <String>{...settings.navHidden};
                            if (next) {
                              hidden.remove(id);
                            } else {
                              if (hidden.length + 1 >= kNavItemIds.length) {
                                return;
                              }
                              hidden.add(id);
                            }
                            notifier.setNavHidden(hidden.toList());
                          },
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ExpressiveButton(
                            variant: ExpressiveButtonVariant.text,
                            size: ExpressiveButtonSize.small,
                            label: AppStrings.of(context).id('appearance.reset'),
                            onPressed: () {
                              notifier.setNavOrder(kNavItemIds);
                              notifier.setNavHidden(<String>[]);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 字体：FlClash 风格弹出选择菜单（选中即生效、自动关闭）
                  ThemeSectionCard(
                    title: AppStrings.of(context).id('appearance.font'),
                    glyph: AppGlyphs.font,
                    subtitle: fontFamilyLabel(settings.fontFamily),
                    child: Builder(
                      builder: (BuildContext anchor) {
                        return ChoiceMenuTile<String>(
                          key: const ValueKey<String>('itb-font-tile'),
                          label: AppStrings.of(context).id('appearance.font'),
                          valueLabel: fontFamilyLabel(settings.fontFamily),
                          leadingIcon: AppGlyphs.font,
                          onTap: () async {
                            final String? picked = await showChoiceMenu<String>(
                              context: anchor,
                              anchorContext: anchor,
                              options: <ChoiceMenuOption<String>>[
                                for (final family in kFontFamilies)
                                  ChoiceMenuOption<String>(
                                    value: family ?? '',
                                    label: fontFamilyLabel(family),
                                  ),
                              ],
                              selected: settings.fontFamily ?? '',
                              title: AppStrings.of(context).id('appearance.font'),
                            );
                            if (picked == null) return;
                            notifier.setFontFamily(picked.isEmpty ? null : picked);
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 文字大小（全站统一 AppSlider）
                  ThemeSectionCard(
                    title: AppStrings.of(context).id('appearance.textScale'),
                    glyph: AppGlyphs.textSize,
                    child: AppSlider(
                      value: settings.textScale,
                      min: 0.8,
                      max: 1.5,
                      divisions: 14,
                      valueLabel: '${(settings.textScale * 100).round()}%',
                      onChanged: notifier.setTextScale,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 播放诊断（SOURCE-P2-08B2-2）
                  const DiagSection(),
                  const SizedBox(height: 16),

                  const SizedBox(height: 20),
                  Text(
                    AppStrings.of(context).idf('appearance.currentStyle', <String, String>{
                          'style': settings.colorStyle.label,
                        }) +
                        AppStrings.of(context).idf('appearance.primaryColor', <String, String>{
                          'hex': hexOfColor(colorScheme.primary),
                        }),
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: colorScheme.onSurfaceVariant),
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

class _NavOrderEditor extends StatefulWidget {
  const _NavOrderEditor({
    required this.order,
    required this.hidden,
    required this.onReorder,
    required this.onToggle,
  });

  final List<String> order;
  final List<String> hidden;
  final ValueChanged<List<String>> onReorder;
  final void Function(String id, bool visible) onToggle;

  @override
  State<_NavOrderEditor> createState() => _NavOrderEditorState();
}

class _NavOrderEditorState extends State<_NavOrderEditor> {
  static const double _rowHeight = 58;

  int? _from;
  int? _to;

  void _start(int index) => setState(() {
    _from = index;
    _to = index;
  });

  void _move(double dy) {
    final int? from = _from;
    if (from == null) {
      return;
    }
    final int shifted = (from + (dy / _rowHeight).round()).clamp(0, widget.order.length - 1);
    if (shifted != _to) {
      setState(() => _to = shifted);
    }
  }

  void _drop() {
    final int? from = _from;
    final int? to = _to;
    setState(() {
      _from = null;
      _to = null;
    });
    if (from == null || to == null || from == to) {
      return;
    }
    final order = <String>[...widget.order];
    order.insert(to, order.removeAt(from));
    widget.onReorder(order);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < widget.order.length; i++)
          Builder(
            builder: (BuildContext context) {
              final String id = widget.order[i];
              final bool visible = !widget.hidden.contains(id);
              final bool dragging = _from == i;
              final bool target = _from != null && _to == i && _from != i;
              return Container(
                height: _rowHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: target ? colorScheme.primary.withValues(alpha: 0.14) : Colors.transparent,
                ),
                child: Opacity(
                  opacity: dragging ? 0.55 : 1,
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (PointerDownEvent event) {
                      _start(i);
                    },
                    onPointerMove: (PointerMoveEvent event) {
                      _moved[i] = (_moved[i] ?? 0) + event.delta.dy;
                      _move(_moved[i] ?? 0);
                    },
                    onPointerUp: (_) {
                      _moved[i] = 0;
                      _drop();
                    },
                    onPointerCancel: (_) {
                      _moved[i] = 0;
                      setState(() {
                        _from = null;
                        _to = null;
                      });
                    },
                    child: Row(
                      children: <Widget>[
                        Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (_) => _start(i),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                            child: Icon(Icons.drag_handle, size: 22),
                          ),
                        ),
                        Expanded(child: Text(navItemLabels(context)[id] ?? id)),
                        Switch(value: visible, onChanged: (bool next) => widget.onToggle(id, next)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  final Map<int, double> _moved = <int, double>{};
}

Map<String, String> navItemLabels(BuildContext context) {
  final AppStrings strings = AppStrings.of(context);
  return <String, String>{
    'sources': strings.id('nav.sources'),
    'discover': strings.id('nav.discover'),
    'history': strings.id('nav.history'),
    'search': strings.id('nav.search'),
    'mine': strings.id('nav.mine'),
  };
}
