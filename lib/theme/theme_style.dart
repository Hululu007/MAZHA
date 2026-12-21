import 'package:flutter/material.dart' show Color;
import 'package:material_ui/material_ui.dart' show DynamicSchemeVariant;

/// 主题相关的枚举与调色板，1:1 对应 FlClash `lib/enum/enum.dart` +
/// `lib/common/color.dart` + `lib/common/constant.dart`：
///
/// - `ColorStyle`（原 MAZHA 4 种 → R1 迁移扩展为 ImageToolbox `PaletteStyle`
///   的 9 种配色方案）：tonalSpot / neutral / vibrant / expressive / rainbow /
///   fruitSalad / monochrome / fidelity / content，各自映射到
///   material_color_utilities 的 `Variant`
/// - `LiquidGlassMode { none, standard, ultra }`
/// - `TabAnimation { slide, fade }`
/// - 导航栏 `floating`（自定义 dock）/ `docked`（Material NavigationBar）
/// - `AppIconShape`（图标/入口容器形状，ImageToolbox `IconShape`/`ShapeType`）
///
/// 旧枚举值（vivid / tinted / soft / monochrome）以静态别名保留，旧存档里
/// 的字符串在 `AppearanceSettings.fromJson` 中映射：vivid/tinted→content、
/// soft→tonalSpot、monochrome→monochrome。
enum ColorStyle {
  tonalSpot('柔和色调', DynamicSchemeVariant.tonalSpot),
  neutral('中性', DynamicSchemeVariant.neutral),
  vibrant('鲜明', DynamicSchemeVariant.vibrant),
  expressive('表现力', DynamicSchemeVariant.expressive),
  rainbow('彩虹', DynamicSchemeVariant.rainbow),
  fruitSalad('果昔', DynamicSchemeVariant.fruitSalad),
  monochrome('单色', DynamicSchemeVariant.monochrome),
  fidelity('高保真', DynamicSchemeVariant.fidelity),
  content('内容', DynamicSchemeVariant.content);

  const ColorStyle(this.label, this.variant);

  final String label;
  final DynamicSchemeVariant variant;

  /// 旧版 `ColorStyle.vivid`（= content）。
  static const ColorStyle vivid = ColorStyle.content;

  /// 旧版 `ColorStyle.tinted`（= content）。
  static const ColorStyle tinted = ColorStyle.content;

  /// 旧版 `ColorStyle.soft`（= tonalSpot）。
  static const ColorStyle soft = ColorStyle.tonalSpot;

  /// 旧存档值 → 新枚举（vivid/tinted→content、soft→tonalSpot）。
  static ColorStyle fromLegacyName(String? name) => switch (name) {
    'vivid' || 'tinted' => ColorStyle.content,
    'soft' => ColorStyle.tonalSpot,
    _ => ColorStyle.values.firstWhere(
      (ColorStyle value) => value.name == name,
      orElse: () => ColorStyle.content,
    ),
  };
}

/// 图标/入口容器形状（ImageToolbox `IconShape` + `ShapeType` 的常用子集）。
enum AppIconShape {
  squircle('超椭圆'),
  rounded('圆角'),
  cut('切角'),
  circle('圆形'),
  pill('胶囊');

  const AppIconShape(this.label);

  final String label;
}

enum LiquidGlassMode {
  none('关闭'),
  standard('标准'),
  ultra('高质量');

  const LiquidGlassMode(this.label);

  final String label;
}

enum TabAnimation {
  slide('滑动'),
  fade('淡入');

  const TabAnimation(this.label);

  final String label;
}

enum NavigationBarStyle {
  floating('悬浮'),
  docked('停靠');

  const NavigationBarStyle(this.label);

  final String label;
}

/// FlClash 的默认主色与其 12 色调色板（`defaultPrimaryColor` / `defaultPrimaryColors`）。
const kDefaultPrimaryColor = 0xFF007AFF;

const kDefaultPrimaryColors = <int>[
  0xFF007AFF,
  0xFFCB30E0,
  0xFFFF2D55,
  0xFFFF383C,
  0xFFFF8D28,
  0xFFFFCC00,
  0xFF34C759,
  0xFF8E8E93,
  0xFF5856D6,
  0xFF00C7BE,
  0xFF30B0C7,
  0xFFA2845E,
];

/// 调色板 dot 的颜色（`Color(0xAARRGGBB)` → Color）。
Color colorOfInt(int value) => Color(value);

/// `#RRGGBB` / `#AARRGGBB` / 纯 6 位 hex 解析；失败返回 null。
int? parseHexColor(String raw) {
  var text = raw.trim().replaceAll('#', '');
  if (text.length == 6) {
    text = 'FF$text';
  }
  if (text.length != 8) {
    return null;
  }
  final value = int.tryParse(text, radix: 16);
  return value;
}

String hexOfColor(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// 可选字体（Android 上真正存在的中文字体优先；选 null = 跟系统）。
const kFontFamilies = <String?>[
  null,
  'sans-serif',
  'sans-serif-light',
  'serif',
  'monospace',
  'JetBrainsMono',
];

String fontFamilyLabel(String? family) => switch (family) {
  null => '系统默认',
  'sans-serif' => '无衬线（sans-serif）',
  'sans-serif-light' => '细体（sans-serif-light）',
  'serif' => '衬线（serif）',
  'monospace' => '等宽（monospace）',
  'JetBrainsMono' => 'JetBrains Mono（内置）',
  _ => family,
};
