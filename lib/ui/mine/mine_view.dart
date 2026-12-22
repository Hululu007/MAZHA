import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/quark_tv_api.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/l10n/app_language.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/mine_r11_strings.dart';
import 'package:m3_catvod/l10n/mine_r12_strings.dart';
import 'package:m3_catvod/l10n/mine_r42_strings.dart';
import 'package:m3_catvod/l10n/mine_r43_strings.dart';
import 'package:m3_catvod/metadata/tmdb_net_probe.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/mine_connectivity_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/ui/about/about_view.dart';
import 'package:m3_catvod/ui/data/data_hub_view.dart';
import 'package:m3_catvod/ui/detail/unified_detail_view.dart';
import 'package:m3_catvod/ui/expressive/expressive_feedback.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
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
import 'package:m3_catvod/ui/widgets/liquid_card_flow.dart';
import 'package:m3_catvod/ui/inherited.dart';
import 'package:material_ui/material_ui.dart';

/// R1.2「我的」页：紧凑化 + 参考红色 Body Report 状态卡的排版重构。
///
/// 版式（自上而下）：
/// 1. 顶栏：外观入口（左）→ 问候语 + 自定义标题 → 搜索入口（右），背景直接
///    使用主题表面体系，不再有整页渐变 hero 或底层液态背景。
/// 2. 新的紧凑状态卡：标题行（订阅源概览 + 数量）/ 大号真实连通率 + 独立 %
///   + 右侧状态分级 / 不可用–一般–优秀三段刻度 + 刻度尺（端帽 + 当前值竖标）
///   / 底部三组统计（正常连通、异常不可用、尚未检测），整卡点击进订阅源管理。
///    卡片内部是独立渲染的主题液态流动层（[LiquidCardFlow]）。
/// 3. 两个 FlClash 风格分组设置列表：库（数据与同步、网盘、订阅源）、
///    偏好（语言、播放设置、站源运行时诊断、影视资料来源、关于）。
///
/// 状态卡的颜色全部来自当前 `ColorScheme`（动态色 / Emoji 主色 / 配色方案 /
/// 浅色 / 深色 / AMOLED 均自动跟随），没有独立写死的配色。
class MineView extends ConsumerStatefulWidget {
  const MineView({super.key});

  /// `app_shell.dart` 的 `_pages` 顺序里 SearchView 的下标（Home 0 / Discover 1 /
  /// History 2 / Search 3 / Mine 4）；这里不反向 import shell，避免循环依赖。
  static const int searchTabIndex = 3;

  @override
  ConsumerState<MineView> createState() => _MineViewState();
}

