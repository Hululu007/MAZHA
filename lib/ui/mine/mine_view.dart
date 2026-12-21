import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/quark_tv_api.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/l10n/app_language.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/mine_r42_strings.dart';
import 'package:m3_catvod/l10n/mine_r43_strings.dart';
import 'package:m3_catvod/metadata/tmdb_net_probe.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/theme/customization_tokens.dart';
import 'package:m3_catvod/ui/about/about_view.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/data/data_hub_entry.dart';
import 'package:m3_catvod/ui/detail/unified_detail_view.dart';
import 'package:m3_catvod/ui/expressive/expressive_feedback.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_sheets.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/home/home_view.dart' show playableSites, selectedSiteProvider;
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/live/live_view.dart';
import 'package:m3_catvod/ui/mine/mine_row.dart';
import 'package:m3_catvod/ui/pan/pan_accounts_view.dart';
import 'package:m3_catvod/ui/settings/player_settings_view.dart';
import 'package:m3_catvod/ui/settings/site_runtime_view.dart';
import 'package:m3_catvod/ui/settings/tmdb_source_view.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';
import 'package:m3_catvod/ui/subscription/subscription_view.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:m3_catvod/ui/theme/theme_center_view.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:material_ui/material_ui.dart';

/// 我的（R4.3）：订阅源信息面板 + 三个统一快捷卡
/// （外观 / 网盘 / 直播）+ 去重后的功能列表。
class MineView extends ConsumerWidget {
  const MineView({super.key});

  static String _languageLabel(String code) {
    for (final language in AppLanguage.values) {
      if (language.code == code) return language.label;
    }
    return AppLanguage.zhHans.label;
  }

