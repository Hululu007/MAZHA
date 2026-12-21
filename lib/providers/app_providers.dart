import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:m3_catvod/l10n/app_language.dart';
import 'package:m3_catvod/theme/app_background.dart';
import 'package:m3_catvod/theme/color_tuple.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 全局 Navigator key：CatVod 深链/播放页跳转要从任意位置拿到它。
final appNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'appNavigator');

/// 外观设置：字段与 FlClash `ThemeProps` 一一对应（主题、主色、配色风格、
/// 纯黑、导航栏样式、切换动画、液态玻璃、文字大小、字体、侧边栏模糊）。
/// 导航项稳定 id，与 `_tabs` 顺序一一对应；自定义排序/显隐只操作 id。
const List<String> kDiscoverModuleIds = <String>[
  'movie_trending',
  'tv_today',
  'now_playing',
  'on_the_air',
  'trending_week',
  'anime',
  'douban_movie',
  'douban_tv',
];

const List<String> kNavItemIds = <String>[
  'sources',
  'discover',
  'history',
  'search',
  'mine',
];

class AppearanceSettings {
  const AppearanceSettings({
    this.themeMode = ThemeMode.system,
    this.primaryColor,
    this.primaryColors = kDefaultPrimaryColors,
    this.colorStyle = ColorStyle.vivid,
    this.pureBlack = false,
    this.liquidGlassMode = LiquidGlassMode.standard,
    this.navigationBarStyle = NavigationBarStyle.floating,
    this.tabAnimation = TabAnimation.slide,
    this.textScale = 1.0,
    this.fontFamily,
    this.sidebarBlur = false,
    this.localeCode = 'system',
    this.regionCode,
    this.navMode = 'vertical',
    this.floatNavHorizontal = true,
    this.floatNavVertical = true,
    this.navOrder = kNavItemIds,
    this.navHidden = const <String>[],
    this.discoverOrder = kDiscoverModuleIds,
    this.discoverHidden = const <String>[],
    // ---- ImageToolbox「自定义（Customization）」迁移字段 ----
    this.dynamicColors = false,
    this.allowImageMonet = false,
    this.useEmojiAsPrimaryColor = false,
    this.selectedEmojiIndex,
    this.colorTuple,
    this.colorTuples = const <ColorTuple>[],
    this.contrastLevel = 0.0,
    this.invertColors = false,
    this.colorBlindType,
    this.amoledExtended = false,
    this.iconShape = AppIconShape.squircle,
    this.mainScreenTitle,
    this.borderWidth = 0.0,
    this.shadowContainer = true,
    this.shadowAppBar = true,
    this.shadowButton = true,
    this.shadowFab = true,
    this.shadowSwitch = true,
    this.shadowSlider = true,
    this.appBackground = const AppBackgroundSettings(),
    this.savedThemes = const <SavedAppTheme>[],
  });

  final ThemeMode themeMode;

  /// 选中的主色；null = 跟随系统（Material You）。
  final int? primaryColor;

  /// 调色板（可加色/改色/删色）。
  final List<int> primaryColors;

  final ColorStyle colorStyle;
  final bool pureBlack;
  final LiquidGlassMode liquidGlassMode;
  final NavigationBarStyle navigationBarStyle;
  final TabAnimation tabAnimation;
  final double textScale;
  final String? fontFamily;
  final bool sidebarBlur;

  /// UI 语言：`system` 跟随系统，其余为 [AppLanguage.code]（zh/en/es/fr/ja/ko/ru）。
  final String localeCode;

  /// TMDB 地区覆盖；null = 跟随所选语言的默认地区。
  final String? regionCode;

  /// 内屏展开态的导航方向：ertical（默认）或 horizontal；外屏始终横向，
  /// 不受这里影响。
  final String navMode;

  /// 外屏 / 折叠态的悬浮横向导航栏。
  final bool floatNavHorizontal;

  /// 内屏 / 展开态的悬浮纵向导航栏。
  final bool floatNavVertical;

  /// 导航项显示顺序（`kNavItemIds` 的排列）。横向与纵向共用同一套。
  final List<String> navOrder;

  /// 被隐藏的导航项 id。至少保留一项，见 `AppShell`。
  final List<String> navHidden;

  /// 发现页模块顺序与隐藏项（只影响展示，不删数据与接口）。
  final List<String> discoverOrder;
  final List<String> discoverHidden;

