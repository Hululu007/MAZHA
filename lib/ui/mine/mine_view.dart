import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/quark_tv_api.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/l10n/app_language.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/mine_r11_strings.dart';
import 'package:m3_catvod/l10n/mine_r42_strings.dart';
import 'package:m3_catvod/l10n/mine_r43_strings.dart';
import 'package:m3_catvod/metadata/tmdb_net_probe.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/mine_connectivity_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/theme/customization_tokens.dart';
import 'package:m3_catvod/ui/about/about_view.dart';
import 'package:m3_catvod/ui/data/data_hub_entry.dart';
import 'package:m3_catvod/ui/detail/unified_detail_view.dart';
import 'package:m3_catvod/ui/expressive/expressive_feedback.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/home/home_view.dart'
    show playableSites, selectedSiteProvider;
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/live/live_view.dart';
import 'package:m3_catvod/ui/mine/mine_row.dart';
import 'package:m3_catvod/ui/pan/pan_accounts_view.dart';
import 'package:m3_catvod/ui/settings/player_settings_view.dart';
import 'package:m3_catvod/ui/settings/site_runtime_view.dart';
import 'package:m3_catvod/ui/settings/tmdb_source_view.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';
import 'package:m3_catvod/ui/subscription/subscription_view.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:m3_catvod/ui/theme/theme_center_view.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/choice_menu.dart';
import 'package:m3_catvod/ui/widgets/dock_trailing_inset.dart';
import 'package:m3_catvod/ui/widgets/liquid_backdrop.dart';
import 'package:material_ui/material_ui.dart';

/// R1.1「我的」页：按参考图的整体重设计。
///
/// 版式（自上而下）：
/// 1. 顶部液态渐变 hero：外观入口 / 品牌胶囊 → 问候 + 自定义标题 / 搜索入口 →
///    内嵌深色大状态卡（真实订阅源数量 + 真实连通率，整卡点击进订阅源管理）。
/// 2. 双行信息卡：当前点播源（原样展示站源名）与运行状态。
/// 3. 三张等宽等高快捷卡：外观 / 网盘 / 直播（真实功能，不变）。
/// 4. 运行概览大卡：解析耗时 / 订阅地址 / 内核三项真实指标（大字号时两行）。
/// 5. 库与偏好分组：保留原有全部功能入口（数据与同步、订阅源、语言、播放设置、
///    站源运行时诊断、影视资料来源、关于 MAZHA）。
///
/// 整页底层是 [LiquidBackdrop]（主题色派生光斑缓慢漂移），浅/深/AMOLED/动态色/
/// Emoji 主色都自动跟随 `ColorScheme`。页面内中文一律走文案表（含 R1.1 新增的
/// [mineR11String]），源码里不留单引号中文字面量。
class MineView extends ConsumerStatefulWidget {
  const MineView({super.key});

  /// 与 `app_shell.dart` 的 `kSearchTabIndex` 一致；这里不反向 import shell，
  /// 避免 app_shell ↔ mine_view 的循环依赖。
  static const int searchTabIndex = 2;

  @override
  ConsumerState<MineView> createState() => _MineViewState();
}

