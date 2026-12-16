import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/quark_tv_api.dart';
import 'package:m3_catvod/l10n/app_language.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/mine_r42_strings.dart';
import 'package:m3_catvod/ui/detail/unified_detail_view.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/metadata/tmdb_net_probe.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/ui/about/about_view.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/data/data_hub_entry.dart';
import 'package:m3_catvod/ui/live/live_entry.dart';
import 'package:m3_catvod/ui/mine/mine_row.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';
import 'package:m3_catvod/ui/shell/source_sheet.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/settings/site_runtime_view.dart';
import 'package:m3_catvod/ui/settings/tmdb_source_view.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/pan/pan_accounts_view.dart';
import 'package:m3_catvod/ui/settings/player_settings_view.dart';
import 'package:m3_catvod/ui/subscription/subscription_view.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:m3_catvod/ui/theme/theme_center_view.dart';
import 'package:m3_catvod/ui/home/home_view.dart' show selectedSiteProvider, playableSites;
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/expressive/expressive_feedback.dart';
import 'package:m3_catvod/ui/expressive/expressive_sheets.dart';

/// 我的：Wallet 风格的大状态面板（当前点播源）+ 三个快捷入口
/// （外观 / 网盘 / 影视资源来源）+ 去重后的功能列表。
class MineView extends ConsumerWidget {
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

  const MineView({super.key});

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
    final String siteName =
        hasSource ? rawSiteName : mineR42String(s, 'mine.noSource');
    final bool ready = sites > 0;
    final String statusLabel = s.id(ready ? 'mine.running' : 'mine.pendingReady');

    return MazhaSystemOverlayRegion(
      surface: SurfaceLevel.page.colorOf(cs),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          shellTailGap(context, contentGap: 24),
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              s.id('nav.mine'),
              style: AppTextStyle.pageTitle.of(context, emphasized: true),
            ),
          ),
          const SizedBox(height: 14),
          _SourcePanel(
            siteName: siteName,
            statusLabel: statusLabel,
            ready: ready,
            switchLabel: mineR42String(s, 'mine.switchSource'),
            currentLabel: mineR42String(s, 'mine.currentSource'),
            cost: cost,
            costLabel: s.id('mine.parseTime'),
            urls: s.idf('mine.itemsCount', <String, String>{'count': '$urls'}),
            urlsLabel: s.id('mine.subscriptionUrl'),
            kernel: s.id(ready ? 'mine.statusReady' : 'mine.statusNotLoaded'),
            kernelLabel: s.id('mine.kernel'),
            onTap: () {
              ExpressiveHaptics.press();
              unawaited(showSourceSheet(context));
            },
          ),
          const SizedBox(height: 12),
          _QuickEntries(
            appearanceLabel: s.id('mine.appearance'),
            netdiskLabel: mineR42String(s, 'mine.netdisk'),
            sourcesLabel: mineR42String(s, 'mine.vodSources'),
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
            onSources: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SubscriptionView(),
                ),
              );
            },
          ),
          const SizedBox(height: 22),
          _SectionLabel(s.id('mine.library')),
          const SizedBox(height: 10),
          // 阶段 D 入口：收藏 / 整包备份 / 来源迁移 / WebDAV。
          const DataHubEntry(),
          const SizedBox(height: 10),
          // P2-⑤：收藏入口按计划下架、追剧并入「记录」页顶部切换。
          const LiveEntry(),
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

/// 顶部大圆角状态面板：当前点播源（原样名）+ 真实状态 + 可切换入口。
class _SourcePanel extends StatelessWidget {
  const _SourcePanel({
    required this.siteName,
    required this.statusLabel,
    required this.ready,
    required this.switchLabel,
    required this.currentLabel,
    required this.cost,
    required this.costLabel,
    required this.urls,
    required this.urlsLabel,
    required this.kernel,
    required this.kernelLabel,
    required this.onTap,
  });

