import 'dart:async';
import 'dart:math' as math;

import 'package:m3_catvod/dev/material_glass/material_glass.dart';
import 'package:m3_catvod/ui/material_glass_components.dart';
import 'package:m3_catvod/ui/expressive/expressive_sheets.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// 合成样片场景：只用于制造可读性压力（亮底、高饱和、暗场），不是媒体资源。
enum MaterialGlassScene {
  night('暗场'),
  bright('亮场'),
  vivid('高饱和');

  const MaterialGlassScene(this.label);

  final String label;
}

/// 原型验证的两种内容形态：播放器覆盖与列表滚动覆盖。
enum MaterialGlassContentMode {
  player('播放'),
  list('列表');

  const MaterialGlassContentMode(this.label);

  final String label;
}

/// P14-H MaterialGlass 播放器原型页。
///
/// 不接入生产路由；从 `material_glass_main.dart` 独立入口运行。全屏仅使用
/// 顶栏/底部控制台两个玻璃面板，按钮不重复叠玻璃。玻璃档位由外部
/// [tier] 同步到全局 [LiquidGlassScope]，实色回退与减少动效都有本页入口，
/// 便于真机评审和可逆转回生产播放器。
class MaterialGlassPrototypePage extends StatefulWidget {
  const MaterialGlassPrototypePage({super.key, required this.tier});

  final ValueNotifier<MaterialGlassTier> tier;

  @override
  State<MaterialGlassPrototypePage> createState() =>
      _MaterialGlassPrototypePageState();
}