  Future<void> _pickLanguage(BuildContext context, WidgetRef ref) async {
    unawaited(ExpressiveHaptics.press());
    final notifier = ref.read(appearanceProvider.notifier);
    final current = ref.read(appearanceProvider).localeCode;
    await showExpressiveSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final language in AppLanguage.values)
              ListTile(
                title: Text(language.label),
                trailing: language.code == current
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  notifier.setLocaleCode(language.code);
                  Navigator.of(sheetContext).maybePop();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppStrings s = AppStrings.of(context);
    final ParsedConfig? parsed = ref.watch(parsedConfigProvider).value;
    final ParseTiming? timing = ref.watch(lastParseProvider);
    final int sites = parsed?.siteCount ?? timing?.siteCount ?? 0;
    final int urls = ref.watch(subscriptionListProvider).urls.length;
    final String cost = parsed?.elapsedMs != null
        ? '${parsed!.elapsedMs} ms'
        : (timing?.millis != null ? '${timing!.millis} ms' : '\u2014');
    final ColorScheme cs = context.colorScheme;

    // 当前点播源：与首页同一份 selectedSiteProvider / 同一套有效源规则。
    final TvBoxConfig? config = ref.watch(subscriptionProvider).value;
    final String? siteKey = ref.watch(selectedSiteProvider);
    TvBoxSite? current;
    if (config != null) {
      for (final TvBoxSite site in config.sites) {
        if (site.key == siteKey) {
          current = site;
          break;
        }
      }
      if (current == null) {
        final List<TvBoxSite> playable = playableSites(config);
        if (playable.isNotEmpty) current = playable.first;
      }
    }
    // R4.1 约定：站源名原样完整展示，不裁剪、不清洗、不删尾部符号。
    final String rawSiteName = current?.name ?? '';
    final bool hasSource = rawSiteName.trim().isNotEmpty;
    final String siteName = hasSource
        ? rawSiteName
        : mineR42String(s, 'mine.noSource');
    final bool ready = sites > 0;
    final String statusLabel = s.id(ready ? 'mine.running' : 'mine.pendingReady');
    // ImageToolbox `mainScreenTitle`：用户自定义的页面标题（空则用默认「我的」）。
    final String? customTitle = ref.watch(appearanceProvider).mainScreenTitle;

    return MazhaSystemOverlayRegion(
      surface: SurfaceLevel.page.colorOf(cs),
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, shellTailGap(context)),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              customTitle ?? s.id('nav.mine'),
              style: AppTextStyle.pageTitle.of(context, emphasized: true),
            ),
          ),
          const SizedBox(height: 14),
          _SubscriptionPanel(
            siteName: siteName,
            statusLabel: statusLabel,
            ready: ready,
            currentLabel: mineR42String(s, 'mine.currentSource'),
            count: urls,
            countLabel: mineR43String(s, 'mine.subscriptions'),
            cost: cost,
            costLabel: s.id('mine.parseTime'),
            urls: s.idf('mine.itemsCount', <String, String>{'count': '$urls'}),
            urlsLabel: s.id('mine.subscriptionUrl'),
            kernel: s.id(ready ? 'mine.statusReady' : 'mine.statusNotLoaded'),
            kernelLabel: s.id('mine.kernel'),
          ),
          const SizedBox(height: 12),
          _QuickEntries(
            appearanceLabel: s.id('mine.appearance'),
            netdiskLabel: mineR42String(s, 'mine.netdisk'),
            liveLabel: mineR43String(s, 'mine.live'),
            onAppearance: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ThemeCenterView()),
              );
            },
            onNetdisk: () async {
              unawaited(ExpressiveHaptics.press());
              await Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PanAccountsView()),
              );
              await ref.read(quarkTvStatusProvider.notifier).reload();
            },
            onLive: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LiveView()),
              );
            },
          ),
          const SizedBox(height: 22),
          _SectionLabel(s.id('mine.library')),
          const SizedBox(height: 10),
          // 阶段 D 入口：收藏 / 整包备份 / 来源迁移 / WebDAV。
          const DataHubEntry(),
          const SizedBox(height: 10),
          _Row(
            glyph: AppGlyphs.link,
            label: mineR43String(s, 'mine.subscriptions'),
            trailing: '$urls',
            onTap: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SubscriptionView(),
                ),
              );
            },
          ),
          const SizedBox(height: 22),
          _SectionLabel(s.id('mine.preferences')),
          const SizedBox(height: 10),
          _Row(
            glyph: AppGlyphs.language,
            label: s.id('mine.language'),
            trailing: _languageLabel(ref.watch(appearanceProvider).localeCode),
            onTap: () => _pickLanguage(context, ref),
          ),
          const SizedBox(height: 10),
          _Row(
            glyph: AppGlyphs.speed,
            label: s.id('mine.playerSettings'),
            trailing: s.id('mine.gestures'),
            onTap: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PlayerSettingsRoute(),
                ),
              );
            },
          ),
          // P4 诊断入口：JS / Python / jar 三类站源在当前内核里能不能跑。
          const SizedBox(height: 10),
          _Row(
            glyph: AppGlyphs.sparkle,
            label: s.id('mine.siteRuntimeDiag'),
            trailing: 'JS / Py / jar',
            onTap: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SiteRuntimeView()),
              );
            },
          ),
          const SizedBox(height: 10),
          _Row(
            glyph: AppGlyphs.sparkle,
            label: s.id('mine.tmdbSource'),
            trailing: 'TMDB',
            onTap: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const TmdbSourceView()),
              );
            },
          ),
          const SizedBox(height: 10),
          // YXI-P0：图片手动探针入口（仅验收构建开启，正常构建这块不存在）。
          if (const bool.fromEnvironment('TMDB_PROBE_UI')) ...<Widget>[
            _Row(
              glyph: AppGlyphs.sparkle,
              label: 'TMDB detail (Inception 27205)',
              trailing: 'diag',
              onTap: () {
                ExpressiveHaptics.press();
                final AppStrings probe = AppStrings.of(context);
                final String probeTitle = probe.id('mine.tmdbProbeTitle');
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => UnifiedDetailView(
                      title: probeTitle,
                      year: '2010',
                      hits: <AggregateHit>[
                        AggregateHit(
                          site: TvBoxSite(
                            key: 'diag_tmdb',
                            name: probe.id('mine.tmdbProbeSite'),
                            type: 1,
                          ),
                          vod: Vod(
                            vodId: '27205',
                            vodName: probeTitle,
                            vodYear: '2010',
                            typeName: probe.id('mine.tmdbProbeKind'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            _Row(
              glyph: AppGlyphs.sparkle,
              label: 'TMDB image probe (diag)',
              trailing: 'manual',
              onTap: () async {
                unawaited(ExpressiveHaptics.press());
                await TmdbNetProbe.probeImageManually();
                if (!context.mounted) return;
                final TmdbProbeEntry? last = TmdbNetProbe.entries.isEmpty
                    ? null
                    : TmdbNetProbe.entries.last;
                ExpressiveFeedback.info(
                  context,
                  last == null
                      ? 'probe: no record'
                      : 'probe: ${last.layer.name} '
                            'status=${last.status ?? '-'} '
                            '${last.elapsedMs}ms',
                );
              },
            ),
            const SizedBox(height: 10),
          ],
          _Row(
            glyph: AppGlyphs.info,
            label: s.id('mine.about'),
            trailing: s.idf('mine.parseCost', <String, String>{'cost': cost}),
            onTap: () => unawaited(_openAbout(context)),
          ),
        ],
      ),
    );
  }

  Future<void> _openAbout(BuildContext context) async {
    // P3-3 §6：恢复历史版本的抽屉交互（模糊 + DraggableScrollableSheet + 彩纸）。
    await openAboutSheet(context);
  }
}

/// 顶部大圆角状态面板：订阅源信息（非交互面板，不承担切换点播源功能）。
///
/// 真实订阅源数量是主视觉，当前站源名原样展示作辅助信息，状态点用
/// 运行时小绿灯表达；右侧的循环播放抽象动效由轻量 CustomPainter 驱动，
/// 离屏（TickerMode=false）、后台或减少动效时暂停。
class _SubscriptionPanel extends StatefulWidget {
  const _SubscriptionPanel({
    required this.siteName,
    required this.statusLabel,
    required this.ready,
    required this.currentLabel,
    required this.count,
    required this.countLabel,
    required this.cost,
    required this.costLabel,
    required this.urls,
    required this.urlsLabel,
    required this.kernel,
    required this.kernelLabel,
  });

  final String siteName;
  final String statusLabel;
  final bool ready;
  final String currentLabel;
  final int count;
  final String countLabel;
  final String cost;
  final String costLabel;
  final String urls;
  final String urlsLabel;
  final String kernel;
  final String kernelLabel;

  @override
  State<_SubscriptionPanel> createState() => _SubscriptionPanelState();
}

class _SubscriptionPanelState extends State<_SubscriptionPanel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _loop;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLoop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncLoop();
    } else {
      _loop.stop();
    }
  }

  void _syncLoop() {
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    final bool visible = TickerMode.valuesOf(context).enabled;
    if (reduce || !visible) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colorScheme;
    final Color fg = cs.onPrimaryContainer;
    final bool stackedMetrics = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final Widget costMetric = _Metric(
      value: widget.cost,
      label: widget.costLabel,
      foreground: fg,
    );
    final Widget urlsMetric = _Metric(
      value: widget.urls,
      label: widget.urlsLabel,
      foreground: fg,
    );
    final Widget kernelMetric = _Metric(
      value: widget.kernel,
      label: widget.kernelLabel,
      foreground: fg,
    );
    final Color green = const Color(0xFF4ADE80);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: cs.primaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ExpressiveTokens.cornerXxl),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ExpressiveTokens.cornerXxl),
        child: Stack(
          children: <Widget>[
            PositionedDirectional(
              top: -70,
              end: -46,
              child: ExcludeSemantics(
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 14, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                AnimatedContainer(
                                  duration: ExpressiveTokens.durationFast,
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: widget.ready
                                        ? green
                                        : fg.withValues(alpha: 0.35),
                                    shape: BoxShape.circle,
                                    boxShadow: widget.ready
                                        ? <BoxShadow>[
                                            BoxShadow(
                                              color: green.withValues(
                                                alpha: 0.55,
                                              ),
                                              blurRadius: 8,
                                              spreadRadius: 1,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    widget.statusLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyle.footnote
                                        .of(context, emphasized: true)
                                        .copyWith(
                                          color: fg.withValues(alpha: 0.85),
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: <Widget>[
                                  Text(
                                    '${widget.count}',
                                    style: AppTextStyle.largeTitle
                                        .of(context, emphasized: true)
                                        .copyWith(
                                          fontSize: 64,
                                          height: 1.0,
                                          letterSpacing: -2.4,
                                          fontWeight: FontWeight.w800,
                                          color: fg,
                                        ),
                                  ),
                                  const SizedBox(width: 8),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      widget.countLabel,
                                      style: AppTextStyle.subheadline
                                          .of(context, emphasized: true)
                                          .copyWith(
                                            color: fg.withValues(alpha: 0.88),
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.currentLabel,
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(color: fg.withValues(alpha: 0.72)),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                widget.siteName,
                                maxLines: 1,
                                softWrap: false,
                                style: AppTextStyle.title3
                                    .of(context, emphasized: true)
                                    .copyWith(
                                      color: fg,
                                      letterSpacing: -0.4,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ExcludeSemantics(
                        child: SizedBox(
                          width: 88,
                          height: 88,
                          child: AnimatedBuilder(
                            animation: _loop,
                            builder: (BuildContext context, Widget? _) {
                              return CustomPaint(
                                painter: _LoopPlayPainter(
                                  t: _loop.value,
                                  track: fg,
                                  highlight: widget.ready
                                      ? green
                                      : fg.withValues(alpha: 0.5),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: fg.withValues(alpha: 0.08),
                      shape: ExpressiveShape.squircle(ExpressiveTokens.cornerLg),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: stackedMetrics
                          ? Column(
                              children: <Widget>[
                                Row(children: <Widget>[costMetric, urlsMetric]),
                                const SizedBox(height: 10),
                                Row(children: <Widget>[kernelMetric]),
                              ],
                            )
                          : Row(
                              children: <Widget>[
                                costMetric,
                                urlsMetric,
                                kernelMetric,
                              ],
                            ),
                    ),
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

/// 循环播放抽象动效：双轨旋转弧 + 环绕光点 + 中心播放三角。
class _LoopPlayPainter extends CustomPainter {
  const _LoopPlayPainter({
    required this.t,
    required this.track,
    required this.highlight,
  });

  final double t;
  final Color track;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2, size.height / 2);
    final double r = size.shortestSide / 2;
    final double angle = t * 2 * math.pi;
    final double stroke = math.max(2.0, r * 0.085);
    final Paint arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke
      ..color = track.withValues(alpha: 0.42);
    final Rect outer = Rect.fromCircle(center: c, radius: r * 0.86);
    canvas.drawArc(outer, angle, math.pi * 0.95, false, arc);
    canvas.drawArc(
      outer,
      angle + math.pi,
      math.pi * 0.62,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..color = track.withValues(alpha: 0.20),
    );
    canvas.drawCircle(
      c,
      r * 0.56,
      Paint()..color = track.withValues(alpha: 0.10),
    );
    final Offset dot = c + Offset(math.cos(angle), math.sin(angle)) * r * 0.86;
    canvas.drawCircle(
      dot,
      r * 0.09,
      Paint()..color = highlight.withValues(alpha: 0.95),
    );
    final Path play = Path()
      ..moveTo(c.dx - r * 0.14, c.dy - r * 0.22)
      ..lineTo(c.dx + r * 0.24, c.dy)
      ..lineTo(c.dx - r * 0.14, c.dy + r * 0.22)
      ..close();
    canvas.drawPath(
      play,
      Paint()..color = track.withValues(alpha: 0.72),
    );
  }

  @override
  bool shouldRepaint(_LoopPlayPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.track != track ||
      oldDelegate.highlight != highlight;
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.value,
    required this.label,
    required this.foreground,
  });

  final String value;
  final String label;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: foreground),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption2
                .of(context)
                .copyWith(color: foreground.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }
}

/// 三个统一快捷卡：外观（ThemeCenterView）/ 网盘（PanAccountsView）/
/// 直播（LiveView）。三张卡等宽等高，复用既有页面与导航。
class _QuickEntries extends StatelessWidget {
  const _QuickEntries({
    required this.appearanceLabel,
    required this.netdiskLabel,
    required this.liveLabel,
    required this.onAppearance,
    required this.onNetdisk,
    required this.onLive,
  });

  final String appearanceLabel;
  final String netdiskLabel;
  final String liveLabel;
  final VoidCallback onAppearance;
  final VoidCallback onNetdisk;
  final VoidCallback onLive;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: _QuickCard(
              glyph: AppGlyphs.palette,
              label: appearanceLabel,
              onTap: onAppearance,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _QuickCard(
              glyph: AppGlyphs.resources,
              label: netdiskLabel,
              onTap: onNetdisk,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _QuickCard(
              glyph: AppGlyphs.liveTv,
              label: liveLabel,
              onTap: onLive,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickCard extends StatelessWidget {
  const _QuickCard({
    required this.glyph,
    required this.label,
    required this.onTap,
  });

  final Glyph glyph;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colorScheme;
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXl,
      pressedRadius: ExpressiveTokens.cornerMd,
      color: cs.secondaryContainer,
      onTap: onTap,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 100),
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: cs.onSecondaryContainer.withValues(alpha: 0.14),
                    // 图标容器形状跟随「自定义外观 → 图标形状」Token（默认超椭圆）。
                    shape: iconContainerShapeOf(context, radius: 14),
                  ),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: GlyphIcon(
                        glyph,
                        size: 22,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSecondaryContainer),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: AppTextStyle.caption2
            .of(context, emphasized: true)
            .copyWith(color: cs.onSurfaceVariant),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.glyph,
    required this.label,
    this.trailing = '',
    this.onTap,
  });

  final Glyph glyph;
  final String label;
  final String trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MineRow(
      glyph: glyph,
      label: label,
      trailing: trailing,
      onTap: onTap,
    );
  }
}