  // ---- ImageToolbox「自定义（Customization）」迁移字段 ----

  /// 系统动态取色（Material You）。
  final bool dynamicColors;

  /// 允许从海报/图片取主色（ImageToolbox `allowChangeColorByImage`）。
  final bool allowImageMonet;

  /// 用 emoji 颜色作为主色（ImageToolbox `useEmojiAsPrimaryColor`）。
  final bool useEmojiAsPrimaryColor;

  /// 选中的 emoji 下标（[kEmojiPrimaries]）。
  final int? selectedEmojiIndex;

  /// 当前六槽颜色元组；null = 用 primaryColor / 默认。
  final ColorTuple? colorTuple;

  /// 用户自定义的颜色元组（默认 16 个见 [kDefaultColorTuples]）。
  final List<ColorTuple> colorTuples;

  /// 对比度档位 -1..1（ImageToolbox `themeContrastLevel`）。
  final double contrastLevel;

  /// 反色（ImageToolbox `isInvertThemeColors`）。
  final bool invertColors;

  /// 色盲模拟（ImageToolbox `colorBlindType`，null = 关闭）。
  final ColorBlindType? colorBlindType;

  /// AMOLED 扩展模式（标准纯黑之外再把全部 surface 压黑）。
  final bool amoledExtended;

  /// 图标/入口容器形状。
  final AppIconShape iconShape;

  /// 主屏标题覆盖（空 = 用默认文案）。
  final String? mainScreenTitle;

  /// 容器/卡片描边宽度 0..1.5dp。
  final double borderWidth;

  final bool shadowContainer;
  final bool shadowAppBar;
  final bool shadowButton;
  final bool shadowFab;
  final bool shadowSwitch;
  final bool shadowSlider;

  /// 应用背景（渐变 / 场景）。
  final AppBackgroundSettings appBackground;

  /// 保存的主题（外观快照，ImageToolbox `SavedThemes`）。
  final List<SavedAppTheme> savedThemes;

  /// AMOLED 档位：0 关 / 1 标准 / 2 扩展（供三档选择器使用）。
  int get amoledLevel => !pureBlack ? 0 : (amoledExtended ? 2 : 1);

  Locale? get locale => AppLanguage.fromCode(localeCode)?.locale;

  /// 解析后的界面语言（system 时回落到简体中文）。
  AppLanguage get language =>
      AppLanguage.fromCode(localeCode) ?? AppLanguage.zhHans;

  /// TMDB `language` 参数。
  String get tmdbLanguage => language.tmdbLanguage;

  /// TMDB `region` 参数：用户覆盖优先，否则用语言的默认地区。
  String get region => regionCode ?? language.defaultRegion;

  bool get glassEnabled => liquidGlassMode != LiquidGlassMode.none;

  bool get glassUltra => liquidGlassMode == LiquidGlassMode.ultra;

  int get effectivePrimaryColor => primaryColor ?? kDefaultPrimaryColor;