class _MineViewState extends ConsumerState<MineView> {
  /// 当前**生效**的语言（跟随系统时按系统 locale 解析），保证菜单里
  /// 选中项与行尾显示的语言一致，而不是把 'system' 当成未知值。
  String _effectiveLanguageCode(BuildContext context) {
    final String raw = ref.read(appearanceProvider).localeCode;
    return AppLanguage.of(raw, Localizations.maybeLocaleOf(context)).code;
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

  Future<void> _pickLanguage(BuildContext context, BuildContext anchorContext) async {
    unawaited(ExpressiveHaptics.press());
    final AppearanceNotifier notifier = ref.read(appearanceProvider.notifier);
    final String current = _effectiveLanguageCode(context);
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
    final List<String> urls = ref.watch(subscriptionListProvider).urls;
    final int urlCount = urls.length;
    final String cost = parsed?.elapsedMs != null
        ? '${parsed!.elapsedMs} ms'
        : (timing?.millis != null ? '${timing!.millis} ms' : '\u2014');
    final String? customTitle = ref.watch(appearanceProvider).mainScreenTitle;
    final String languageCode = ref.watch(appearanceProvider).localeCode;

    final ConnectivityState connectivity = ref.watch(mineConnectivityProvider);
    final ConnectivitySummary summary = summarizeConnectivity(
      urls,
      connectivity,
    );
    // 状态分级：只有全部探测完成才出百分比分级；探测中显示检测中；
    // 没有任何结果时显示未检测 —— 不使用占位/虚构值。
    final String statusText;
    if (summary.complete) {
      final int p = summary.percent ?? 0;
      final String key = p >= 90
          ? 'mineR11.gradeExcellent'
          : p >= 70
          ? 'mineR11.gradeGood'
          : p >= 50
          ? 'mineR11.gradeFair'
          : p > 0
          ? 'mineR11.gradePoor'
          : 'mineR11.gradeUnavailable';
      statusText = mineR11String(s, key);
    } else if (summary.total > 0 && connectivity.probing.isNotEmpty) {
      statusText = mineR11String(s, 'mineR11.checking');
    } else {
      statusText = mineR11String(s, 'mineR11.untested');
    }
    final String percentText = summary.percent == null
        ? '\u2014'
        : '${summary.percent}';
    final String sourceUnit = mineR11String(s, 'mineR11.sourceUnit');
    final double fraction =
        summary.percent == null ? 0.0 : summary.percent! / 100.0;
    final _OverviewData overview = _OverviewData(
      title: mineR11String(s, 'mineR11.sourcesOverview'),
      countText: '${summary.total} $sourceUnit',
      status: statusText,
      percentText: percentText,
      percentUnit: '%',
      connectivityLabel: mineR11String(s, 'mineR11.connectivity'),
      lowLabel: mineR11String(s, 'mineR11.gradePoor'),
      midLabel: mineR11String(s, 'mineR11.gradeFair'),
      highLabel: mineR11String(s, 'mineR11.gradeExcellent'),
      fraction: fraction,
      showMarker: summary.percent != null,
      stats: <_SourceStatData>[
        _SourceStatData(
          label: mineR11String(s, 'mineR11.okSources'),
          value: '${summary.ok}',
        ),
        _SourceStatData(
          label: mineR11String(s, 'mineR11.failedSources'),
          value: '${summary.failed}',
        ),
        _SourceStatData(
          label: mineR11String(s, 'mineR11.untestedSources'),
          value: '${summary.pending}',
        ),
      ],
    );

    final double topInset = MediaQuery.paddingOf(context).top;

    return MazhaSystemOverlayRegion(
      surface: SurfaceLevel.page.colorOf(cs),
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 0),
            child: Row(
              children: <Widget>[
                ExpressiveIconButton(
                  icon: const GlyphIcon(AppGlyphs.palette, size: 20),
                  label: s.id('mine.appearance'),
                  tooltip: s.id('mine.appearance'),
                  foreground: cs.onSurface,
                  containerColor: cs.surfaceContainerHighest,
                  visualSize: 44,
                  onPressed: () {
                    ExpressiveHaptics.press();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ThemeCenterView(),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        mineR11String(s, 'mineR11.welcome'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.footnote.of(context).copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        customTitle ?? s.id('nav.mine'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.pageTitle.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ExpressiveIconButton(
                  icon: const GlyphIcon(AppGlyphs.search, size: 20),
                  label: s.id('nav.search'),
                  tooltip: s.id('nav.search'),
                  foreground: cs.onSurface,
                  containerColor: cs.surfaceContainerHighest,
                  visualSize: 44,
                  onPressed: () => ref
                      .read(shellProvider.notifier)
                      .select(MineView.searchTabIndex),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: _SourceStatusCard(
              data: overview,
              onTap: () => unawaited(openSubscriptionPage(context)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _SectionLabel(s.id('mine.library')),
                const SizedBox(height: 8),
                _SettingsGroup(
                  children: <Widget>[
                    _SettingsRow(
                      glyph: AppGlyphs.dashboard,
                      title: mineR12String(s, 'mineR12.dataHub'),
                      subtitle: mineR12String(s, 'mineR12.dataHubSubtitle'),
                      onTap: () {
                        ExpressiveHaptics.press();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DataHubView(),
                          ),
                        );
                      },
                    ),
                    _SettingsRow(
                      glyph: AppGlyphs.cloudSync,
                      title: mineR42String(s, 'mine.netdisk'),
                      onTap: () async {
                        unawaited(ExpressiveHaptics.press());
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PanAccountsView(),
                          ),
                        );
                        if (!context.mounted) return;
                        await ref.read(quarkTvStatusProvider.notifier).reload();
                      },
                    ),
                    _SettingsRow(
                      glyph: AppGlyphs.link,
                      title: mineR43String(s, 'mine.subscriptions'),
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
                  ],
                ),
                const SizedBox(height: 20),
                _SectionLabel(s.id('mine.preferences')),
                const SizedBox(height: 8),
                _SettingsGroup(
                  children: <Widget>[
                    Builder(
                      builder: (BuildContext anchorContext) => _SettingsRow(
                        glyph: AppGlyphs.language,
                        title: s.id('mine.language'),
                        trailing: AppLanguage.of(
                          languageCode,
                          Localizations.maybeLocaleOf(context),
                        ).label,
                        onTap: () => _pickLanguage(context, anchorContext),
                      ),
                    ),
                    _SettingsRow(
                      glyph: AppGlyphs.speed,
                      title: s.id('mine.playerSettings'),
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
                    _SettingsRow(
                      glyph: AppGlyphs.sparkle,
                      title: s.id('mine.siteRuntimeDiag'),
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
                    _SettingsRow(
                      glyph: AppGlyphs.sparkle,
                      title: s.id('mine.tmdbSource'),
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
                    // 仅验收构建开启的图片探针入口。
                    if (const bool.fromEnvironment('TMDB_PROBE_UI')) ...<Widget>[
                      _SettingsRow(
                        glyph: AppGlyphs.sparkle,
                        title: 'TMDB detail (Inception 27205)',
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
                      _SettingsRow(
                        glyph: AppGlyphs.sparkle,
                        title: 'TMDB image probe (diag)',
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
                    ],
                    _SettingsRow(
                      glyph: AppGlyphs.info,
                      title: s.id('mine.about'),
                      trailing: s.idf('mine.parseCost', <String, String>{
                        'cost': cost,
                      }),
                      onTap: () => unawaited(_openAbout(context)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 只保留系统手势区安全高度（shell 已统一去重，不包含任何“给 Dock 的空白”）。
          SizedBox(height: shellTailGap(context)),
        ],
      ),
    );
  }

  Future<void> _openAbout(BuildContext context) async {
    // P3-3 §6：恢复历史版本的抽屉交互（模糊 + DraggableScrollableSheet + 彩纸）。
    await openAboutSheet(context);
  }
}

class _SourceStatData {
  const _SourceStatData({required this.label, required this.value});

  final String label;
  final String value;
}

class _OverviewData {
  const _OverviewData({
    required this.title,
    required this.countText,
    required this.status,
    required this.percentText,
    required this.percentUnit,
    required this.connectivityLabel,
    required this.lowLabel,
    required this.midLabel,
    required this.highLabel,
    required this.fraction,
    required this.showMarker,
    required this.stats,
  });

  final String title;
  final String countText;
  final String status;
  final String percentText;
  final String percentUnit;
  final String connectivityLabel;
  final String lowLabel;
  final String midLabel;
  final String highLabel;
  final double fraction;
  final bool showMarker;
  final List<_SourceStatData> stats;
}

/// 紧凑型订阅源状态卡：参照 Body Report 卡的信息层级重做。
///
/// 结构：标题行（概览标题 + 订阅源数量）→ 大号连通率数字（% 独立排版）+
/// 右侧状态分级与「连通率」标签 → 低/中/高三段标签 → 细刻度尺（两端端帽
/// 与当前值竖标）→ 三组真实统计。整卡是一个 [MotionPressable]，点击进入
/// 订阅源管理，没有额外的管理按钮。
class _SourceStatusCard extends StatelessWidget {
  const _SourceStatusCard({required this.data, required this.onTap});

  final _OverviewData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool dark = cs.brightness == Brightness.dark;
    // 卡面基色由当前主题色与表面色混合：浅色取主色压暗后的深度卡面，
    // 深色取表面容器高一级再混入主色。AMOLED 档位时底色直接取纯黑 surface，
    // 只让液体层以低强度叠在纯黑上，避免破坏纯黑视觉。
    final bool amoled = dark && cs.surface.toARGB32() == 0xFF000000;
    final Color base = amoled
        ? cs.surface
        : dark
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: 0.16),
            cs.surfaceContainerHigh,
          )
        : Color.alphaBlend(
            cs.primary.withValues(alpha: 0.72),
            cs.inverseSurface,
          );
    final Color fg = dark ? cs.onSurface : cs.onInverseSurface;
    final Color quiet = fg.withValues(alpha: 0.64);
    final String semanticLabel =
        '${data.title} ${data.status} ${data.percentText}${data.percentUnit} '
        '${data.connectivityLabel}';
    return Semantics(
      button: true,
      label: semanticLabel,
      child: MotionPressable(
        onTap: onTap,
        restRadius: AppCorner.xl,
        pressedRadius: AppCorner.md,
        color: base,
        overlayColor: fg,
        haptic: true,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: LiquidCardFlow(
                colors: <Color>[cs.primary, cs.tertiary, cs.secondary],
                base: base,
                sheen: dark ? cs.onSurface : cs.onInverseSurface,
                dark: dark,
                amoled: amoled,
              ),
            ),
            DockTrailingInset(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            data.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.headline
                                .of(context, emphasized: true)
                                .copyWith(color: fg),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          data.countText,
                          maxLines: 1,
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: quiet),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: <Widget>[
                                Text(
                                  data.percentText,
                                  style: AppTextStyle.display
                                      .of(context, emphasized: true)
                                      .copyWith(
                                        fontSize: 40,
                                        height: 1.0,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -1.4,
                                        color: fg,
                                      ),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  data.percentUnit,
                                  style: AppTextStyle.title3
                                      .of(context, emphasized: true)
                                      .copyWith(
                                        color: fg.withValues(alpha: 0.86),
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              data.status,
                              maxLines: 1,
                              style: AppTextStyle.title3
                                  .of(context, emphasized: true)
                                  .copyWith(color: fg),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              data.connectivityLabel,
                              maxLines: 1,
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(color: quiet),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            data.lowLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.caption2
                                .of(context)
                                .copyWith(color: quiet),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            data.midLabel,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.caption2
                                .of(context)
                                .copyWith(color: quiet),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            data.highLabel,
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.caption2
                                .of(context)
                                .copyWith(color: quiet),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    SizedBox(
                      height: 22,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _ScaleRulerPainter(
                          fraction: data.fraction,
                          showMarker: data.showMarker,
                          color: fg,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (int i = 0; i < data.stats.length; i++) ...<Widget>[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _StatCell(data: data.stats[i], color: fg),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 状态卡底部的一组统计：bullet 点 + 小标签，下方大数值（同卡内单位）。
class _StatCell extends StatelessWidget {
  const _StatCell({required this.data, required this.color});

  final _SourceStatData data;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final Color quiet = color.withValues(alpha: 0.64);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.72),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                data.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption2.of(context).copyWith(color: quiet),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            data.value,
            style: AppTextStyle.title3
                .of(context, emphasized: true)
                .copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// 细刻度尺：细密短刻度 + 两端端帽 + 当前连通率位置的高竖标。
class _ScaleRulerPainter extends CustomPainter {
  const _ScaleRulerPainter({
    required this.fraction,
    required this.showMarker,
    required this.color,
  });

  final double fraction;
  final bool showMarker;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double centerY = size.height / 2;
    final double pad = 4.0;
    final double innerW = (size.width - pad * 2).clamp(1.0, double.infinity);
    final int tickCount = (innerW / 6.0).floor().clamp(8, 96);
    final double f = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;
    final int activeIndex = (f * (tickCount - 1)).round();

    final Paint tickPaint = Paint()..isAntiAlias = true;
    for (int i = 0; i < tickCount; i++) {
      final double x = pad + innerW * (i / (tickCount - 1));
      final bool active = i <= activeIndex;
      final double tickHeight = active ? 8.0 : 5.0;
      tickPaint.color = active
          ? color.withValues(alpha: 0.82)
          : color.withValues(alpha: 0.22);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, centerY),
            width: 1.6,
            height: tickHeight,
          ),
          const Radius.circular(0.8),
        ),
        tickPaint,
      );
    }

    // 两端端帽（参照参考图刻度尺两端的粗端线）。
    final Paint capPaint = Paint()
      ..isAntiAlias = true
      ..color = color.withValues(alpha: 0.78);
    for (final double x in <double>[1.6, size.width - 1.6]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, centerY),
            width: 2.4,
            height: 16.0,
          ),
          const Radius.circular(1.2),
        ),
        capPaint,
      );
    }

    if (!showMarker) return;
    final double markerX = pad + innerW * f;
    final Paint markerPaint = Paint()
      ..isAntiAlias = true
      ..color = color.withValues(alpha: 0.96);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(markerX, centerY),
          width: 2.6,
          height: 22.0,
        ),
        const Radius.circular(1.3),
      ),
      markerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScaleRulerPainter old) {
    return old.fraction != fraction ||
        old.showMarker != showMarker ||
        old.color != color;
  }
}

/// FlClash 风格分组容器：一张圆角表面里放多行选项，行间用内缩细线分隔。
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: SurfaceLevel.card.colorOf(cs),
        borderRadius: AppRadius.all(AppCorner.xl),
      ),
      child: ClipRRect(
        borderRadius: AppRadius.all(AppCorner.xl),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (int i = 0; i < children.length; i++) ...<Widget>[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 52,
                    color: cs.outlineVariant.withValues(alpha: 0.55),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// FlClash 风格设置行：左图标、标题（+ 可选说明）、右侧状态值、chevron。
///
/// 按压走 [MotionPressable] 的形变反馈；右侧按 shell 的 [DockGutterScope]
/// 避让浮动 Dock（只影响行内尾部内容，不给页面加整块底部空白）。
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.glyph,
    required this.title,
    this.subtitle,
    this.trailing = '',
    this.onTap,
  });

  final Glyph glyph;
  final String title;
  final String? subtitle;
  final String trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double gutter = DockGutterScope.of(context);
    return MotionPressable(
      onTap: onTap,
      restRadius: AppCorner.md,
      pressedRadius: AppCorner.sm,
      color: SurfaceLevel.card.colorOf(cs),
      overlayColor: cs.onSurface,
      semanticLabel: title,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 10, 12 + gutter, 10),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints row) {
              // 右侧状态值最多占行宽的 36%，按行的实际可用宽度约束而不是窗口宽度，
              // 大字号下标题与状态值都能在同一行内收敛。
              final double trailingMax = row.maxWidth.isFinite
                  ? row.maxWidth * 0.36
                  : 128.0;
              return Row(
                children: <Widget>[
                  GlyphIcon(glyph, size: 20, color: cs.onSurfaceVariant),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.callout.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: trailingMax),
                      child: Text(
                        trailing,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ] else
                    const SizedBox(width: 8),
                  GlyphIcon(
                    AppGlyphs.chevronForward,
                    size: 16,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.85),
                  ),
                ],
              );
            },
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
