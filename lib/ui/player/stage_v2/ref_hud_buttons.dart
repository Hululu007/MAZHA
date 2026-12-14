import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/motion.dart';

import 'ref_hud_surface.dart';
import 'ref_hud_tokens.dart';

/// P5-4-R3：HUD 控件全部改用 **M3 Expressive 形态**（任务书 §2/§3/§4/§5/§6）。
///
/// 造型一律来自 M3 语义，不再自造：
/// - 返回：横向椭圆（stadium）+ 返回箭头；
/// - 右上 Floating Toolbar：一个胶囊内三段相连的图标工具；
/// - 中央：相连的三段式控制组，中央段主操作（primary 容器）；
/// - 锁定：胶囊，选中态走 `secondaryContainer`；
/// - 画面比例：纯图标圆形按钮。
///
/// 材质统一走 [PlayerHudSurface]（= 全局液态玻璃设置），颜色统一走 `ColorScheme`
/// 与全局动态色（`PlayerPalette` 由调用方注入到进度条与主操作强调色）。

/// 左上：横向椭圆返回按钮（替换原来的 X 关闭按钮）。
class PlayerHudBackButton extends StatelessWidget {
  const PlayerHudBackButton({
    super.key,
    required this.onTap,
    this.label = '返回',
  });

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double w = PlayerHudTokens.backIcon + PlayerHudTokens.backPadH * 2;
    return Semantics(
      button: true,
      label: label,
      child: SizedBox(
        height: PlayerHudTokens.minTapTarget,
        child: Center(
          child: PlayerHudSurface(
            borderRadius: BorderRadius.circular(PlayerHudTokens.backRadius),
            child: InkWell(
              onTap: () {
                ExpressiveHaptics.press();
                onTap();
              },
              customBorder: const StadiumBorder(),
              child: SizedBox(
                width: w,
                height: PlayerHudTokens.backHeight,
                child: Icon(
                  Icons.arrow_back_rounded,
                  size: PlayerHudTokens.backIcon,
                  color: PlayerHudTokens.foreground(scheme),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 右上：M3 Expressive Floating Toolbar —— 字幕 / 音轨 / 设置 三段相连。
class PlayerHudToolbar extends StatelessWidget {
  const PlayerHudToolbar({
    super.key,
    required this.onSubtitle,
    required this.onAudio,
    required this.onSettings,
    this.subtitleActive = false,
    this.audioActive = false,
  });

  final VoidCallback onSubtitle;
  final VoidCallback onAudio;
  final VoidCallback onSettings;
  final bool subtitleActive;
  final bool audioActive;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double seg = PlayerHudTokens.toolbarSegment;
    final Widget seam = SizedBox(
      width: PlayerHudTokens.toolbarSeam,
      child: Center(
        child: Container(
          width: 1,
          height: PlayerHudTokens.toolbarHeight * 0.42,
          color: scheme.onSurface.withValues(alpha: 0.14),
        ),
      ),
    );
    // 固定 48dp 高度：M3 Floating Toolbar 的高度是组件属性，不随父约束拉伸。
    return SizedBox(
      height: PlayerHudTokens.toolbarHeight,
      child: PlayerHudSurface(
        borderRadius: BorderRadius.circular(PlayerHudTokens.toolbarRadius),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _ToolbarSegment(
              icon: Icons.subtitles_rounded,
              label: '字幕',
              size: seg,
              active: subtitleActive,
              onTap: onSubtitle,
            ),
            seam,
            _ToolbarSegment(
              icon: Icons.audiotrack_rounded,
              label: '音轨',
              size: seg,
              active: audioActive,
              onTap: onAudio,
            ),
            seam,
            _ToolbarSegment(
              icon: Icons.settings_rounded,
              label: '更多设置',
              size: seg,
              onTap: onSettings,
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolbarSegment extends StatelessWidget {
  const _ToolbarSegment({
    required this.icon,
    required this.label,
    required this.size,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final double size;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: InkWell(
        onTap: () {
          ExpressiveHaptics.selection();
          onTap();
        },
        child: SizedBox(
          width: size,
          height: PlayerHudTokens.toolbarHeight,
          child: Icon(
            icon,
            size: PlayerHudTokens.toolbarIcon,
            color: active
                ? scheme.primary
                : PlayerHudTokens.foreground(scheme),
          ),
        ),
      ),
    );
  }
}

/// 中央：相连的三段式播放控制组（−10 / 播放暂停 / +10）。
///
/// 中央段是**唯一主操作**：占 3 份宽、M3 primary 容器、图标 30dp；
/// 两侧各占 2 份宽、透明底、图标 24dp。三段共享一个胶囊外轮廓，中间只留 2dp 接缝。
class PlayerPlaybackGroup extends StatelessWidget {
  const PlayerPlaybackGroup({
    super.key,
    required this.playing,
    required this.buffering,
    required this.onPlayPause,
    required this.onSeekBy,
    this.accent,
    this.width = 224,
  });

  final bool playing;
  final bool buffering;
  final VoidCallback onPlayPause;
  final ValueChanged<int> onSeekBy;

  /// 全局动态强调色（Logo / 海报主色），缺省回落 `scheme.primary`。
  final Color? accent;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color primary = accent ?? scheme.primary;
    // 减少动效判定只有 ExpressiveSpringProfile 一处实现，控件层只做委托。
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    // P5-2：控件层统一从 ExpressiveSpringProfile 取时长（light 档），
    // 减少动效由 durationFor 内部降档，不在这里另立一套时长。
    final Duration fade = ExpressiveSpringProfile.durationFor(context);
    return SizedBox(
      width: width,
      child: PlayerHudSurface(
        borderRadius: BorderRadius.circular(PlayerHudTokens.groupRadius),
        child: SizedBox(
          height: PlayerHudTokens.groupHeight,
          child: Row(
            children: <Widget>[
              Expanded(
                flex: PlayerHudTokens.groupSideFlexInt,
                child: _GroupSegment(
                  label: '后退 10 秒',
                  onTap: () => onSeekBy(-10),
                  icon: Icons.replay_10_rounded,
                  iconSize: PlayerHudTokens.groupIcon,
                  foreground: PlayerHudTokens.foreground(scheme),
                ),
              ),
              Expanded(
                flex: PlayerHudTokens.groupHeroFlexInt,
                child: _GroupSegment(
                  label: playing ? '暂停' : '播放',
                  primary: true,
                  fill: primary,
                  foreground: _onColor(primary),
                  onTap: onPlayPause,
                  iconSize: PlayerHudTokens.groupHeroIcon,
                  child: AnimatedSwitcher(
                    duration: reduce ? Duration.zero : fade,
                    switchInCurve: AppMotion.enter,
                    switchOutCurve: AppMotion.exit,
                    // Reduce Motion：只保留淡入淡出，不做缩放。
                    transitionBuilder: (Widget child, Animation<double> a) =>
                        reduce
                        ? FadeTransition(opacity: a, child: child)
                        : FadeTransition(
                            opacity: a,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: 0.86,
                                end: 1,
                              ).animate(a),
                              child: child,
                            ),
                          ),
                    child: buffering
                        ? SizedBox(
                            key: const ValueKey<String>('buffering'),
                            width: 22,
                            height: 22,
                            child: ExpressiveLoadingIndicator(
                              size: 22,
                              color: _onColor(primary),
                            ),
                          )
                        : Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            key: ValueKey<bool>(playing),
                            size: PlayerHudTokens.groupHeroIcon,
                            color: _onColor(primary),
                          ),
                  ),
                ),
              ),
              Expanded(
                flex: PlayerHudTokens.groupSideFlexInt,
                child: _GroupSegment(
                  label: '前进 10 秒',
                  onTap: () => onSeekBy(10),
                  icon: Icons.forward_10_rounded,
                  iconSize: PlayerHudTokens.groupIcon,
                  foreground: PlayerHudTokens.foreground(scheme),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupSegment extends StatelessWidget {
  const _GroupSegment({
    required this.label,
    required this.onTap,
    this.icon,
    this.child,
    this.iconSize = PlayerHudTokens.groupIcon,
    this.foreground,
    this.primary = false,
    this.fill,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? child;
  final double iconSize;
  final Color? foreground;
  final bool primary;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: () {
          if (primary) {
            ExpressiveHaptics.press();
          } else {
            ExpressiveHaptics.selection();
          }
          onTap();
        },
        customBorder: const StadiumBorder(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: primary ? fill : Colors.transparent,
            borderRadius: BorderRadius.circular(PlayerHudTokens.groupRadius),
          ),
          child: Center(
            child: child ??
                Icon(icon, size: iconSize, color: foreground),
          ),
        ),
      ),
    );
  }
}

/// 左下：锁定胶囊（M3 选中态用 `secondaryContainer`）。
class PlayerLockCapsule extends StatelessWidget {
  const PlayerLockCapsule({
    super.key,
    required this.locked,
    required this.onTap,
    this.accent,
  });

  final bool locked;
  final VoidCallback onTap;

  /// 全局动态取色的强调色（媒体 Logo/海报主色）。与中央控制组同源，
  /// 保证锁定激活态和播放键是同一套颜色，而不是各自取一套。
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: locked,
      label: locked ? '解锁' : '锁定',
      child: PlayerHudSurface(
        borderRadius: BorderRadius.circular(PlayerHudTokens.lockRadius),
        child: InkWell(
          onTap: () {
            ExpressiveHaptics.toggle();
            onTap();
          },
          customBorder: const StadiumBorder(),
          child: Container(
            height: PlayerHudTokens.lockHeight,
            constraints: const BoxConstraints(
              minWidth: PlayerHudTokens.lockMinWidth,
            ),
            decoration: locked
                ? BoxDecoration(
                    color: accent ?? scheme.secondaryContainer,
                    borderRadius:
                        BorderRadius.circular(PlayerHudTokens.lockRadius),
                  )
                : null,
            child: Icon(
              locked ? Icons.lock_rounded : Icons.lock_open_rounded,
              size: PlayerHudTokens.lockIcon,
              color: locked
                  ? (accent == null
                        ? scheme.onSecondaryContainer
                        : _onColor(accent!))
                  : PlayerHudTokens.foreground(scheme),
            ),
          ),
        ),
      ),
    );
  }
}

/// 右下：画面比例（纯图标，点击即切下一档，不弹任何面板）。
class PlayerAspectButton extends StatelessWidget {
  const PlayerAspectButton({
    super.key,
    required this.onTap,
    required this.aspectLabel,
  });

  final VoidCallback onTap;

  /// 仅用于无障碍语义（界面不显示文字）。
  final String aspectLabel;

  /// 当前比例对应的图标：状态变化体现在图标上，而不是文字胶囊。
  /// 传入 `null` 时退回通用比例图标。
  static IconData iconFor(String label) => switch (label) {
    '自适应' => Icons.fit_screen_rounded,
    '16:9' => Icons.crop_16_9_rounded,
    '4:3' => Icons.crop_7_5_rounded,
    '充满' => Icons.fullscreen_rounded,
    _ => Icons.aspect_ratio_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '画面比例 $aspectLabel，点按切换下一个',
      child: PlayerHudSurface(
        borderRadius: BorderRadius.circular(PlayerHudTokens.aspectSize / 2),
        child: InkWell(
          onTap: () {
            ExpressiveHaptics.selection();
            onTap();
          },
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: PlayerHudTokens.aspectSize,
            height: PlayerHudTokens.aspectSize,
            child: Icon(
              iconFor(aspectLabel),
              size: PlayerHudTokens.aspectIcon,
              color: PlayerHudTokens.foreground(scheme),
            ),
          ),
        ),
      ),
    );
  }
}

Color _onColor(Color background) {
  final double l = background.computeLuminance();
  return l > 0.5 ? const Color(0xFF1B1B1F) : const Color(0xFFFFFFFF);
}