class _MaterialGlassPrototypePageState extends State<MaterialGlassPrototypePage>
    with SingleTickerProviderStateMixin {
  static const List<String> _rates = <String>[
    '1.0×',
    '1.25×',
    '1.5×',
    '2.0×',
    '0.75×',
  ];

  late final AnimationController _ambient;

  /// Same Mixkit sand scene the MaterialGlass sample uses for its MediaPlayer
  /// scene. Loading it as a real texture lets the glass capture path prove
  /// itself against moving video instead of a synthetic painter.
  static final Uri _videoUri = Uri.parse(
    'https://assets.mixkit.co/videos/1173/1173-1080.mp4',
  );

  VideoPlayerController? _video;
  bool _videoReady = false;

  // Studio/probe exemption: synthetic motion loop period; registered in
  // MAZHA_DESIGN_TOKENS.md §10 (prototype review only).
  static const Duration _sampleLoop = Duration(seconds: 16);

  MaterialGlassTier _tier = MaterialGlassTier.standard;
  MaterialGlassScene _scene = MaterialGlassScene.vivid;
  MaterialGlassContentMode _mode = MaterialGlassContentMode.player;
  bool _playing = true;
  bool _showMergeLab = false;
  bool _reducedMotion = false;
  bool _systemReduceMotion = false;
  double _progress = 0.28;
  int _rateIndex = 0;

  @override
  void initState() {
    super.initState();
    _tier = widget.tier.value;
    widget.tier.addListener(_handleTierChanged);
    _ambient = AnimationController(vsync: this, duration: _sampleLoop);
    unawaited(_prepareVideo());
  }

  Future<void> _prepareVideo() async {
    final VideoPlayerController controller = VideoPlayerController.networkUrl(
      _videoUri,
    );
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _video = controller;
        _videoReady = true;
      });
      if (_playing) {
        await controller.play();
      }
    } on Object {
      await controller.dispose();
    }
  }

  void _syncVideoPlayback() {
    final VideoPlayerController? video = _video;
    if (video == null || !_videoReady) return;
    if (_playing) {
      unawaited(video.play());
    } else {
      unawaited(video.pause());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _systemReduceMotion = ExpressiveSpringProfile.reduceMotionOf(context);
    _syncAmbient();
  }

  @override
  void dispose() {
    widget.tier.removeListener(_handleTierChanged);
    _ambient.dispose();
    unawaited(_video?.dispose());
    super.dispose();
  }

  void _handleTierChanged() {
    if (!mounted) return;
    setState(() {
      _tier = widget.tier.value;
    });
  }

  bool get _motionAllowed =>
      _playing &&
      _mode == MaterialGlassContentMode.player &&
      !_systemReduceMotion &&
      !_reducedMotion;

  void _syncAmbient() {
    if (_motionAllowed) {
      if (!_ambient.isAnimating) {
        _ambient.repeat();
      }
      return;
    }
    if (_ambient.isAnimating) {
      _ambient.stop();
    }
  }

  void _selectScene(MaterialGlassScene scene) {
    setState(() {
      _scene = scene;
    });
  }

  void _selectMode(MaterialGlassContentMode mode) {
    setState(() {
      _mode = mode;
    });
    _syncAmbient();
  }

  void _togglePlay() {
    setState(() {
      _playing = !_playing;
    });
    _syncAmbient();
    _syncVideoPlayback();
  }

  void _seekBy(double delta) {
    setState(() {
      _progress = (_progress + delta).clamp(0.0, 1.0).toDouble();
    });
    final VideoPlayerController? video = _video;
    if (video != null && _videoReady) {
      final Duration duration = video.value.duration;
      final Duration target = Duration(
        milliseconds:
            (video.value.position.inMilliseconds +
                    duration.inMilliseconds * delta)
                .round()
                .clamp(0, duration.inMilliseconds),
      );
      unawaited(video.seekTo(target));
    }
  }

  void _cycleRate() {
    setState(() {
      _rateIndex = (_rateIndex + 1) % _rates.length;
    });
    final double? speed = double.tryParse(
      _rates[_rateIndex].replaceAll('×', ''),
    );
    if (speed != null) {
      unawaited(_video?.setPlaybackSpeed(speed));
    }
  }

  void _selectTier(MaterialGlassTier tier) {
    widget.tier.value = tier;
    if (!mounted) return;
    setState(() {
      _tier = tier;
    });
  }

  Future<void> _openReview() async {
    final ColorScheme pageScheme = Theme.of(context).colorScheme;
    await showExpressiveSheet<void>(
      context: context,
      isScrollControlled: true,
      maxHeightFactor: 0.82,
      backgroundColor: SurfaceLevel.block.colorOf(pageScheme),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final ColorScheme scheme = Theme.of(context).colorScheme;

            void apply(VoidCallback change) {
              change();
              if (mounted) {
                setState(() {});
              }
              setSheetState(() {});
              _syncAmbient();
            }

            final bool effectiveReduce = _systemReduceMotion || _reducedMotion;

            return Material(
              key: const Key('material-glass-review-sheet'),
              type: MaterialType.transparency,
              child: SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.82,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          ExpressiveTokens.space5,
                          0,
                          ExpressiveTokens.space3,
                          ExpressiveTokens.space2,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                '评审控制',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyle.title3
                                    .of(context)
                                    .copyWith(color: scheme.onSurface),
                              ),
                            ),
                            _RoundControl(
                              key: const Key('material-glass-review-close'),
                              icon: Icons.close_rounded,
                              label: '关闭评审面板',
                              onTap: () => Navigator.of(sheetContext).pop(),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(
                            ExpressiveTokens.space5,
                            0,
                            ExpressiveTokens.space5,
                            ExpressiveTokens.space5,
                          ),
                          children: <Widget>[
                            _ReviewSection(
                              title: '玻璃档位',
                              child: Wrap(
                                spacing: ExpressiveTokens.space2,
                                runSpacing: ExpressiveTokens.space2,
                                children: <Widget>[
                                  for (final MaterialGlassTier tier
                                      in MaterialGlassTier.values)
                                    _OptionButton(
                                      key: Key(
                                        'material-glass-tier-${tier.name}',
                                      ),
                                      label: tier.label,
                                      selected: _tier == tier,
                                      onTap: () => apply(() {
                                        _selectTier(tier);
                                      }),
                                    ),
                                ],
                              ),
                            ),
                            _ReviewSection(
                              title: '示例画面',
                              child: Wrap(
                                spacing: ExpressiveTokens.space2,
                                runSpacing: ExpressiveTokens.space2,
                                children: <Widget>[
                                  for (final MaterialGlassScene scene
                                      in MaterialGlassScene.values)
                                    _OptionButton(
                                      key: Key(
                                        'material-glass-scene-${scene.name}',
                                      ),
                                      label: scene.label,
                                      selected: _scene == scene,
                                      onTap: () => apply(() {
                                        _selectScene(scene);
                                      }),
                                    ),
                                ],
                              ),
                            ),
                            _ReviewSection(
                              title: '内容形态',
                              child: Wrap(
                                spacing: ExpressiveTokens.space2,
                                runSpacing: ExpressiveTokens.space2,
                                children: <Widget>[
                                  for (final MaterialGlassContentMode mode
                                      in MaterialGlassContentMode.values)
                                    _OptionButton(
                                      key: Key(
                                        'material-glass-mode-${mode.name}',
                                      ),
                                      label: mode.label,
                                      selected: _mode == mode,
                                      onTap: () => apply(() {
                                        _selectMode(mode);
                                      }),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: ExpressiveTokens.space4),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        '合并控制条实验室',
                                        style: AppTextStyle.body
                                            .of(context)
                                            .copyWith(color: scheme.onSurface),
                                      ),
                                      Text(
                                        '在真实视频上显示 MaterialGlassMediaControls；'
                                        '展开/收起时验证 60dp travel merge',
                                        style: AppTextStyle.footnote
                                            .of(context)
                                            .copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  key: const Key('material-glass-merge-lab'),
                                  value: _showMergeLab,
                                  onChanged: (bool value) => apply(() {
                                    setState(() => _showMergeLab = value);
                                  }),
                                ),
                              ],
                            ),
                            const SizedBox(height: ExpressiveTokens.space4),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        '减少动效',
                                        style: AppTextStyle.body
                                            .of(context)
                                            .copyWith(color: scheme.onSurface),
                                      ),
                                      Text(
                                        _systemReduceMotion
                                            ? '系统已开启减少动效'
                                            : '停止合成运动与玻璃按压动效',
                                        style: AppTextStyle.footnote
                                            .of(context)
                                            .copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  key: const Key(
                                    'material-glass-reduce-motion',
                                  ),
                                  value: effectiveReduce,
                                  onChanged: _systemReduceMotion
                                      ? null
                                      : (bool next) => apply(() {
                                          _reducedMotion = next;
                                        }),
                                ),
                              ],
                            ),
                            const SizedBox(height: ExpressiveTokens.space4),
                            Text(
                              '仅独立原型入口；玻璃档位映射到既有 LiquidGlassScope，'
                              '不写入生产设置，也不修改生产播放器。',
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool effectiveReduce = _systemReduceMotion || _reducedMotion;
    final Widget body = MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: effectiveReduce),
      child: MazhaSystemOverlayRegion(
        forceDark: true,
        child: Scaffold(
          backgroundColor: scheme.surface,
          body: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (_mode == MaterialGlassContentMode.player)
                if (_videoReady && _video != null)
                  RepaintBoundary(
                    key: const Key('material-glass-video'),
                    child: SizedBox.expand(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: _video!.value.size.width,
                          height: _video!.value.size.height,
                          child: VideoPlayer(_video!),
                        ),
                      ),
                    ),
                  )
                else
                  RepaintBoundary(
                    child: CustomPaint(
                      key: const Key('material-glass-synthetic-video'),
                      painter: _ScenePainter(
                        animation: _ambient,
                        scene: _scene,
                        scheme: scheme,
                      ),
                    ),
                  )
              else
                _EpisodeList(scheme: scheme),
              IgnorePointer(child: _EdgeScrim(scheme: scheme)),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveTokens.space3,
                    ExpressiveTokens.space2,
                    ExpressiveTokens.space3,
                    ExpressiveTokens.space3,
                  ),
                  child: Column(
                    children: <Widget>[
                      _TopBar(
                        scheme: scheme,
                        scene: _scene,
                        tier: _tier,
                        effectiveReduce: effectiveReduce,
                      ),
                      const Spacer(),
                      if (_showMergeLab &&
                          _mode == MaterialGlassContentMode.player)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: ExpressiveTokens.space2,
                          ),
                          child: MaterialGlassMediaControls(
                            key: const Key('material-glass-merge-lab-controls'),
                            playing: _playing,
                            onPlayingChanged: (bool value) {
                              if (value != _playing) {
                                _togglePlay();
                              }
                            },
                            onReplay: () => _seekBy(-10 / 1440),
                            onForward: () => _seekBy(10 / 1440),
                          ),
                        ),
                      _BottomDeck(
                        progress: _progress,
                        playing: _playing,
                        rateLabel: _rates[_rateIndex],
                        onPrevious: () => _seekBy(-0.08),
                        onNext: () => _seekBy(0.08),
                        onPlayPause: _togglePlay,
                        onRate: _cycleRate,
                        onReview: _openReview,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return body;
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.scheme,
    required this.scene,
    required this.tier,
    required this.effectiveReduce,
  });

  final ColorScheme scheme;
  final MaterialGlassScene scene;
  final MaterialGlassTier tier;
  final bool effectiveReduce;

  @override
  Widget build(BuildContext context) {
    return MaterialGlass(
      key: const Key('material-glass-top-bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: ExpressiveTokens.space4,
        vertical: ExpressiveTokens.space2,
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: ExpressiveTokens.iconDisplay,
            height: ExpressiveTokens.iconDisplay,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.movie_filter_rounded,
              size: ExpressiveTokens.iconMd,
              color: scheme.onPrimary,
            ),
          ),
          const SizedBox(width: ExpressiveTokens.space3),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'MaterialGlass 播放器原型',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline
                      .of(context)
                      .copyWith(color: scheme.onSurface),
                ),
                Text(
                  '合成样片 · ${scene.label} · ${tier.label}'
                  '${effectiveReduce ? ' · 减少动效' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurface),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomDeck extends StatelessWidget {
  const _BottomDeck({
    required this.progress,
    required this.playing,
    required this.rateLabel,
    required this.onPrevious,
    required this.onNext,
    required this.onPlayPause,
    required this.onRate,
    required this.onReview,
  });

  final double progress;
  final bool playing;
  final String rateLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onPlayPause;
  final VoidCallback onRate;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int currentSeconds = (progress * 1440).round();
    final String currentLabel =
        '${(currentSeconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(currentSeconds % 60).toString().padLeft(2, '0')}';
    return MaterialGlass(
      key: const Key('material-glass-bottom-deck'),
      padding: const EdgeInsets.fromLTRB(
        ExpressiveTokens.space4,
        ExpressiveTokens.space3,
        ExpressiveTokens.space4,
        ExpressiveTokens.space3,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            label: '播放进度',
            value: '${(progress * 100).round()}%',
            child: ExcludeSemantics(
              child: Row(
                children: <Widget>[
                  Text(
                    currentLabel,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(width: ExpressiveTokens.space2),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: AppRadius.xs,
                      child: Container(
                        height: ExpressiveTokens.cornerXs,
                        color: scheme.outlineVariant,
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: Container(
                            height: ExpressiveTokens.cornerXs,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: ExpressiveTokens.space2),
                  Text(
                    '24:00',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurface),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: ExpressiveTokens.space3),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: ExpressiveTokens.space1,
            runSpacing: ExpressiveTokens.space2,
            children: <Widget>[
              _RoundControl(
                key: const Key('material-glass-previous'),
                icon: Icons.skip_previous_rounded,
                label: '上一段',
                onTap: onPrevious,
              ),
              _RoundControl(
                key: const Key('material-glass-play-pause'),
                icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                label: playing ? '暂停' : '播放',
                onTap: onPlayPause,
                size: 56,
                background: scheme.primary,
                foreground: scheme.onPrimary,
              ),
              _RoundControl(
                key: const Key('material-glass-next'),
                icon: Icons.skip_next_rounded,
                label: '下一段',
                onTap: onNext,
              ),
              _TextControl(
                key: const Key('material-glass-rate'),
                label: rateLabel,
                semanticLabel: '倍速 $rateLabel',
                onTap: onRate,
              ),
              _TextControl(
                key: const Key('material-glass-review-button'),
                label: '评审',
                semanticLabel: '打开评审面板',
                onTap: onReview,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EpisodeList extends StatelessWidget {
  const _EpisodeList({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    final double scale = media.textScaler.scale(1.0).clamp(1.0, 2.0);
    final double top = media.padding.top + 112 * scale;
    final double bottom = media.padding.bottom + 224 * scale;
    return ListView.builder(
      key: const Key('material-glass-episode-list'),
      padding: EdgeInsets.fromLTRB(
        ExpressiveTokens.space4,
        top,
        ExpressiveTokens.space4,
        bottom,
      ),
      itemCount: 24,
      itemBuilder: (BuildContext context, int index) {
        final int number = index + 1;
        return Padding(
          padding: const EdgeInsets.only(bottom: ExpressiveTokens.space3),
          child: Material(
            color: SurfaceLevel.card.colorOf(scheme),
            borderRadius: AppRadius.md,
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(ExpressiveTokens.space3),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 64,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        scheme.primaryContainer,
                        scheme.tertiaryContainer,
                        (index % 6) / 5,
                      ),
                      borderRadius: AppRadius.sm,
                    ),
                    child: Text(
                      number.toString().padLeft(2, '0'),
                      style: AppTextStyle.headline
                          .of(context)
                          .copyWith(color: scheme.onPrimaryContainer),
                    ),
                  ),
                  const SizedBox(width: ExpressiveTokens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '示例剧集 $number',
                          style: AppTextStyle.subheadline
                              .of(context)
                              .copyWith(color: scheme.onSurface),
                        ),
                        Text(
                          '合成列表项 · 滚动覆盖可读性验证',
                          style: AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EdgeScrim extends StatelessWidget {
  const _EdgeScrim({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    final double scale = media.textScaler.scale(1.0).clamp(1.0, 2.0);
    final double topHeight = media.padding.top + 110 * scale;
    final double bottomHeight = media.padding.bottom + 210 * scale;
    final Color edge = scheme.scrim.withValues(alpha: ExpressiveTokens.scrim);
    final Color clear = scheme.scrim.withValues(alpha: 0);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: topHeight,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[edge, edge, clear],
                  stops: const <double>[0, 0.7, 1],
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: bottomHeight,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[clear, edge, edge],
                  stops: const <double>[0, 0.3, 1],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoundControl extends StatelessWidget {
  const _RoundControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = ExpressiveTokens.controlHeightLg,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: background ?? Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: ExpressiveTokens.iconLg,
              color: foreground ?? scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _TextControl extends StatelessWidget {
  const _TextControl({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.full,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: ExpressiveTokens.minTapTarget,
              minHeight: ExpressiveTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ExpressiveTokens.space4,
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurface),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color background = selected
        ? scheme.secondaryContainer
        : scheme.surfaceContainerHighest;
    final Color foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: background,
        borderRadius: AppRadius.full,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: ExpressiveTokens.minTapTarget,
              minHeight: ExpressiveTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ExpressiveTokens.space4,
                vertical: ExpressiveTokens.space2,
              ),
              child: Text(
                label,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: foreground),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReviewSection extends StatelessWidget {
  const _ReviewSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: AppTextStyle.subheadline
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: ExpressiveTokens.space2),
          child,
        ],
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.animation,
    required this.scene,
    required this.scheme,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final MaterialGlassScene scene;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final double phase = animation.value * math.pi * 2;
    late final Color first;
    late final Color second;
    switch (scene) {
      case MaterialGlassScene.night:
        first = Color.lerp(scheme.surface, scheme.primary, 0.22)!;
        second = scheme.surfaceContainerLowest;
      case MaterialGlassScene.bright:
        first = Colors.white;
        second = Color.lerp(Colors.white, scheme.onSurface, 0.65)!;
      case MaterialGlassScene.vivid:
        first = _vivid(animation.value * 0.25);
        second = _vivid(animation.value * 0.25 + 0.38);
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[first, second],
        ).createShader(rect),
    );

    final double unit = math.min(size.width, size.height);
    final List<({double x, double y, double r, Color color})> shapes =
        <({double x, double y, double r, Color color})>[
          (
            x: size.width * (0.25 + 0.16 * math.sin(phase)),
            y: size.height * (0.38 + 0.10 * math.cos(phase * 1.3)),
            r: unit * 0.34,
            color: _vivid(animation.value * 0.7 + 0.05),
          ),
          (
            x: size.width * (0.74 + 0.13 * math.cos(phase * 0.8)),
            y: size.height * (0.33 + 0.13 * math.sin(phase)),
            r: unit * 0.30,
            color: _vivid(animation.value * 0.7 + 0.45),
          ),
          (
            x: size.width * (0.52 + 0.20 * math.sin(phase * 1.1 + 0.7)),
            y: size.height * (0.63 + 0.16 * math.cos(phase * 0.9)),
            r: unit * 0.38,
            color: _vivid(animation.value * 0.7 + 0.72),
          ),
        ];
    for (final ({double x, double y, double r, Color color}) shape in shapes) {
      canvas.drawCircle(
        Offset(shape.x, shape.y),
        shape.r,
        Paint()
          ..color = scene == MaterialGlassScene.night
              ? shape.color.withValues(alpha: 0.58)
              : shape.color.withValues(alpha: 0.92),
      );
    }
    if (scene == MaterialGlassScene.bright) {
      canvas.drawRect(
        rect,
        Paint()..color = Colors.white.withValues(alpha: 0.12),
      );
    }
  }

  Color _vivid(double hue) {
    return HSLColor.fromAHSL(1, (hue * 360) % 360, 1, 0.5).toColor();
  }

  @override
  bool shouldRepaint(covariant _ScenePainter oldDelegate) {
    return oldDelegate.scene != scene || oldDelegate.scheme != scheme;
  }
}
