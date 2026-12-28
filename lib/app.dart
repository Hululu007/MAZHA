import 'package:dynamic_color/dynamic_color.dart';
import 'package:m3_catvod/common/poster_palette.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/app_frame.dart';
import 'package:m3_catvod/config/subscription.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/theme/app_theme.dart';
import 'package:m3_catvod/theme/appearance_scheme.dart';
import 'package:m3_catvod/theme/dynamic_accent.dart';
import 'package:m3_catvod/ui/keyboard_inset_hold.dart';
import 'package:m3_catvod/ui/scroll_behavior.dart';
import 'package:m3_catvod/ui/pan/quark_web_host.dart';
import 'package:m3_catvod/ui/interaction/site_interaction_host.dart';
import 'package:m3_catvod/ui/shell/app_shell.dart';
import 'package:m3_catvod/ui/theme_cross_fade.dart';
import 'package:material_ui/material_ui.dart';

/// App 根节点。结构与 FlClash `Application` 一致：
/// MaterialApp（M3 Expressive 主题 + 跨主题淡入）→ AppFrame（ViewScope /
/// MeasureScope / LiquidGlass 宿主）→ AppShell（底部栏 + 玻璃态侧边栏）。
///
/// 主题的所有开关都来自 `appearanceProvider`（唯一状态源）：
/// 模式 / 主色 / 9 种配色方案 / 六槽 tuple / 对比度 / 反色 / 色盲 /
/// 动态色 / AMOLED（标准·扩展）/ 背景 / 边框 / 阴影 / 字体，改一项整站重算。
class M3CatVodApp extends ConsumerWidget {
  const M3CatVodApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    final locale = appearance.locale;
    // 系统强调色（Material You）优先；用户明确选了主色就用用户的。
    final accent = ref.watch(systemAccentProvider).value;
    final customization = customizationTokensOf(appearance);

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return ValueListenableBuilder<Color?>(
          valueListenable: PosterPalette.monetSeed,
          builder: (BuildContext context, Color? imageSeed, Widget? _) {
            final ColorScheme lightScheme = resolveAppearanceScheme(
              appearance,
              brightness: Brightness.light,
              accent: accent,
              imageSeed: imageSeed,
              dynamicBase: lightDynamic,
            );
            final ColorScheme darkScheme = resolveAppearanceScheme(
              appearance,
              brightness: Brightness.dark,
              accent: accent,
              imageSeed: imageSeed,
              dynamicBase: darkDynamic,
            );

            return MaterialApp(
              title: appName,
              debugShowCheckedModeBanner: false,
              navigatorKey: appNavigatorKey,
              onNavigationNotification: (_) => true,
              localizationsDelegates: const [
                AppStrings.delegate,
                M3UiLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppStrings.supportedLocales,
              locale: locale,
              scrollBehavior: const BaseScrollBehavior(),
              themeMode: appearance.themeMode,
              theme: buildAppTheme(
                colorScheme: lightScheme,
                brightness: Brightness.light,
                fontFamily: appearance.fontFamily,
                customization: customization,
                appBackgroundEnabled: appearance.appBackground.enabled,
              ),
              darkTheme: buildAppTheme(
                colorScheme: darkScheme,
                brightness: Brightness.dark,
                fontFamily: appearance.fontFamily,
                customization: customization,
                appBackgroundEnabled: appearance.appBackground.enabled,
              ),
              themeAnimationStyle: AnimationStyle.noAnimation,
              builder: (context, child) => ThemeCrossFade(
                child: AppFrame(
                  child: SiteInteractionHost(
                    child: Stack(
                      children: <Widget>[
                        ?child,
                        // 常驻的夸克网页内核（1×1 不可见），云盘接口靠它带会话。
                        const Positioned(
                          left: 0,
                          top: 0,
                          child: QuarkWebHost(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              home: const KeyboardInsetHold(child: AppShell()),
            );
          },
        );
      },
    );
  }
}
