import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/live/epg_parser.dart';
import 'package:m3_catvod/catvod/live/live_parser.dart';
import 'package:m3_catvod/catvod/live/live_route_tags.dart';
import 'package:m3_catvod/catvod/live/live_probe.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/diag/diag_log.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/tvbox/live_source_manager.dart';
import 'package:m3_catvod/ui/player/player_view.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';

/// 直播页（P4 直播源）。
///
/// 数据来自订阅里的第一条直播源：`repository.loadLive` 取回并按 M3U / TXT 解析，
/// 分组做横向选择、频道做网格。点频道直接用 `PlayerView` 播放直链 ——
/// 播放器里 `player()` 对 `http(s)` 地址走的是既有的直链分支，不需要为直播另开一条。
class LiveView extends ConsumerStatefulWidget {
  const LiveView({
    super.key,
    this.loader,
    this.epgLoader,
    this.onPlay,
    this.urlSelector,
    this.clock,
    this.sources,
    this.sourceLoader,
  });

  /// 取数入口。缺省取订阅第一条直播源；测试注入假数据，不碰网络。
  final Future<LiveLoad?> Function()? loader;

  /// 可选直播源清单：测试或嵌入场景注入；缺省读取当前订阅的 lives。
  final List<TvBoxLive>? sources;

  /// 按源下标取数的测试入口；给了它，切换源时用新下标重新取数。
  final Future<LiveLoad?> Function(int index)? sourceLoader;

  /// 节目单入口（`x-tvg-url`）。缺省走仓库；测试注入假表，不碰网络。
  final Future<EpgTable> Function(String url)? epgLoader;

  /// 播种回调（测试用）：不给就推真实的 `PlayerView`。
  final void Function(
    BuildContext context,
    LiveGroup group,
    LiveChannel channel,
  )?
  onPlay;

  /// 直播地址选择入口：缺省探测备用线路，跳过不可达线路。
  final Future<String> Function(LiveChannel channel)? urlSelector;

  /// 当前时间入口。缺省 `DateTime.now`；测试注入可推进的假时钟。
  final DateTime Function()? clock;

  /// 时钟轮询间隔：页面常开时，「当前节目」要跟着时间走，不能停在打开那一刻。
  static const Duration tickInterval = Duration(seconds: 30);

  @override
  ConsumerState<LiveView> createState() => _LiveViewState();
}

class _LiveViewState extends ConsumerState<LiveView> {
  LiveLoad? _load;
  String? _error;
  bool _loading = true;
  int _liveIndex = 0;
  int _groupIndex = 0;
  String _filter = '';
  int _loadGeneration = 0;

  /// 节目单。取不到就是空表：频道照列，副标题退回地址形态。
  EpgTable _epg = emptyEpg;

