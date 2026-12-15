import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/dev/hls_probe.dart';
import 'package:m3_catvod/ui/expressive/expressive_geometry_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/player/panels/player_panel.dart';

/// 「更多」面板的内容（只提供内容，不自画表面）。
///
/// 表面、抓手、圆角、关闭键、弹簧与触觉由 [PlayerPanelScaffold] /
/// `showPlayerPanel` 统一提供。
///
/// **P5-4-R6（E 阶段）**：改成 **Vertical menu with gap**——
/// 菜单项竖直排列、项与项之间留出明确间距、每一项是独立的圆角表面
/// （按压反馈按**各自菜单项轮廓**裁剪，不再是一整块密集列表，也不复制
/// 右上 Connected button group 的相连视觉）。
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

/// 更多菜单项之间的间距（dp）。`Vertical menu with gap` 的「gap」。
const double kMoreMenuItemGap = 12;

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
        _MoreMenuItem(
          label: '清晰度',
          icon: Icons.high_quality_rounded,
          trailing: qualitySummary,
          onTap: () => onAction(RefMoreAction.quality),
        ),
        _MoreMenuItem(
          label: '播放速度',
          icon: Icons.speed_rounded,
          trailing: speedLabel,
          onTap: () => onAction(RefMoreAction.speed),
        ),
        const PlayerPanelSection('线路与连接'),
        if (hasLines)
          _MoreMenuItem(
            label: '切换线路',
            icon: Icons.alt_route_rounded,
            detail: '换一条站源线路',
            onTap: () => onAction(RefMoreAction.switchLine),
          ),
        _MoreMenuItem(
          label: '刷新会话',
          icon: Icons.refresh_rounded,
          detail: '重新建立播放会话',
          onTap: () => onAction(RefMoreAction.refreshSession),
        ),
        _MoreMenuItem(
          label: '重新解析',
          icon: Icons.autorenew_rounded,
          detail: '重新取一次播放地址',
          onTap: () => onAction(RefMoreAction.reparse),
        ),
        // P5-3-4-α-R1 §四：调试专用 HLS 测试源。`kHlsProbe` 是编译期常量，
        // 默认构建里整段被消掉 —— 正式包不会出现任何测试源入口。
        if (kHlsProbe) ...<Widget>[
          const PlayerPanelSection('测试源（仅调试构建）'),
          for (final HlsProbePreset preset in kHlsProbePresets)
            _MoreMenuItem(
              label: preset.label,
              icon: Icons.playlist_play_rounded,
              detail: '加载真实 ${preset.variants} 档 Master Playlist',
              trailing: hlsProbeSelection.value?.id == preset.id ? '使用中' : null,
              selected: hlsProbeSelection.value?.id == preset.id,
              onTap: () {
                hlsProbeSelection.value = preset;
                onAction(RefMoreAction.refreshSession);
              },
            ),
          if (hlsProbeSelection.value != null)
            _MoreMenuItem(
              label: '回到真实片源',
              icon: Icons.restart_alt_rounded,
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

/// 更多菜单的一个独立条目：竖直菜单项 + 项间 gap + 按自身轮廓裁剪的按压反馈。
class _MoreMenuItem extends StatelessWidget {
  const _MoreMenuItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.detail,
    this.trailing,
    this.selected = false,
  });

  final String label;
  final IconData icon;
  final String? detail;
  final String? trailing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final PlayerPanelSkin colors = PlayerPanelSkin.of(context);
    final Color fg = selected ? colors.accent : colors.label;
    final String semanticLabel = detail == null ? label : '$label，$detail';
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: kMoreMenuItemGap),
        child: MotionPressable(
          onTap: onTap,
          // 每项固定用自己的圆角轮廓（cornerLg=20）：按压收角由
          // ExpressivePressGeometry 按同一轮廓推导，裁剪不会跨到相邻项。
          restRadius: ExpressiveTokens.cornerLg,
          pressedRadius: ExpressivePressGeometry.pressedFrom(
            ExpressiveTokens.cornerLg,
            level: ExpressivePressLevel.light,
          ),
          color: colors.rowSurface,
          haptic: true,
          hapticLevel: ExpressiveHapticLevel.selection,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 22, color: fg),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        label,
                        style: TextStyle(
                          color: fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      if (detail != null && detail!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          detail!,
                          style: TextStyle(
                            color: colors.detail,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null && trailing!.isNotEmpty)
                  Text(
                    trailing!,
                    style: TextStyle(
                      color: selected ? colors.accent : colors.detail,
                      fontSize: 12.5,
                      height: 1.2,
                    ),
                  ),
                if (selected) ...<Widget>[
                  const SizedBox(width: 6),
                  Icon(Icons.check_rounded, size: 18, color: colors.accent),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