  AppearanceSettings copyWith({
    ThemeMode? themeMode,
    Object? primaryColor = _unset,
    List<int>? primaryColors,
    ColorStyle? colorStyle,
    bool? pureBlack,
    LiquidGlassMode? liquidGlassMode,
    NavigationBarStyle? navigationBarStyle,
    TabAnimation? tabAnimation,
    double? textScale,
    Object? fontFamily = _unset,
    bool? sidebarBlur,
    String? localeCode,
    Object? regionCode = _unset,
    String? navMode,
    bool? floatNavHorizontal,
    bool? floatNavVertical,
    List<String>? navOrder,
    List<String>? navHidden,
    List<String>? discoverOrder,
    List<String>? discoverHidden,
    bool? dynamicColors,
    bool? allowImageMonet,
    bool? useEmojiAsPrimaryColor,
    Object? selectedEmojiIndex = _unset,
    Object? colorTuple = _unset,
    List<ColorTuple>? colorTuples,
    double? contrastLevel,
    bool? invertColors,
    Object? colorBlindType = _unset,
    bool? amoledExtended,
    AppIconShape? iconShape,
    Object? mainScreenTitle = _unset,
    double? borderWidth,
    bool? shadowContainer,
    bool? shadowAppBar,
    bool? shadowButton,
    bool? shadowFab,
    bool? shadowSwitch,
    bool? shadowSlider,
    AppBackgroundSettings? appBackground,
    List<SavedAppTheme>? savedThemes,
  }) {
    return AppearanceSettings(
      themeMode: themeMode ?? this.themeMode,
      primaryColor: primaryColor == _unset
          ? this.primaryColor
          : primaryColor as int?,
      primaryColors: primaryColors ?? this.primaryColors,
      colorStyle: colorStyle ?? this.colorStyle,
      pureBlack: pureBlack ?? this.pureBlack,
      liquidGlassMode: liquidGlassMode ?? this.liquidGlassMode,
      navigationBarStyle: navigationBarStyle ?? this.navigationBarStyle,
      tabAnimation: tabAnimation ?? this.tabAnimation,
      textScale: textScale ?? this.textScale,
      fontFamily: fontFamily == _unset
          ? this.fontFamily
          : fontFamily as String?,
      sidebarBlur: sidebarBlur ?? this.sidebarBlur,
      localeCode: localeCode ?? this.localeCode,
      regionCode: regionCode == _unset ? this.regionCode : regionCode as String?,
      navMode: navMode ?? this.navMode,
      floatNavHorizontal: floatNavHorizontal ?? this.floatNavHorizontal,
      floatNavVertical: floatNavVertical ?? this.floatNavVertical,
      navOrder: navOrder ?? this.navOrder,
      navHidden: navHidden ?? this.navHidden,
      discoverOrder: discoverOrder ?? this.discoverOrder,
      discoverHidden: discoverHidden ?? this.discoverHidden,
      dynamicColors: dynamicColors ?? this.dynamicColors,
      allowImageMonet: allowImageMonet ?? this.allowImageMonet,
      useEmojiAsPrimaryColor:
          useEmojiAsPrimaryColor ?? this.useEmojiAsPrimaryColor,
      selectedEmojiIndex: selectedEmojiIndex == _unset
          ? this.selectedEmojiIndex
          : selectedEmojiIndex as int?,
      colorTuple: colorTuple == _unset
          ? this.colorTuple
          : colorTuple as ColorTuple?,
      colorTuples: colorTuples ?? this.colorTuples,
      contrastLevel: contrastLevel ?? this.contrastLevel,
      invertColors: invertColors ?? this.invertColors,
      colorBlindType: colorBlindType == _unset
          ? this.colorBlindType
          : colorBlindType as ColorBlindType?,
      amoledExtended: amoledExtended ?? this.amoledExtended,
      iconShape: iconShape ?? this.iconShape,
      mainScreenTitle: mainScreenTitle == _unset
          ? this.mainScreenTitle
          : mainScreenTitle as String?,
      borderWidth: borderWidth ?? this.borderWidth,
      shadowContainer: shadowContainer ?? this.shadowContainer,
      shadowAppBar: shadowAppBar ?? this.shadowAppBar,
      shadowButton: shadowButton ?? this.shadowButton,
      shadowFab: shadowFab ?? this.shadowFab,
      shadowSwitch: shadowSwitch ?? this.shadowSwitch,
      shadowSlider: shadowSlider ?? this.shadowSlider,
      appBackground: appBackground ?? this.appBackground,
      savedThemes: savedThemes ?? this.savedThemes,
    );
  }

  Map<String, Object?> toJson() => {
    'themeMode': themeMode.name,
    'primaryColor': primaryColor,
    'primaryColors': primaryColors,
    'colorStyle': colorStyle.name,
    'pureBlack': pureBlack,
    'liquidGlass': liquidGlassMode.name,
    'navigationBarStyle': navigationBarStyle.name,
    'tabAnimation': tabAnimation.name,
    'textScale': textScale,
    'fontFamily': fontFamily,
    'sidebarBlur': sidebarBlur,
    'locale': localeCode,
    'region': regionCode,
    'navMode': navMode,
    'floatNavHorizontal': floatNavHorizontal,
    'floatNavVertical': floatNavVertical,
    'navOrder': navOrder,
      'discoverOrder': discoverOrder,
      'discoverHidden': discoverHidden,
    'navHidden': navHidden,
    'dynamicColors': dynamicColors,
    'allowImageMonet': allowImageMonet,
    'useEmojiAsPrimaryColor': useEmojiAsPrimaryColor,
    'selectedEmojiIndex': selectedEmojiIndex,
    'colorTuple': colorTuple?.toJson(),
    'colorTuples': colorTuples.map((ColorTuple t) => t.toJson()).toList(),
    'contrastLevel': contrastLevel,
    'invertColors': invertColors,
    'colorBlindType': colorBlindType?.name,
    'amoledExtended': amoledExtended,
    'iconShape': iconShape.name,
    'mainScreenTitle': mainScreenTitle,
    'borderWidth': borderWidth,
    'shadowContainer': shadowContainer,
    'shadowAppBar': shadowAppBar,
    'shadowButton': shadowButton,
    'shadowFab': shadowFab,
    'shadowSwitch': shadowSwitch,
    'shadowSlider': shadowSlider,
    'appBackground': appBackground.toJson(),
    'savedThemes':
        savedThemes.map((SavedAppTheme t) => t.toJson()).toList(),
  };

