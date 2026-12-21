import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';

/// ImageToolbox `ColorSelectionRowDefaults.colorList`（54 色）的逐项移植。
///
/// 来源：ImageToolbox `core/ui/.../color_picker/ColorSelectionRow.kt`
/// （Apache-2.0，见 `docs/migration/third_party/ImageToolbox-LICENSE.txt`）。
const List<int> kSimpleVariantColorList = <int>[
  0xFF7a000b,
  0xFF8a000b,
  0xFF97000c,
  0xFFa5000d,
  0xFFb2070d,
  0xFFbf100e,
  0xFFca120e,
  0xFFd8150e,
  0xFFf8130d,
  0xFFff3306,
  0xFFff4f05,
  0xFFff6b02,
  0xFFff7900,
  0xFFf89c08,
  0xFFf8b40c,
  0xFFfcf721,
  0xFFe0e11c,
  0xFFc9e11a,
  0xFFc0dc18,
  0xFFaee020,
  0xFF96df20,
  0xFF88dd20,
  0xFF50cbb5,
  0xFF36c0b3,
  0xFF1eb0b0,
  0xFF01a0a3,
  0xFF05bfc0,
  0xFF07cfd3,
  0xFF59cbf0,
  0xFF3b9df0,
  0xFF1c7fff,
  0xFF005FFF,
  0xFF034087,
  0xFF022b6d,
  0xFF2d1d9c,
  0xFF3f1f9a,
  0xFF642bec,
  0xFF7b2bec,
  0xFF8e36f4,
  0xFF9836f5,
  0xFFaa3ef8,
  0xFFb035f8,
  0xFFc78afe,
  0xFFd294fe,
  0xFFdb94fe,
  0xFFe76cd9,
  0xFFfa64e1,
  0xFFfc50a6,
  0xFFe10076,
  0xFFd7036a,
  0xFFFCFCFC,
  0xFFFFFFFF,
  0xFF768484,
  0xFF333333,
  0xFF000000,
];

/// ImageToolbox「Simple Variants」横向颜色选择器（R1.1 逐项移植）。
///
/// 行为对齐 ImageToolbox `ColorSelectionRow`：
/// - 每项 42dp 高，项间距 8dp，容器高 64dp（≥48dp 命中区）；
/// - 未选中：正圆角（默认圆角 → [AppCorner.md]），选中：水平拉伸到 1.5 倍并切到
///   `ShapeDefaults.small` 的小圆角，中央显示对比色勾选；
/// - 首个 `onAdd` 项为「自定义颜色」入口（调色盘图标）；
/// - 选中项变化时自动滚动到可见区域。
class AppColorSelectionRow extends StatefulWidget {
  const AppColorSelectionRow({
    super.key,
    required this.colors,
    required this.selected,
    required this.onSelected,
    this.onAdd,
    this.addLabel = '自定义颜色',
    this.semanticColorPrefix = '颜色',
  });

  final List<int> colors;
  final int? selected;
  final ValueChanged<int> onSelected;
  final VoidCallback? onAdd;
  final String addLabel;

  /// 语义标签前缀（读屏：`颜色 #AABBCC`）。
  final String semanticColorPrefix;

  @override
  State<AppColorSelectionRow> createState() => _AppColorSelectionRowState();
}

class _AppColorSelectionRowState extends State<AppColorSelectionRow> {
  final ScrollController _controller = ScrollController();

  static const double _itemWidth = 48;
  static const double _selectedWidth = 64;
  static const double _gap = 8;
  static const double _visualHeight = 42;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
  }

  @override
  void didUpdateWidget(covariant AppColorSelectionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _revealSelected() {
    if (!mounted || !_controller.hasClients) return;
    final int index = widget.colors.indexOf(widget.selected ?? -1);
    if (index < 0) return;
    final double target = index * (_itemWidth + _gap);
    final ScrollPosition pos = _controller.position;
    _controller.animateTo(
      target.clamp(pos.minScrollExtent, pos.maxScrollExtent),
      duration: ExpressiveTokens.durationFast,
      curve: Curves.easeOutCubic,
    );
  }

  static Color _checkColor(int argb) {
    final Color c = Color(argb);
    return c.computeLuminance() > 0.45 ? const Color(0xFF111111) : Colors.white;
  }

  static String _hex(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final int extra = widget.onAdd == null ? 0 : 1;
    return SizedBox(
      height: 64,
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: widget.colors.length + extra,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (BuildContext context, int i) {
          if (i >= widget.colors.length) {
            return Semantics(
              button: true,
              label: widget.addLabel,
              child: GestureDetector(
                key: const ValueKey<String>('color-swatch-add'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onAdd,
                child: SizedBox(
                  width: _itemWidth,
                  height: 64,
                  child: Center(
                    child: Container(
                      width: _visualHeight,
                      height: _visualHeight,
                      decoration: ShapeDecoration(
                        color: SurfaceLevel.inset.colorOf(cs),
                        shape: AppShape.all(14),
                      ),
                      child: Center(
                        child: GlyphIcon(
                          AppGlyphs.palette,
                          size: 22,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          final int argb = widget.colors[i];
          final bool selected = widget.selected == argb;
          return Semantics(
            button: true,
            selected: selected,
            label: '${widget.semanticColorPrefix} ${_hex(argb)}',
            child: GestureDetector(
              key: ValueKey<String>('color-swatch-${_hex(argb)}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onSelected(argb),
              child: SizedBox(
                width: selected ? _selectedWidth : _itemWidth,
                height: 64,
                child: Center(
                  child: AnimatedContainer(
                    duration: ExpressiveTokens.durationFast,
                    curve: Curves.easeOutCubic,
                    width: selected ? _selectedWidth : _itemWidth,
                    height: _visualHeight,
                    decoration: BoxDecoration(
                      color: Color(argb),
                      borderRadius: BorderRadius.circular(
                        selected ? AppCorner.sm : AppCorner.xl,
                      ),
                      border: Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    child: selected
                        ? Center(
                            child: Icon(
                              Icons.check_rounded,
                              size: 20,
                              color: _checkColor(argb),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
