/// 真实海报叠压扇组 —— BunPod ExploreCoverStack / ExploreCoverFan 的 MAZHA 版
/// （P5-VOD-EXPLORE-R4）。
///
/// 所有海报都来自调用方传入的真实 `Vod.vodPic`（同一站源返回的数据）：
/// 中央主海报最大、最前，两侧依次向后倾斜缩小；数量不足按实际数量展示，
/// 绝不重复同一张图凑数；没有海报时只显示统一的 Expressive 占位。
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_shape.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/widgets/vod_image.dart';

/// 扇组逻辑画布（调用方用 FittedBox 缩放适配，不直接写死设备尺寸）。
const double kVodFanCanvasWidth = 360;
const double kVodFanCanvasHeight = 178;

/// 扇组的 5 个槽位：0 = 中央主海报；1/2 = 左右近侧；3/4 = 左右远侧。
/// 数值沿用 BunPod `exploreCoverSlots` 的比例语义（尺寸递减、外倾角递增），
/// 按 MAZHA 的竖版 2:3 海报比例换算。
class _FanSlot {
  const _FanSlot({
    required this.width,
    required this.height,
    required this.dx,
    required this.dy,
    required this.angle,
  });

  final double width;
  final double height;
  final double dx;
  final double dy;
  final double angle;
}

const List<_FanSlot> _fanSlots = <_FanSlot>[
  _FanSlot(width: 112, height: 158, dx: 0, dy: 0, angle: 0),
  _FanSlot(width: 84, height: 118, dx: -78, dy: 10, angle: -0.14),
  _FanSlot(width: 84, height: 118, dx: 78, dy: 10, angle: 0.14),
  _FanSlot(width: 64, height: 90, dx: -134, dy: 18, angle: -0.24),
  _FanSlot(width: 64, height: 90, dx: 134, dy: 18, angle: 0.24),
];

/// 从真实源数据里选出可进入扇组的海报：
/// * 只保留 `vodPic` 非空的条目（不伪造图片）；
/// * 同一 vodId / 同一张图只出现一次（不重复凑数）；
/// * 最多 [max] 张。
List<Vod> fanVodPosters(Iterable<Vod> source, {int max = 5}) {
  final Set<String> seenIds = <String>{};
  final Set<String> seenPics = <String>{};
  final List<Vod> out = <Vod>[];
  for (final Vod vod in source) {
    final String pic = vod.vodPic.trim();
    if (pic.isEmpty) {
      continue;
    }
    final String id = vod.vodId.trim();
    if (id.isNotEmpty && !seenIds.add(id)) {
      continue;
    }
    if (!seenPics.add(pic)) {
      continue;
    }
    out.add(vod);
    if (out.length >= max) {
      break;
    }
  }
  return out;
}

/// 无海报时的统一 Expressive 占位（形状 = 封面律 clover4Leaf，不伪造图片）。
///
/// 不给 [width]/[height] 时铺满父级约束；给了就固定为该尺寸。
class VodPosterPlaceholder extends StatelessWidget {
  const VodPosterPlaceholder({super.key, this.width, this.height});

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Widget box = DecoratedBox(
      decoration: ShapeDecoration(
        color: cs.surfaceContainerHighest,
        shape: ExpressiveShapes.borderOf(ExpressiveShapes.cover),
      ),
      child: Center(
        child: GlyphIcon(
          AppGlyphs.photos,
          size: 26,
          color: cs.onSurfaceVariant.withValues(alpha: 0.6),
        ),
      ),
    );
    if (width == null && height == null) {
      return box;
    }
    return SizedBox(width: width, height: height, child: box);
  }
}

/// 海报叠压扇组。
///
/// * [vods]：真实站源返回的 Vod 列表（内部会过滤无海报/重复项并取前 5 张）。
/// * [onOpen]：点某张海报；不传表示纯展示（无可访问语义）。
/// * [animate]：入场扇开弹簧（默认 true；减少动效由 ExpressiveSpringValue 统一处理）。
class VodPosterFan extends StatefulWidget {
  const VodPosterFan({
    super.key,
    required this.vods,
    this.onOpen,
    this.animate = true,
    this.heroTagPrefix,
  });

  final List<Vod> vods;
  final ValueChanged<Vod>? onOpen;
  final bool animate;

  /// R4.3：非空时为每一张海报包 `Hero(tag: '$heroTagPrefix-$i')`，
  /// 与目标页同前缀的扇组之间做连续共享元素过渡（对齐 BunPod
  /// `ExploreFlyingCover` 的 `'explore-cover-${category.id}-$i'` 规则）。
  final String? heroTagPrefix;