  factory AppearanceSettings.fromJson(Map<String, Object?> json) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final value in values) {
        if (value.name == name) {
          return value;
        }
      }
      return fallback;
    }

    final colors = (json['primaryColors'] as List?)
        ?.whereType<num>()
        .map((value) => value.toInt())
        .toList();
    final List<ColorTuple> customTuples = (json['colorTuples'] as List?)
            ?.map(ColorTuple.fromJson)
            .whereType<ColorTuple>()
            .toList() ??
        const <ColorTuple>[];
    final List<SavedAppTheme> themes = (json['savedThemes'] as List?)
            ?.map(SavedAppTheme.fromJson)
            .whereType<SavedAppTheme>()
            .toList() ??
        const <SavedAppTheme>[];
    final Map<String, Object?> backgroundJson =
        json['appBackground'] is Map
        ? (json['appBackground'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    return AppearanceSettings(
      themeMode: pick(ThemeMode.values, json['themeMode'], ThemeMode.system),
      primaryColor: (json['primaryColor'] as num?)?.toInt(),
      primaryColors: (colors == null || colors.isEmpty)
          ? kDefaultPrimaryColors
          : colors,
      colorStyle: ColorStyle.fromLegacyName(json['colorStyle'] as String?),
      pureBlack: json['pureBlack'] as bool? ?? false,
      liquidGlassMode: pick(
        LiquidGlassMode.values,
        json['liquidGlass'],
        LiquidGlassMode.standard,
      ),
      navigationBarStyle: pick(
        NavigationBarStyle.values,
        json['navigationBarStyle'],
        NavigationBarStyle.floating,
      ),
      tabAnimation: pick(
        TabAnimation.values,
        json['tabAnimation'],
        TabAnimation.slide,
      ),
      textScale: (json['textScale'] as num?)?.toDouble() ?? 1.0,
      fontFamily: json['fontFamily'] as String?,
      sidebarBlur: json['sidebarBlur'] as bool? ?? false,
      floatNavHorizontal: json['floatNavHorizontal'] as bool? ?? true,
      floatNavVertical: json['floatNavVertical'] as bool? ?? true,
      localeCode: AppLanguage.fromCode(json['locale'] as String?)?.code ?? 'system',
      regionCode: json['region'] as String?,
      navMode: json['navMode'] == 'horizontal' ? 'horizontal' : 'vertical',
      discoverOrder: _discoverOrderFrom(json['discoverOrder']),
      discoverHidden: (json['discoverHidden'] as List?)
              ?.whereType<String>()
              .where(kDiscoverModuleIds.contains)
              .toList() ??
          const <String>[],
      navOrder: _navOrderFrom(json['navOrder']),
      navHidden: (json['navHidden'] as List?)?.whereType<String>().where(
            kNavItemIds.contains,
          ).toList() ??
          const <String>[],
      dynamicColors: json['dynamicColors'] as bool? ?? false,
      allowImageMonet: json['allowImageMonet'] as bool? ?? false,
      useEmojiAsPrimaryColor:
          json['useEmojiAsPrimaryColor'] as bool? ?? false,
      selectedEmojiIndex: (json['selectedEmojiIndex'] as num?)?.toInt(),
      colorTuple: ColorTuple.fromJson(json['colorTuple']),
      colorTuples: customTuples,
      contrastLevel:
          ((json['contrastLevel'] as num?)?.toDouble() ?? 0.0).clamp(-1.0, 1.0),
      invertColors: json['invertColors'] as bool? ?? false,
      colorBlindType:
          colorBlindTypeFromName(json['colorBlindType'] as String?),
      amoledExtended: json['amoledExtended'] as bool? ?? false,
      iconShape: pick(
        AppIconShape.values,
        json['iconShape'],
        AppIconShape.squircle,
      ),
      mainScreenTitle: json['mainScreenTitle'] as String?,
      borderWidth:
          ((json['borderWidth'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.5),
      shadowContainer: json['shadowContainer'] as bool? ?? true,
      shadowAppBar: json['shadowAppBar'] as bool? ?? true,
      shadowButton: json['shadowButton'] as bool? ?? true,
      shadowFab: json['shadowFab'] as bool? ?? true,
      shadowSwitch: json['shadowSwitch'] as bool? ?? true,
      shadowSlider: json['shadowSlider'] as bool? ?? true,
      appBackground: backgroundJson.isEmpty
          ? const AppBackgroundSettings()
          : AppBackgroundSettings.fromJson(backgroundJson),
      savedThemes: themes,
    );
  }
}

/// 保存的主题（外观快照）—— 对应 ImageToolbox `AppTheme`（id + name + 外观）。
class SavedAppTheme {
  const SavedAppTheme({
    required this.id,
    required this.name,
    required this.settings,
  });

  final String id;
  final String name;

  /// [AppearanceSettings.toJson] 的快照（不含 savedThemes）。
  final Map<String, Object?> settings;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'settings': settings,
  };

  static SavedAppTheme? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final String? id = raw['id'] as String?;
    final String? name = raw['name'] as String?;
    final Object? settings = raw['settings'];
    if (id == null || name == null || settings is! Map) {
      return null;
    }
    return SavedAppTheme(
      id: id,
      name: name,
      settings: settings.cast<String, Object?>(),
    );
  }
}

