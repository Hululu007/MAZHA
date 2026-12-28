import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:m3_catvod/dev/material_glass/material_glass.dart';
import 'package:m3_catvod/dev/material_glass/material_glass_page.dart';
import 'package:m3_catvod/theme/app_theme.dart';
import 'package:m3_catvod/theme/color_scheme.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const MaterialGlassPrototypeApp());
}

/// P14-H 独立原型应用：`flutter run -t lib/dev/material_glass/material_glass_main.dart`。
///
/// 它不使用 Riverpod 或生产路由，也不接入 `lib/main.dart`；实际生产采用
/// 仍由 P14-H 报告中的边界另行决定。原型页的评审档位在这里映射为唯一的
/// [LiquidGlassScope]，并统一由 [LiquidGlassHost] 提供抓帧。
class MaterialGlassPrototypeApp extends StatefulWidget {
  const MaterialGlassPrototypeApp({super.key});

  @override
  State<MaterialGlassPrototypeApp> createState() =>
      _MaterialGlassPrototypeAppState();
}

class _MaterialGlassPrototypeAppState extends State<MaterialGlassPrototypeApp> {
  final ValueNotifier<MaterialGlassTier> _tier =
      ValueNotifier<MaterialGlassTier>(MaterialGlassTier.standard);

  @override
  void dispose() {
    _tier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = resolveColorScheme(
      brightness: Brightness.dark,
      seed: const Color(kDefaultPrimaryColor),
      style: ColorStyle.vivid,
      pureBlack: true,
    );
    return MaterialApp(
      title: 'MaterialGlass Prototype',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: Brightness.dark, colorScheme: scheme),
      builder: (BuildContext context, Widget? child) {
        return ValueListenableBuilder<MaterialGlassTier>(
          valueListenable: _tier,
          child: child ?? const SizedBox.shrink(),
          builder:
              (BuildContext context, MaterialGlassTier tier, Widget? page) {
                final bool enabled = tier != MaterialGlassTier.solid;
                return LiquidGlassScope(
                  enabled: enabled,
                  quality: tier == MaterialGlassTier.ultra
                      ? LiquidGlassQuality.ultra
                      : LiquidGlassQuality.standard,
                  child: LiquidGlassHost(
                    enabled: enabled,
                    child: page ?? const SizedBox.shrink(),
                  ),
                );
              },
        );
      },
      home: MaterialGlassPrototypePage(tier: _tier),
    );
  }
}