  @override
  State<VodPosterFan> createState() => _VodPosterFanState();
}

class _VodPosterFanState extends State<VodPosterFan> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      _open = true;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _open = true);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant VodPosterFan oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.animate && !_open) {
      _open = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final List<Vod> vods = fanVodPosters(widget.vods);
    final int count = vods.length;
    final Widget content = SizedBox(
      width: kVodFanCanvasWidth,
      height: kVodFanCanvasHeight,
      child: ExpressiveSpringValue(
        tier: ExpressiveMotionTier.emphasis,
        value: _open ? 1.0 : 0.0,
        builder: (BuildContext context, double t) {
          final double e = t.clamp(0.0, 1.0);
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              if (count == 0)
                const VodPosterPlaceholder(
                  key: ValueKey<String>('vod-fan-placeholder'),
                  width: 112,
                  height: 158,
                )
              else
                // 从最远的一张开始画，中央主海报最后画（在最前）。
                for (int i = count - 1; i >= 0; i--)
                  Transform.translate(
                    offset: Offset(_fanSlots[i].dx * e, _fanSlots[i].dy * e),
                    child: _FanPoster(
                      key: ValueKey<String>('vod-fan-${vods[i].vodId}-$i'),
                      vod: vods[i],
                      width: _fanSlots[i].width,
                      height: _fanSlots[i].height,
                      front: i == 0,
                      frameColor: cs.surface,
                      angle: _fanSlots[i].angle * e,
                      heroTag: widget.heroTagPrefix == null
                          ? null
                          : '${widget.heroTagPrefix!}-$i',
                      onTap: widget.onOpen == null
                          ? null
                          : () => widget.onOpen!(vods[i]),
                    ),
                  ),
            ],
          );
        },
      ),
    );
    if (widget.onOpen == null) {
      return ExcludeSemantics(child: content);
    }
    return content;
  }
}

class _FanPoster extends StatefulWidget {
  const _FanPoster({
    super.key,
    required this.vod,
    required this.width,
    required this.height,
    required this.front,
    required this.frameColor,
    required this.angle,
    this.heroTag,
    this.onTap,
  });

  final Vod vod;
  final double width;
  final double height;

  /// R4.3：扇开角度放在 Hero 内部（对齐 BunPod ExploreFlyingCover 的
  /// Hero → FittedBox → Transform.rotate 层级），飞行途中仍保留该张海报的倾角。
  final double angle;

  /// 中央主海报：用 Expressive 异形轮廓 + 更大的尺寸。
  final bool front;

  /// 描边颜色（与所在容器底色一致，形成叠压时的分隔边）。
  final Color frameColor;

  /// R4.3 共享元素 tag（BunPod ExploreFlyingCover 同款 Hero 机制）。
  final String? heroTag;
  final VoidCallback? onTap;

  @override
  State<_FanPoster> createState() => _FanPosterState();
}

class _FanPosterState extends State<_FanPoster> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double border = widget.front ? 3 : 2.25;
    final ShapeBorder outerShape = widget.front
        ? ExpressiveShapes.borderOf(ExpressiveShapes.cover)
        : ExpressiveShape.squircle(ExpressiveTokens.cornerLg);
    final ShapeBorder innerShape = widget.front
        ? outerShape
        : ExpressiveShape.squircle(ExpressiveTokens.cornerLg - border);
    final Widget poster = Container(
      width: widget.width,
      height: widget.height,
      padding: EdgeInsets.all(border),
      decoration: ShapeDecoration(color: widget.frameColor, shape: outerShape),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: innerShape),
        child: ColoredBox(
          color: SurfaceLevel.block.colorOf(cs),
          child: SizedBox.expand(child: VodImage(url: widget.vod.vodPic)),
        ),
      ),
    );
    final VoidCallback? onTap = widget.onTap;
    final Widget content;
    if (onTap == null) {
      content = poster;
    } else {
      final String name = widget.vod.vodName.trim();
      content = Semantics(
        button: true,
        label: name.isEmpty ? '影视海报' : name,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: () {
            unawaited(ExpressiveHaptics.press());
            onTap();
          },
          child: ExpressiveSpringValue(
            tier: ExpressiveMotionTier.light,
            value: _down ? 1.0 : 0.0,
            builder: (BuildContext context, double t) {
              final double e = t.clamp(0.0, 1.0);
              return Transform.scale(scale: 1.0 - 0.06 * e, child: poster);
            },
          ),
        ),
      );
    }
    final Widget rotated = widget.angle == 0
        ? content
        : Transform.rotate(angle: widget.angle, child: content);
    final String? tag = widget.heroTag;
    if (tag == null) return rotated;
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      child: rotated,
    );
  }
}