/// 读回排序时做一次清洗：只留已知 id、去重、补齐缺失项，避免旧数据把导航弄丢。
List<String> _navOrderFrom(Object? raw) {
  final seen = <String>{};
  final order = <String>[];
  if (raw is List) {
    for (final id in raw.whereType<String>()) {
      if (kNavItemIds.contains(id) && seen.add(id)) {
        order.add(id);
      }
    }
  }
  for (final id in kNavItemIds) {
    if (seen.add(id)) {
      order.add(id);
    }
  }
  return order;
}

List<String> _discoverOrderFrom(Object? raw) {
  final seen = <String>{};
  final order = <String>[];
  if (raw is List) {
    for (final id in raw.whereType<String>()) {
      if (kDiscoverModuleIds.contains(id) && seen.add(id)) {
        order.add(id);
      }
    }
  }
  for (final id in kDiscoverModuleIds) {
    if (seen.add(id)) {
      order.add(id);
    }
  }
  return order;
}

const _unset = Object();

class AppearanceNotifier extends Notifier<AppearanceSettings> {
  static const _key = 'appearance_settings';
  SharedPreferences? _prefs;

  @override
  AppearanceSettings build() => const AppearanceSettings();

  /// 启动时调用一次：把上次保存的主题设置读回来。
  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_key);
    if (raw == null || raw.isEmpty) {
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        state = AppearanceSettings.fromJson(
          decoded.cast<String, Object?>(),
        );
      }
    } on Object {
      // 坏数据保留默认值，不影响启动
    }
  }

  void _save(AppearanceSettings next) {
    state = next;
    _prefs?.setString(_key, jsonEncode(next.toJson()));
  }

  void update(AppearanceSettings Function(AppearanceSettings) fn) =>
      _save(fn(state));

  void setThemeMode(ThemeMode mode) => _save(state.copyWith(themeMode: mode));

  void setPrimaryColor(int? value) =>
      _save(state.copyWith(primaryColor: value));

  void addPrimaryColor(int color) => _save(
    state.copyWith(primaryColors: [...state.primaryColors, color]),
  );

  void replacePrimaryColor(int oldColor, int newColor) {
    final colors = [...state.primaryColors];
    final index = colors.indexOf(oldColor);
    if (index == -1) {
      return;
    }
    colors[index] = newColor;
    _save(
      state.copyWith(
        primaryColors: colors,
        primaryColor: state.primaryColor == oldColor
            ? newColor
            : state.primaryColor,
      ),
    );
  }

  void removePrimaryColor(int color) {
    final colors = [...state.primaryColors]..remove(color);
    _save(
      state.copyWith(
        primaryColors: colors,
        primaryColor: state.primaryColor == color
            ? kDefaultPrimaryColor
            : state.primaryColor,
      ),
    );
  }

  void setColorStyle(ColorStyle style) =>
      _save(state.copyWith(colorStyle: style));

  void setPureBlack(bool value) => _save(state.copyWith(pureBlack: value));

  /// AMOLED 三档：0 关 / 1 标准 / 2 扩展。
  void setAmoledLevel(int level) => _save(
    state.copyWith(pureBlack: level >= 1, amoledExtended: level >= 2),
  );

  void setDynamicColors(bool value) =>
      _save(state.copyWith(dynamicColors: value));

  void setAllowImageMonet(bool value) =>
      _save(state.copyWith(allowImageMonet: value));

  void setUseEmojiAsPrimaryColor(bool value) => _save(
    state.copyWith(useEmojiAsPrimaryColor: value),
  );

  void setSelectedEmojiIndex(int? index) =>
      _save(state.copyWith(selectedEmojiIndex: index));

  void setColorTuple(ColorTuple? tuple) =>
      _save(state.copyWith(colorTuple: tuple));

  void addColorTuple(ColorTuple tuple) => _save(
    state.copyWith(colorTuples: [...state.colorTuples, tuple], colorTuple: tuple),
  );

  void removeColorTuple(ColorTuple tuple) {
    final List<ColorTuple> next = state.colorTuples
        .where((ColorTuple item) => item != tuple)
        .toList();
    _save(
      state.copyWith(
        colorTuples: next,
        colorTuple: state.colorTuple == tuple ? null : state.colorTuple,
      ),
    );
  }

  void setContrastLevel(double value) =>
      _save(state.copyWith(contrastLevel: value.clamp(-1.0, 1.0)));

  void setInvertColors(bool value) =>
      _save(state.copyWith(invertColors: value));

  void setColorBlindType(ColorBlindType? type) =>
      _save(state.copyWith(colorBlindType: type));

  void setIconShape(AppIconShape shape) =>
      _save(state.copyWith(iconShape: shape));

  void setMainScreenTitle(String? value) {
    final String? trimmed = value?.trim();
    _save(
      state.copyWith(
        mainScreenTitle: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      ),
    );
  }

  void setBorderWidth(double value) =>
      _save(state.copyWith(borderWidth: value.clamp(0.0, 1.5)));

  void setShadowContainer(bool value) =>
      _save(state.copyWith(shadowContainer: value));

  void setShadowAppBar(bool value) =>
      _save(state.copyWith(shadowAppBar: value));

  void setShadowButton(bool value) =>
      _save(state.copyWith(shadowButton: value));

  void setShadowFab(bool value) => _save(state.copyWith(shadowFab: value));

  void setShadowSwitch(bool value) =>
      _save(state.copyWith(shadowSwitch: value));

  void setShadowSlider(bool value) =>
      _save(state.copyWith(shadowSlider: value));

  void setAppBackground(AppBackgroundSettings background) =>
      _save(state.copyWith(appBackground: background));

  /// 保存当前外观为命名主题（ImageToolbox `SavedThemes`）。
  void saveAppTheme(String name) {
    final String trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final SavedAppTheme theme = SavedAppTheme(
      id: 't${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      settings: state.copyWith(savedThemes: const <SavedAppTheme>[]).toJson(),
    );
    _save(state.copyWith(savedThemes: [...state.savedThemes, theme]));
  }

  void applyAppTheme(String id) {
    SavedAppTheme? theme;
    for (final SavedAppTheme item in state.savedThemes) {
      if (item.id == id) {
        theme = item;
      }
    }
    if (theme == null) {
      return;
    }
    _save(
      AppearanceSettings.fromJson(theme.settings)
          .copyWith(savedThemes: state.savedThemes),
    );
  }

  void deleteAppTheme(String id) => _save(
    state.copyWith(
      savedThemes: state.savedThemes
          .where((SavedAppTheme theme) => theme.id != id)
          .toList(),
    ),
  );

  void setLiquidGlassMode(LiquidGlassMode mode) =>
      _save(state.copyWith(liquidGlassMode: mode));

  void setNavigationBarStyle(NavigationBarStyle style) =>
      _save(state.copyWith(navigationBarStyle: style));

  void setTabAnimation(TabAnimation animation) =>
      _save(state.copyWith(tabAnimation: animation));

  void setTextScale(double scale) =>
      _save(state.copyWith(textScale: scale.clamp(0.8, 1.5)));

  void setFontFamily(String? family) =>
      _save(state.copyWith(fontFamily: family));

  void setSidebarBlur(bool value) => _save(state.copyWith(sidebarBlur: value));

  void setLocaleCode(String value) => _save(state.copyWith(localeCode: value));

  void setNavMode(String value) => _save(state.copyWith(navMode: value));

  List<String> _orderFrom(Object? raw, List<String> allowed) {
    final List<String> out = <String>[];
    final Set<String> seen = <String>{};
    if (raw is List) {
      for (final Object? item in raw) {
        final String id = '$item';
        if (allowed.contains(id) && seen.add(id)) {
          out.add(id);
        }
      }
    }
    for (final String id in allowed) {
      if (seen.add(id)) {
        out.add(id);
      }
    }
    return out;
  }

  void setDiscoverOrder(List<String> value) => _save(
        state.copyWith(
          discoverOrder: _orderFrom(value, kDiscoverModuleIds),
        ),
      );

  void setDiscoverHidden(List<String> value) => _save(
        state.copyWith(
          discoverHidden:
              value.where(kDiscoverModuleIds.contains).toSet().toList(),
        ),
      );

  void setNavOrder(List<String> value) =>
      _save(state.copyWith(navOrder: _navOrderFrom(value)));

  void setNavHidden(List<String> value) => _save(
        state.copyWith(
          navHidden: value.where(kNavItemIds.contains).toSet().toList(),
        ),
      );

  void setRegionCode(String? value) =>
      _save(state.copyWith(regionCode: value));

  void setFloatNavHorizontal(bool value) =>
      _save(state.copyWith(floatNavHorizontal: value));

  void setFloatNavVertical(bool value) =>
      _save(state.copyWith(floatNavVertical: value));

  void reset() => _save(const AppearanceSettings());
}

