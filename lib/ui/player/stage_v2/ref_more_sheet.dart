import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/dev/hls_probe.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/player/panels/player_panel.dart';

/// 「更多」面板的内容（只提供内容，不自画表面）。
///
/// 表面、抓手、圆角、关闭键、弹簧与触觉由 [PlayerPanelScaffold] /
/// `showPlayerPanel` 统一提供。
///
/// **P5-4-R4 去重**：播放器表面已有独立入口的一律不在这里出现——
/// - 选集 → 右下角选集胶囊（`PlayerEpisodesCapsule`）；
/// - 画面比例 → 右上 Floating Toolbar 的比例图标；
/// - 音轨 → 右上 Toolbar；
/// - 字幕 → 右上 Toolbar；
/// - 锁定 → 左下角锁定胶囊；
/// - 播放/暂停、±10 秒 → 中央相连控制组。
/// 这里只留「播放器表面没有入口」的能力。
enum RefMoreAction {
  quality,
  speed,
  switchLine,
  refreshSession,
  reparse,
}

class RefMoreSheet extends StatelessWidget {
  const RefMoreSheet({
    super.key,
    required this.speedLabel,
    required this.qualitySummary,
    required this.hasLines,
    required this.onAction,
  });

  final String speedLabel;

  /// 当前清晰度摘要（真实档位或模式，由舞台按回读结果给出；未知就写未知）。
  final String qualitySummary;
  final bool hasLines;
  final ValueChanged<RefMoreAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const PlayerPanelSection('播放'),
        PlayerPanelRow(
          label: '清晰度',
          icon: const Icon(Icons.high_quality_rounded),
          trailing: qualitySummary,
          onTap: () => onAction(RefMoreAction.quality),
        ),
        PlayerPanelRow(
          label: '播放速度',
          icon: const Icon(Icons.speed_rounded),
          trailing: speedLabel,
          onTap: () => onAction(RefMoreAction.speed),
        ),
        const PlayerPanelSection('线路与连接'),
        if (hasLines)
          PlayerPanelRow(
            label: '切换线路',
            icon: const Icon(Icons.alt_route_rounded),
            detail: '换一条站源线路',
            onTap: () => onAction(RefMoreAction.switchLine),
          ),
        PlayerPanelRow(
          label: '刷新会话',
          icon: const Icon(Icons.refresh_rounded),
          detail: '重新建立播放会话',
          onTap: () => onAction(RefMoreAction.refreshSession),
        ),
        PlayerPanelRow(
          label: '重新解析',
          icon: const Icon(Icons.autorenew_rounded),
          detail: '重新取一次播放地址',
          onTap: () => onAction(RefMoreAction.reparse),
        ),
        // P5-3-4-α-R1 §四：调试专用 HLS 测试源。`kHlsProbe` 是编译期常量，
        // 默认构建里整段被消掉 —— 正式包不会出现任何测试源入口。
        if (kHlsProbe) ...<Widget>[
          const PlayerPanelSection('测试源（仅调试构建）'),
          for (final HlsProbePreset preset in kHlsProbePresets)
            PlayerPanelRow(
              label: preset.label,
              icon: const Icon(Icons.playlist_play_rounded),
              trailing: hlsProbeSelection.value?.id == preset.id ? '使用中' : null,
              detail: '加载真实 ${preset.variants} 档 Master Playlist',
              onTap: () {
                hlsProbeSelection.value = preset;
                onAction(RefMoreAction.refreshSession);
              },
            ),
          if (hlsProbeSelection.value != null)
            PlayerPanelRow(
              label: '回到真实片源',
              icon: const Icon(Icons.restart_alt_rounded),
              detail: '清掉测试源覆盖',
              onTap: () {
                hlsProbeSelection.value = null;
                onAction(RefMoreAction.refreshSession);
              },
            ),
        ],
        const SizedBox(height: ExpressiveTokens.space2),
      ],
    );
  }
}
