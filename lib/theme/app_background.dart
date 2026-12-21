import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:m3_catvod/theme/app_background_palettes.dart';
import 'package:material_ui/material_ui.dart';

/// 应用背景模式 —— 迁移自 ImageToolbox `AppBackground.kt`：
/// `Mode.Gradient`（渐变）与 `Mode.Photo`（照片）。
///
/// 适配说明：MAZHA 未引入相册/图片选择依赖，Photo 模式用 10 个内置风景
/// 场景渐变（对应 ImageToolbox 的 10 张内置照片）呈现，`Custom` 依赖系统
/// 相册暂不提供（见迁移报告「适配与偏离」）。
enum AppBackgroundMode {
  gradient('渐变'),
  photo('场景');

  const AppBackgroundMode(this.label);
  final String label;
}

/// 内置背景场景（对应 ImageToolbox Photo 的 10 个内置风景）。
enum AppBackgroundScene {
  coast('海岸', [Color(0xFF0B4F6C), Color(0xFF01A0A3), Color(0xFFF6E27F)]),
  hills('丘陵', [Color(0xFF1B4332), Color(0xFF40916C), Color(0xFFB7E4C7)]),
  mountains('群山', [Color(0xFF2C3E50), Color(0xFF6C7A89), Color(0xFFDDE6ED)]),
  forest('森林', [Color(0xFF0B3D2E), Color(0xFF2D6A4F), Color(0xFF95D5B2)]),
  sunset('日落', [Color(0xFF3D1E6D), Color(0xFFE3557B), Color(0xFFFFC371)]),
  desert('沙漠', [Color(0xFF7F5539), Color(0xFFDDB892), Color(0xFFF4E6C8)]),
  arctic('极地', [Color(0xFF1B3B6F), Color(0xFF5C9EAD), Color(0xFFD6F1FF)]),
  cherryBlossom('樱花', [Color(0xFF6D2E46), Color(0xFFE89BB3), Color(0xFFFFE3EC)]),
  aurora('极光', [Color(0xFF071A2B), Color(0xFF00C9A7), Color(0xFF8E7DFF)]),
  waterfall('瀑布', [Color(0xFF0F2027), Color(0xFF2C9AB7), Color(0xFFB2F7EF)]);

  const AppBackgroundScene(this.label, this.colors);
  final String label;
  final List<Color> colors;
}

/// 应用背景设置（字段与 ImageToolbox `AppBackground` 对应）。
class AppBackgroundSettings {
  const AppBackgroundSettings({
    this.enabled = false,
    this.mode = AppBackgroundMode.gradient,
    this.gradient = 'Classic',
    this.angle = 90,
    this.scene = AppBackgroundScene.coast,
    this.transparency = 0.6,
    this.blurRadius = 0,
    this.useBackgroundColors = false,
  });

  final bool enabled;
  final AppBackgroundMode mode;

  /// 渐变预设名（[kBackgroundGradientPalettes] 的 key）。
  final String gradient;

  /// 渐变角度（度）。
  final double angle;

  final AppBackgroundScene scene;

  /// 0 = 完全不透明，1 = 完全透明（ImageToolbox 默认 0.6）。
  final double transparency;

  /// 模糊半径 0..32。
  final double blurRadius;

  /// 是否用背景取色作为主题种子（ImageToolbox `useBackgroundColors`）。
  final bool useBackgroundColors;

  bool get hasBackgroundColors => enabled && useBackgroundColors;

  List<Color> resolveColors() {
    if (mode == AppBackgroundMode.photo) {
      return scene.colors;
    }
    final List<int>? values =
        kBackgroundGradientPalettes[gradient] ??
        kBackgroundGradientPalettes['Classic'];
    if (values == null || values.isEmpty) {
      return const <Color>[Color(kDefaultBackgroundSeed), Color(0xFF1E88E5)];
    }
    return values.map((int value) => Color(value)).toList(growable: false);
  }

  /// 取背景主色作为主题种子。
  Color get primaryColor => resolveColors().first;

  AppBackgroundSettings copyWith({
    bool? enabled,
    AppBackgroundMode? mode,
    String? gradient,
    double? angle,
    AppBackgroundScene? scene,
    double? transparency,
    double? blurRadius,
    bool? useBackgroundColors,
  }) {
    return AppBackgroundSettings(
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      gradient: gradient ?? this.gradient,
      angle: (angle ?? this.angle).clamp(0.0, 360.0),
      scene: scene ?? this.scene,
      transparency: (transparency ?? this.transparency).clamp(0.0, 1.0),
      blurRadius: (blurRadius ?? this.blurRadius).clamp(0.0, 32.0),
      useBackgroundColors:
          useBackgroundColors ?? this.useBackgroundColors,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'mode': mode.name,
    'gradient': gradient,
    'angle': angle,
    'scene': scene.name,
    'transparency': transparency,
    'blurRadius': blurRadius,
    'useBackgroundColors': useBackgroundColors,
  };

  factory AppBackgroundSettings.fromJson(Map<String, Object?> json) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final T value in values) {
        if (value.name == name) {
          return value;
        }
      }
      return fallback;
    }

    final String gradient = json['gradient'] as String? ?? 'Classic';
    return AppBackgroundSettings(
      enabled: json['enabled'] as bool? ?? false,
      mode: pick(
        AppBackgroundMode.values,
        json['mode'],
        AppBackgroundMode.gradient,
      ),
      gradient: kBackgroundGradientPalettes.containsKey(gradient)
          ? gradient
          : 'Classic',
      angle: (json['angle'] as num?)?.toDouble() ?? 90,
      scene: pick(
        AppBackgroundScene.values,
        json['scene'],
        AppBackgroundScene.coast,
      ),
      transparency: (json['transparency'] as num?)?.toDouble() ?? 0.6,
      blurRadius: (json['blurRadius'] as num?)?.toDouble() ?? 0,
      useBackgroundColors: json['useBackgroundColors'] as bool? ?? false,
    );
  }
}

const int kDefaultBackgroundSeed = 0xFF05051A;

/// 背景层：`settings.enabled` 打开时把渐变/场景画在 [child] 下面。
/// 不拦截触摸、不进入无障碍树；模糊用 ImageFiltered 实现。
class AppBackgroundLayer extends StatelessWidget {
  const AppBackgroundLayer({
    super.key,
    required this.settings,
    required this.child,
  });

  final AppBackgroundSettings settings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!settings.enabled) {
      return child;
    }
    // 背景层始终满不透明绘制；「透明度」通过表面族 alpha 控制透出比例
    // （见 appearance_scheme.dart 的 _fadeSurfaceFamily，对齐 ImageToolbox
    // withAppBackground：surface alpha = 1 - easeOutQuad(t) * 0.38 / 0.30）。
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(child: _BackgroundPaint(settings: settings)),
          ),
        ),
        child,
      ],
    );
  }
}

class _BackgroundPaint extends StatelessWidget {
  const _BackgroundPaint({required this.settings});

  final AppBackgroundSettings settings;

  @override
  Widget build(BuildContext context) {
    final List<Color> colors = settings.resolveColors();
    final double rad = settings.angle * math.pi / 180;
    final Alignment direction = Alignment(math.cos(rad), math.sin(rad));
    Widget paint = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-direction.x, -direction.y),
          end: direction,
          colors: colors,
        ),
      ),
      child: const SizedBox.expand(),
    );
    if (settings.blurRadius > 0.5) {
      final double sigma = settings.blurRadius;
      paint = ClipRect(
        child: Transform.scale(
          scale: 1 + sigma / 64,
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: paint,
          ),
        ),
      );
    }
    return paint;
  }
}