class _MineViewState extends ConsumerState<MineView> {
  static String _languageLabel(String code) {
    for (final AppLanguage language in AppLanguage.values) {
      if (language.code == code) return language.label;
    }
    return AppLanguage.zhHans.label;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _probe(ref.read(subscriptionListProvider).urls);
    });
  }

  /// 对当前订阅源做一轮真实连通性探测（去重、10 分钟内结果复用、在途跳过）。
  void _probe(List<String> urls) {
    if (!mounted || urls.isEmpty) return;
    unawaited(ref.read(mineConnectivityProvider.notifier).probe(urls));
  }

  Future<void> _pickLanguage(
    BuildContext context,
    BuildContext anchorContext,
  ) async {
    unawaited(ExpressiveHaptics.press());
    final AppearanceNotifier notifier = ref.read(appearanceProvider.notifier);
    final String current = ref.read(appearanceProvider).localeCode;
    final String? picked = await showChoiceMenu<String>(
      context: context,
      anchorContext: anchorContext,
      selected: current,
      title: AppStrings.of(context).id('mine.language'),
      options: <ChoiceMenuOption<String>>[
        for (final AppLanguage language in AppLanguage.values)
          ChoiceMenuOption<String>(value: language.code, label: language.label),
      ],
    );
    if (picked != null) {
      notifier.setLocaleCode(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final ColorScheme cs = Theme.of(context).colorScheme;

    // 订阅源列表变化（新增 / 删除 / 切换）时重新计算连通率。
    ref.listen<List<String>>(
      subscriptionListProvider.select((SubscriptionState state) => state.urls),
      (List<String>? previous, List<String> next) => _probe(next),
    );

    final ParsedConfig? parsed = ref.watch(parsedConfigProvider).value;
    final ParseTiming? timing = ref.watch(lastParseProvider);
    final int sites = parsed?.siteCount ?? timing?.siteCount ?? 0;
    final List<String> urls = ref.watch(subscriptionListProvider).urls;
    final int urlCount = urls.length;
    final String cost = parsed?.elapsedMs != null
        ? '${parsed!.elapsedMs} ms'
        : (timing?.millis != null ? '${timing!.millis} ms' : '\u2014');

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
    final String statusLabel = ready
        ? s.id('mine.running')
        : s.id('mine.pendingReady');
    // ImageToolbox `mainScreenTitle`：用户自定义的页面标题（空则用默认「我的」）。
    final String? customTitle = ref.watch(appearanceProvider).mainScreenTitle;

    final ConnectivityState connectivity = ref.watch(mineConnectivityProvider);
    final ConnectivitySummary summary = summarizeConnectivity(
      urls,
      connectivity,
    );
    final String connectivityText;
    if (summary.total == 0) {
      connectivityText = '\u2014';
    } else if (summary.complete) {
      connectivityText = '${summary.percent}%';
    } else if (connectivity.probing.isNotEmpty) {
      connectivityText = mineR11String(s, 'mineR11.checking');
    } else {
      connectivityText = mineR11String(s, 'mineR11.untested');
    }
    return MazhaSystemOverlayRegion(
      surface: SurfaceLevel.page.colorOf(cs),
      child: Stack(
        children: <Widget>[
          const Positioned.fill(child: LiquidBackdrop()),
          ListView(
            padding: EdgeInsets.zero,
            children: <Widget>[
              _MineHero(
                welcomeLabel: mineR11String(s, 'mineR11.welcome'),
                title: customTitle ?? s.id('nav.mine'),
                appearanceLabel: s.id('mine.appearance'),
                searchLabel: s.id('nav.search'),
                onAppearance: () {
                  ExpressiveHaptics.press();
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ThemeCenterView(),
                    ),
                  );
                },
                onSearch: () => ref
                    .read(shellProvider.notifier)
                    .select(MineView.searchTabIndex),
                subscriptionsLabel: mineR43String(s, 'mine.subscriptions'),
                subscriptionCount: urlCount,
                connectivityLabel: mineR11String(s, 'mineR11.connectivity'),
                connectivityValue: connectivityText,
                onOpenSubscriptions: () =>
                    unawaited(openSubscriptionPage(context)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _InfoCard(
                      sourceLabel: mineR42String(s, 'mine.currentSource'),
                      sourceName: siteName,
                      statusLabel: mineR11String(s, 'mineR11.status'),
                      statusValue: statusLabel,
                      ready: ready,
                    ),
                    const SizedBox(height: 14),
                    _QuickEntries(
                      appearanceLabel: s.id('mine.appearance'),
                      netdiskLabel: mineR42String(s, 'mine.netdisk'),
                      liveLabel: mineR43String(s, 'mine.live'),
                      onAppearance: () {
                        ExpressiveHaptics.press();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ThemeCenterView(),
                          ),
                        );
                      },
                      onNetdisk: () async {
                        unawaited(ExpressiveHaptics.press());
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PanAccountsView(),
                          ),
                        );
                        await ref.read(quarkTvStatusProvider.notifier).reload();
                      },
                      onLive: () {
                        ExpressiveHaptics.press();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const LiveView(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    _MetricsCard(
                      title: mineR11String(s, 'mineR11.overview'),
                      cost: cost,
                      costLabel: s.id('mine.parseTime'),
                      urlsText: s.idf('mine.itemsCount', <String, String>{
                        'count': '$urlCount',
                      }),
                      urlsLabel: s.id('mine.subscriptionUrl'),
                      kernel: s.id(
                        ready ? 'mine.statusReady' : 'mine.statusNotLoaded',
                      ),
                      kernelLabel: s.id('mine.kernel'),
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
                      trailing: '$urlCount',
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
                    Builder(
                      builder: (BuildContext anchorContext) => _Row(
                        glyph: AppGlyphs.language,
                        label: s.id('mine.language'),
                        trailing: _languageLabel(
                          ref.watch(appearanceProvider).localeCode,
                        ),
                        onTap: () => _pickLanguage(context, anchorContext),
                      ),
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
                          MaterialPageRoute<void>(
                            builder: (_) => const SiteRuntimeView(),
                          ),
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
                          MaterialPageRoute<void>(
                            builder: (_) => const TmdbSourceView(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    // YXI-P0：图片手动探针入口（仅验收构建开启，正常构建这块不存在）。
                    if (const bool.fromEnvironment(
                      'TMDB_PROBE_UI',
                    )) ...<Widget>[
                      _Row(
                        glyph: AppGlyphs.sparkle,
                        label: 'TMDB detail (Inception 27205)',
                        trailing: 'diag',
                        onTap: () {
                          ExpressiveHaptics.press();
                          final AppStrings probe = AppStrings.of(context);
                          final String probeTitle = probe.id(
                            'mine.tmdbProbeTitle',
                          );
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
                          final TmdbProbeEntry? last =
                              TmdbNetProbe.entries.isEmpty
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
                      trailing: s.idf('mine.parseCost', <String, String>{
                        'cost': cost,
                      }),
                      onTap: () => unawaited(_openAbout(context)),
                    ),
                  ],
                ),
              ),
              SizedBox(height: shellTailGap(context)),
            ],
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

/// 顶部液态渐变 hero：外观入口 / 品牌胶囊、问候 + 标题 / 搜索入口、深色大状态卡。
class _MineHero extends StatelessWidget {
  const _MineHero({
    required this.welcomeLabel,
    required this.title,
    required this.appearanceLabel,
    required this.searchLabel,
    required this.onAppearance,
    required this.onSearch,
    required this.subscriptionsLabel,
    required this.subscriptionCount,
    required this.connectivityLabel,
    required this.connectivityValue,
    required this.onOpenSubscriptions,
  });

  final String welcomeLabel;
  final String title;
  final String appearanceLabel;
  final String searchLabel;
  final VoidCallback onAppearance;
  final VoidCallback onSearch;
  final String subscriptionsLabel;
  final int subscriptionCount;
  final String connectivityLabel;
  final String connectivityValue;
  final VoidCallback onOpenSubscriptions;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool dark = cs.brightness == Brightness.dark;
    // 顶部渐变：浅色皮肤用主色/第三色容器色互相调和出柔和底，深色（含 AMOLED）
    // 用深表面混入主题色，避免大块亮色。全部取色自 ColorScheme，因此 Emoji 主色、
    // 动态取色、色盲模拟等 R1 外观能力都会自动生效。
    final List<Color> colors = dark
        ? <Color>[
            Color.lerp(cs.surfaceContainerHigh, cs.primary, 0.40)!,
            Color.lerp(cs.surfaceContainerHigh, cs.tertiary, 0.26)!,
            Color.lerp(cs.surfaceContainerHigh, cs.secondary, 0.20)!,
          ]
        : <Color>[
            Color.lerp(cs.primaryContainer, cs.tertiaryContainer, 0.45)!,
            Color.lerp(cs.primaryContainer, cs.surfaceContainerLowest, 0.55)!,
            Color.lerp(cs.tertiaryContainer, cs.surfaceContainerLowest, 0.55)!,
          ];
    final Color foreground = cs.onSurface;
    final double topInset = MediaQuery.paddingOf(context).top;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        bottom: Radius.circular(ExpressiveTokens.cornerXxl),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, topInset + 12, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  ExpressiveIconButton(
                    icon: const GlyphIcon(AppGlyphs.palette),
                    label: appearanceLabel,
                    tooltip: appearanceLabel,
                    foreground: foreground,
                    containerColor: foreground.withValues(alpha: 0.10),
                    visualSize: 44,
                    onPressed: onAppearance,
                  ),
                  const Spacer(),
                  _BrandPill(foreground: foreground),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          welcomeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.title3
                              .of(context)
                              .copyWith(
                                color: foreground.withValues(alpha: 0.72),
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.largeTitle
                              .of(context, emphasized: true)
                              .copyWith(color: foreground),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ExpressiveIconButton(
                    icon: const GlyphIcon(AppGlyphs.search),
                    label: searchLabel,
                    tooltip: searchLabel,
                    foreground: foreground,
                    containerColor: foreground.withValues(alpha: 0.10),
                    visualSize: 44,
                    onPressed: onSearch,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _HeroStatusCard(
                label: subscriptionsLabel,
                count: subscriptionCount,
                connectivityLabel: connectivityLabel,
                connectivityValue: connectivityValue,
                onTap: onOpenSubscriptions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 品牌胶囊（MAZHA + sparkle），纯展示。
class _BrandPill extends StatelessWidget {
  const _BrandPill({required this.foreground});

  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: foreground.withValues(alpha: 0.10),
          shape: AppShape.all(ExpressiveTokens.cornerFull),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              GlyphIcon(AppGlyphs.sparkle, size: 16, color: foreground),
              const SizedBox(width: 6),
              Text(
                'MAZHA',
                style: AppTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: foreground, letterSpacing: 0.8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 内嵌在渐变区底部的深色大状态卡：真实订阅源数量 + 真实连通率。
///
/// 整卡可点 → 订阅源管理；刻意不用 Material 按钮（避免被页面守卫拦下），
/// 用 Material + InkWell。
class _HeroStatusCard extends StatelessWidget {
  const _HeroStatusCard({
    required this.label,
    required this.count,
    required this.connectivityLabel,
    required this.connectivityValue,
    required this.onTap,
  });

  final String label;
  final int count;
  final String connectivityLabel;
  final String connectivityValue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool dark = cs.brightness == Brightness.dark;
    final Color background = dark ? cs.surfaceContainerHigh : cs.inverseSurface;
    final Color foreground = dark ? cs.onSurface : cs.onInverseSurface;
    return Material(
      color: background,
      borderRadius: AppRadius.all(ExpressiveTokens.cornerXxl),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      label,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: foreground.withValues(alpha: 0.72)),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '$count',
                        style: AppTextStyle.largeTitle
                            .of(context, emphasized: true)
                            .copyWith(
                              fontSize: 64,
                              height: 1.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -2.4,
                              color: foreground,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    connectivityLabel,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: foreground.withValues(alpha: 0.72)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    connectivityValue,
                    style: AppTextStyle.title2
                        .of(context, emphasized: true)
                        .copyWith(color: foreground),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 双行信息卡：当前点播源（原样站源名）+ 运行状态。
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.sourceLabel,
    required this.sourceName,
    required this.statusLabel,
    required this.statusValue,
    required this.ready,
  });

  final String sourceLabel;
  final String sourceName;
  final String statusLabel;
  final String statusValue;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color line = cs.outlineVariant.withValues(alpha: 0.45);
    final Color dot = ready ? const Color(0xFF4ADE80) : cs.outline;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: SurfaceLevel.card.colorOf(cs),
        borderRadius: AppRadius.all(ExpressiveTokens.cornerXl),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DockTrailingInset(
          child: Column(
            children: <Widget>[
              _InfoRow(
                label: sourceLabel,
                trailing: Text(
                  sourceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: cs.onSurface),
                ),
              ),
              Divider(height: 1, thickness: 1, color: line),
              _InfoRow(
                label: statusLabel,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: dot,
                        shape: BoxShape.circle,
                      ),
                      child: const SizedBox(width: 8, height: 8),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusValue,
                      style: AppTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(color: cs.onSurface),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.trailing});

  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: trailing),
          ),
        ],
      ),
    );
  }
}

/// 三张等宽等高快捷卡：外观 / 网盘 / 直播。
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
    return DockTrailingInset(
      child: IntrinsicHeight(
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
    final ColorScheme cs = Theme.of(context).colorScheme;
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXl,
      pressedRadius: ExpressiveTokens.cornerMd,
      color: cs.secondaryContainer,
      onTap: onTap,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 104),
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Align(
                  alignment: Alignment.centerRight,
                  child: DecoratedBox(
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
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.callout
                      .of(context, emphasized: true)
                      .copyWith(color: cs.onSecondaryContainer),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 运行概览大卡：解析耗时 / 订阅地址 / 内核 三项真实指标。
class _MetricsCard extends StatelessWidget {
  const _MetricsCard({
    required this.title,
    required this.cost,
    required this.costLabel,
    required this.urlsText,
    required this.urlsLabel,
    required this.kernel,
    required this.kernelLabel,
  });

  final String title;
  final String cost;
  final String costLabel;
  final String urlsText;
  final String urlsLabel;
  final String kernel;
  final String kernelLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final Widget costMetric = _Metric(
      value: cost,
      label: costLabel,
      foreground: cs.onSurface,
    );
    final Widget urlsMetric = _Metric(
      value: urlsText,
      label: urlsLabel,
      foreground: cs.onSurface,
    );
    final Widget kernelMetric = _Metric(
      value: kernel,
      label: kernelLabel,
      foreground: cs.onSurface,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: SurfaceLevel.card.colorOf(cs),
        borderRadius: AppRadius.all(ExpressiveTokens.cornerXxl),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: DockTrailingInset(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: AppTextStyle.headline.of(context, emphasized: true),
              ),
              const SizedBox(height: 16),
              if (stacked) ...<Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: costMetric),
                    const SizedBox(width: 12),
                    Expanded(child: urlsMetric),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: kernelMetric),
                    const SizedBox(width: 12),
                    const Expanded(child: SizedBox.shrink()),
                  ],
                ),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: costMetric),
                    const SizedBox(width: 12),
                    Expanded(child: urlsMetric),
                    const SizedBox(width: 12),
                    Expanded(child: kernelMetric),
                  ],
                ),
            ],
          ),
        ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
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
          style: AppTextStyle.caption2
              .of(context)
              .copyWith(color: foreground.withValues(alpha: 0.70)),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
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