  final String siteName;
  final String statusLabel;
  final bool ready;
  final String switchLabel;
  final String currentLabel;
  final String cost;
  final String costLabel;
  final String urls;
  final String urlsLabel;
  final String kernel;
  final String kernelLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colorScheme;
    final Color fg = cs.onPrimaryContainer;
    final bool stackedMetrics =
        MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final Widget costMetric = _Metric(
      value: cost,
      label: costLabel,
      foreground: fg,
    );
    final Widget urlsMetric = _Metric(
      value: urls,
      label: urlsLabel,
      foreground: fg,
    );
    final Widget kernelMetric = _Metric(
      value: kernel,
      label: kernelLabel,
      foreground: fg,
    );
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXxl,
      pressedRadius: ExpressiveTokens.cornerXl,
      color: cs.primaryContainer,
      onTap: onTap,
      semanticLabel: '$switchLabel $siteName',
      child: Stack(
        children: <Widget>[
          // 右上角柔和色块：呼应 Wallet 面板的大色块层次，不抢文字对比度。
          PositionedDirectional(
            top: -64,
            end: -40,
            child: ExcludeSemantics(
              child: SizedBox(
                width: 190,
                height: 190,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.20),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: fg.withValues(alpha: ready ? 1 : 0.4),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .copyWith(color: fg.withValues(alpha: 0.8)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: fg.withValues(alpha: 0.12),
                        shape: ExpressiveShape.squircle(
                          ExpressiveTokens.cornerLg,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            GlyphIcon(
                              AppGlyphs.swap,
                              size: 14,
                              color: fg,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              switchLabel,
                              style: AppTextStyle.caption1
                                  .of(context, emphasized: true)
                                  .copyWith(color: fg),
                            ),
                            const SizedBox(width: 2),
                            GlyphIcon(
                              AppGlyphs.chevronForward,
                              size: 14,
                              color: fg,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  currentLabel,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: fg.withValues(alpha: 0.72)),
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          siteName,
                          maxLines: 1,
                          softWrap: false,
                          style: AppTextStyle.largeTitle
                              .of(context, emphasized: true)
                              .copyWith(color: fg, letterSpacing: -1),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GlyphIcon(AppGlyphs.chevronDown, size: 28, color: fg),
                  ],
                ),
                const SizedBox(height: 16),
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
                              Row(
                                children: <Widget>[costMetric, urlsMetric],
                              ),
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
    );
  }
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

/// 三个小状态入口：外观（ThemeCenterView）/ 网盘（PanAccountsView）/
/// 影视资源来源（SubscriptionView）。全部复用既有页面与导航。
class _QuickEntries extends StatelessWidget {
  const _QuickEntries({
    required this.appearanceLabel,
    required this.netdiskLabel,
    required this.sourcesLabel,
    required this.onAppearance,
    required this.onNetdisk,
    required this.onSources,
  });

  final String appearanceLabel;
  final String netdiskLabel;
  final String sourcesLabel;
  final VoidCallback onAppearance;
  final VoidCallback onNetdisk;
  final VoidCallback onSources;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        const double gap = 12;
        final double width = constraints.maxWidth;
        final int columns = width >= 300 ? 3 : 2;
        final double cardWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            SizedBox(
              width: cardWidth,
              child: _QuickCard(
                glyph: AppGlyphs.sun,
                label: appearanceLabel,
                onTap: onAppearance,
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _QuickCard(
                glyph: AppGlyphs.account,
                label: netdiskLabel,
                onTap: onNetdisk,
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _QuickCard(
                glyph: AppGlyphs.devices,
                label: sourcesLabel,
                onTap: onSources,
              ),
            ),
          ],
        );
      },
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
        constraints: const BoxConstraints(minHeight: 96),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: cs.onSecondaryContainer.withValues(alpha: 0.14),
                  shape: ExpressiveShape.squircle(ExpressiveTokens.cornerMd),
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