final innerDisplayProvider = StateProvider<bool>((ref) => false);

final appearanceProvider =
    NotifierProvider<AppearanceNotifier, AppearanceSettings>(
      AppearanceNotifier.new,
    );

/// 语言（跟随系统 / 中文 / English）。
class LocaleNotifier extends Notifier<Locale?> {
  @override
  Locale? build() => null;

  void set(Locale? locale) => state = locale;
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale?>(
  LocaleNotifier.new,
);

/// CatVodSpider 内核是否就绪。
class CatVodReadyNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void markReady() => state = true;
}

final catVodReadyProvider = NotifierProvider<CatVodReadyNotifier, bool>(
  CatVodReadyNotifier.new,
);

/// 底部栏当前页索引 + 侧边栏/抽屉状态。
class ShellNotifier extends Notifier<ShellState> {
  @override
  ShellState build() => const ShellState();

  void select(int index) => state = state.copyWith(index: index);

  void toggleSidebar() =>
      state = state.copyWith(sidebarExpanded: !state.sidebarExpanded);

  void toggleDrawer() => state = state.copyWith(drawerOpen: !state.drawerOpen);

  void closeDrawer() => state = state.copyWith(drawerOpen: false);
}

class ShellState {
  const ShellState({
    this.index = 0,
    this.sidebarExpanded = false,
    this.drawerOpen = false,
  });

  final int index;
  final bool sidebarExpanded;

  /// 手机宽度下的玻璃态抽屉（宽屏走常驻侧边栏）。
  final bool drawerOpen;

  ShellState copyWith({
    int? index,
    bool? sidebarExpanded,
    bool? drawerOpen,
  }) => ShellState(
    index: index ?? this.index,
    sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
    drawerOpen: drawerOpen ?? this.drawerOpen,
  );
}

final shellProvider = NotifierProvider<ShellNotifier, ShellState>(
  ShellNotifier.new,
);

/// 跨页面投递的搜索请求：片单/伪 id 点海报时写这里，
/// 搜索页看到就自动把关键词塞进输入框并开搜。
class SearchIntentNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String keyword) {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      return;
    }
    state = null;
    state = trimmed;
  }

  void clear() => state = null;
}

final searchIntentProvider =
    NotifierProvider<SearchIntentNotifier, String?>(SearchIntentNotifier.new);