  /// 常开页面的时钟：每 30 秒重建一次，「当前节目」才会在整点/半集边界往前走。
  Timer? _ticker;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _start();
    _ticker = Timer.periodic(LiveView.tickInterval, (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final int generation = ++_loadGeneration;
    try {
      final Future<LiveLoad?> Function() loadCall = widget.sourceLoader != null
          ? () => widget.sourceLoader!(_liveIndex)
          : (widget.loader ?? _nativeLoad);
      final LiveLoad? load = await loadCall();
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      final EpgTable loadedEpg = load?.epg ?? emptyEpg;
      setState(() {
        _load = load;
        _loading = false;
        _error = null;
        if (!loadedEpg.isEmpty) {
          _epg = loadedEpg;
        }
      });
      final String epgUrl = load?.playlist.epg ?? '';
      final bool allowNativeEpg =
          widget.loader == null || widget.epgLoader != null;
      if (loadedEpg.isEmpty && epgUrl.isNotEmpty && allowNativeEpg) {
        // 节目单单独拉：慢一点不影响频道先出来。
        unawaited(_loadEpg(epgUrl, generation: generation));
      }
    } on Object catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _error = _friendlyLiveError(error);
        _loading = false;
      });
    }
  }

  String _friendlyLiveError(Object error) {
    final String raw = '$error';
    if (error is TimeoutException || raw.contains('TimeoutException')) {
      return '请求超时，请检查网络连接后重试。';
    }
    if (raw.contains('SocketException') || raw.contains('Failed host lookup')) {
      return '网络不可用，请检查连接后重试。';
    }
    if (error is LiveLoadError) {
      switch (error.kind) {
        case 'http':
          return '直播源服务器返回错误（${error.message}）。';
        case 'empty':
          return '直播源里没有可用频道。';
        case 'format':
          return '直播源内容格式不正确：${error.message}';
        case 'spider':
          return '直播 Spider 返回异常：${error.message}';
        case 'fetch':
          return '拉取直播源失败，请重试。';
      }
    }
    return raw;
  }

  Future<void> _reload() async {
    if (_loading) return;
    setState(() {
      _load = null;
      _error = null;
      _loading = true;
      _epg = emptyEpg;
      _groupIndex = 0;
      _filter = '';
    });
    await _start();
  }

  Future<LiveLoad?> _nativeLoad() async {
    final TvBoxConfig? config = ref.read(subscriptionProvider).value;
    if (config == null || config.lives.isEmpty) {
      return null;
    }
    final int index = _liveIndex.clamp(0, config.lives.length - 1);
    final CatVodRepository repository = ref.read(catVodRepositoryProvider);
    final LiveLoad load = await repository.loadLive(config.lives[index]);
    sourceLog(
      'LIVE page load source=${config.lives[index].name} '
      'groups=${load.playlist.groups.length} '
      'channels=${load.playlist.channelCount} format=${load.format}',
    );
    return load;
  }

  Future<void> _switchLive(int index) async {
    if (widget.loader != null && widget.sourceLoader == null) {
      return;
    }
    if (index == _liveIndex && _error == null) {
      return;
    }
    setState(() {
      _liveIndex = index;
      _load = null;
      _error = null;
      _loading = true;
      _epg = emptyEpg;
      _groupIndex = 0;
      _filter = '';
    });
    await _start();
  }

  Future<void> _loadEpg(String url, {required int generation}) async {
    try {
      final EpgTable table = await (widget.epgLoader ?? _nativeEpg)(url);
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() => _epg = table);
    } on Object {
      // 节目单只是附加信息，失败不能把频道页打成错误态。
    }
  }

  Future<EpgTable> _nativeEpg(String url) {
    return ref.read(catVodRepositoryProvider).loadEpg(url);
  }

  /// 频道 → 节目单里的 channel id：先用 `tvg-id`，再按台名反查，都没有就 null。
  String? _epgIdOf(LiveChannel channel) {
    if (_epg.isEmpty) {
      return null;
    }
    final String tvgId = channel.tvgId.trim();
    if (tvgId.isNotEmpty && _epg.byChannel.containsKey(tvgId)) {
      return tvgId;
    }
    final String name = channel.tvgName.trim().isEmpty
        ? channel.name.trim()
        : channel.tvgName.trim();
    if (_epg.byChannel.containsKey(name)) {
      return name;
    }
    return _epg.channelIdByName(name);
  }

  void _play(LiveGroup group, LiveChannel channel) {
    if (!channel.hasUrl) {
      return;
    }
    final void Function(BuildContext, LiveGroup, LiveChannel)? hook =
        widget.onPlay;
    if (hook != null) {
      hook(context, group, channel);
      return;
    }
    unawaited(_playResolved(group, channel));
  }

  Future<void> _playResolved(LiveGroup group, LiveChannel channel) async {
    final Future<String> Function(LiveChannel channel) selector =
        widget.urlSelector ?? _nativeSelectLiveUrl;
    String url = channel.urls.first;
    try {
      final String selected = (await selector(channel)).trim();
      if (selected.isNotEmpty) {
        url = selected;
      }
    } on Object catch (error) {
      sourceLog('LIVE play select failed channel=${channel.name} error=$error');
    }
    if (!mounted) {
      return;
    }
    sourceLog(
      'LIVE play group=${group.name} channel=${channel.name} '
      'urls=${channel.urls.length} selected=$url',
    );
    await _openPlayer(group, channel, url);
  }

  Future<String> _nativeSelectLiveUrl(LiveChannel channel) {
    return ref.read(catVodRepositoryProvider).selectLiveUrl(channel);
  }

  /// 当前分组里**界面上看得到的**频道（搜索框过滤后），用于「下一个频道」。
  List<LiveChannel> _visibleChannels(LiveGroup group) {
    final String keyword = _filter.trim().toLowerCase();
    if (keyword.isEmpty) {
      return group.channels;
    }
    return group.channels
        .where((LiveChannel c) => c.name.toLowerCase().contains(keyword))
        .toList();
  }

  /// 下一个频道：按界面上过滤后的顺序取，最后一个返回 null（不循环、不编造）。
  LiveChannel? _nextChannelAfter(LiveGroup group, LiveChannel channel) {
    final List<LiveChannel> list = _visibleChannels(group);
    final int i = list.indexWhere(
      (LiveChannel c) =>
          c.name == channel.name &&
          c.urls.isNotEmpty &&
          channel.urls.isNotEmpty &&
          c.urls.first == channel.urls.first,
    );
    if (i < 0 || i + 1 >= list.length) {
      return null;
    }
    return list[i + 1];
  }

  Future<void> _openPlayer(
    LiveGroup group,
    LiveChannel channel,
    String url,
  ) async {
    final LiveChannel? next = _nextChannelAfter(group, channel);
    // 直播一个频道打不开时，文案让用户「换个频道」——这里给一条真能点的路：
    // 播放页把「下一个频道」按钮的结果用 `true` 带回来，我们接着播下一个。
    final bool? again = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PlayerView(
          siteKey: 'live',
          flag: group.name.isEmpty ? '直播' : group.name,
          episodeId: url,
          episodeUrl: url,
          vodName: channel.name,
          episodeName: channel.name,
          // 直播不写观看记录、不存进度（见 PlayerView.isLive）。
          isLive: true,
          hasNextChannel: next != null,
        ),
      ),
    );
    if (!mounted || again != true || next == null) {
      return;
    }
    if (!next.hasUrl) {
      return;
    }
    sourceLog(
      'LIVE play.next from=${channel.name} to=${next.name} of=${group.name}',
    );
    await _playResolved(group, next);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('直播')),
      body: _body(theme),
    );
  }

  List<TvBoxLive> _sources() {
    if (widget.sources != null) {
      return widget.sources!;
    }
    if (widget.loader != null && widget.sourceLoader == null) {
      return const <TvBoxLive>[];
    }
    return ref.read(subscriptionProvider).value?.lives ?? const <TvBoxLive>[];
  }

  Widget _sourceChips(List<TvBoxLive> lives) {
    if (lives.length <= 1) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: ExpressiveChipGroup<int>(
        scrollable: false,
        values: List<int>.generate(lives.length, (int i) => i),
        labelOf: (int i) {
          final String name = lives[i].name.trim();
          return name.isEmpty ? '直播源 ${i + 1}' : name;
        },
        selected: <int>{_liveIndex < lives.length ? _liveIndex : 0},
        onChanged: (Set<int> selected) {
          if (selected.isNotEmpty) {
            unawaited(_switchLive(selected.first));
          }
        },
      ),
    );
  }

  Widget _stateBody(List<TvBoxLive> lives, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _sourceChips(lives),
        Expanded(child: child),
      ],
    );
  }

  Widget _body(ThemeData theme) {
    final List<TvBoxLive> lives = _sources();
    if (_loading) {
      return _stateBody(
        lives,
        const Center(child: ExpressiveLoadingIndicator(size: 28)),
      );
    }
    if (_error != null) {
      return _stateBody(
        lives,
        _hint(
          theme,
          '直播源读取失败',
          _error!,
          action: ExpressiveButton(
            label: '重试',
            variant: ExpressiveButtonVariant.tonal,
            size: ExpressiveButtonSize.small,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            onPressed: () => unawaited(_reload()),
          ),
        ),
      );
    }
    final LiveLoad? load = _load;
    if (load == null) {
      return _stateBody(
        lives,
        _hint(theme, '还没有直播源', '订阅里没有写直播源（lives）。到「订阅」里换一份带直播的配置再来。'),
      );
    }
    final LivePlaylist playlist = load.playlist;
    if (playlist.groups.isEmpty) {
      return _stateBody(
        lives,
        _hint(
          theme,
          '这份直播源解析不出频道',
          '取到 ${load.bytes} 字节，形态 ${load.format.isEmpty ? 'unknown' : load.format}，'
              '既没有分组也没有频道。',
        ),
      );
    }
    final int index = _groupIndex.clamp(0, playlist.groups.length - 1);
    final LiveGroup group = playlist.groups[index];
    final String keyword = _filter.trim().toLowerCase();
    final List<LiveChannel> channels = keyword.isEmpty
        ? group.channels
        : group.channels
              .where((c) => c.name.toLowerCase().contains(keyword))
              .toList();
    final DateTime now = _now;
    // 同名渠道标签按当前（可能被过滤后的）列表算，序号与界面上看到的顺序一致。
    final List<String?> routeTags = liveRouteTags(channels);
    int liveShows = 0;
    for (final LiveChannel channel in group.channels) {
      final String? id = _epgIdOf(channel);
      if (id != null && _epg.programmeAt(id, now) != null) {
        liveShows++;
      }
    }
    final String? note = _epg.isEmpty
        ? null
        : (liveShows > 0
              ? '节目单已加载：${_epg.channelCount} 台 / ${_epg.programmeCount} 条'
              : '节目单已加载（${_epg.channelCount} 台），但这份数据不含当前时段');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _sourceChips(lives),
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            itemCount: playlist.groups.length,
            separatorBuilder: (BuildContext context, int i) =>
                const SizedBox(width: 8),
            itemBuilder: (BuildContext context, int i) {
              final LiveGroup g = playlist.groups[i];
              final bool on = i == index;
              return ExpressiveChip(
                label: g.name.isEmpty ? '未分组' : g.name,
                count: g.channels.length,
                role: ExpressiveChipRole.choice,
                selected: on,
                onTap: () {
                  setState(() {
                    _groupIndex = i;
                    _filter = '';
                  });
                },
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search_rounded, size: 20),
              hintText: '过滤频道名',
            ),
            onChanged: (String value) => setState(() => _filter = value),
          ),
        ),
        Expanded(
          child: channels.isEmpty
              ? _hint(theme, '没有匹配的频道', '这一组里没有名字含「$_filter」的频道。')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (note != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                        child: Text(
                          note,
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    Expanded(
                      // 瓦片尺寸跟着系统字号走：1.0 时 168×56，2.0 时 208×86，
                      // 3.0 时 248×116。写死 56 会在 2.0 倍字号下把副标题裁掉半行
                      // （真机 2308 现场）；上限 3.0 是因为 Android 的字号档最大也就到
                      // 这里，再大的自定义档位按 3.0 处理，避免瓦片无限变大。
                      child: Builder(
                        builder: (BuildContext context) {
                          final double textScale = MediaQuery.textScalerOf(
                            context,
                          ).scale(1).clamp(1.0, 3.0);
                          return GridView.builder(
                            padding:
                                const EdgeInsets.fromLTRB(16, 8, 16, 24) +
                                EdgeInsets.only(bottom: shellTailGap(context)),
                            gridDelegate:
                                SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent:
                                      168 + (textScale - 1) * 40,
                                  mainAxisExtent: 56 + (textScale - 1) * 30,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                ),
                            itemCount: channels.length,
                            itemBuilder: (BuildContext context, int i) {
                              final LiveChannel channel = channels[i];
                              final String? id = _epgIdOf(channel);
                              final EpgProgramme? show = id == null
                                  ? null
                                  : _epg.programmeAt(id, now);
                              return _ChannelTile(
                                channel: channel,
                                theme: theme,
                                nowTitle: show?.title,
                                // 同名渠道（播放列表里同一频道给了多条不同地址）要能分清。
                                routeTag: i < routeTags.length
                                    ? routeTags[i]
                                    : null,
                                onTap: () => _play(group, channel),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _hint(ThemeData theme, String title, String body, {Widget? action}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.live_tv_rounded,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(title, style: AppTextStyle.title3.of(context)),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
            ),
            if (action != null) ...<Widget>[const SizedBox(height: 16), action],
          ],
        ),
      ),
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.channel,
    required this.theme,
    required this.onTap,
    this.nowTitle,
    this.routeTag,
  });

  final LiveChannel channel;
  final ThemeData theme;
  final VoidCallback onTap;

  /// 当前在播节目名（节目单命中时才有）。没有就退回「几路地址」。
  final String? nowTitle;

  /// 同名渠道序号（`源 2/2`）。名字在同一分组里唯一时为 null。
  final String? routeTag;

  @override
  Widget build(BuildContext context) {
    final bool multi = channel.urls.length > 1;
    final String primary = nowTitle?.isNotEmpty == true
        ? nowTitle!
        : (multi ? '${channel.urls.length} 路地址' : '单路地址');
    // 同名渠道标签放在前面：「源 2/2 · 新闻联播」比「新闻联播」更能区分两条入口。
    // 没有节目单命中时只写标签 —— 再拼「单路地址」会把唯一有信息的部分挤出瓦片。
    final String subtitle = routeTag == null
        ? primary
        : (nowTitle?.isNotEmpty == true ? '$routeTag · $primary' : routeTag!);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      shape: AppShape.md,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: <Widget>[
              // 台标：M3U 的 tvg-logo。取不到（没写/404/超时）就退回首字方块，
              // 不占位留白，也不因为一张图挂掉整个网格。
              _ChannelLogo(channel: channel, theme: theme),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: theme.colorScheme.onSurfaceVariant),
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

/// 频道台标（`tvg-logo`）。空值或加载失败都落到首字方块。
class _ChannelLogo extends StatelessWidget {
  const _ChannelLogo({required this.channel, required this.theme});

  static const double size = 26;

  final LiveChannel channel;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final String logo = channel.logo.trim();
    final Widget fallback = _LogoFallback(name: channel.name, theme: theme);
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: AppRadius.all(7),
        child: logo.isEmpty
            ? fallback
            : Image.network(
                logo,
                width: size,
                height: size,
                fit: BoxFit.contain,
                // 台标多是透明 PNG，垫一层底色才看得清。
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class _LogoFallback extends StatelessWidget {
  const _LogoFallback({required this.name, required this.theme});

  final String name;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final String initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
      ),
      child: Center(
        child: Text(
          initial,
          style: AppTextStyle.caption2
              .of(context)
              .copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}
