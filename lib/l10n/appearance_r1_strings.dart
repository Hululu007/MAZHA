import 'package:m3_catvod/l10n/app_strings.dart';

/// ITB-CUSTOMIZATION-MIGRATION-R1 在外观页新增的文案（自定义外观入口 /
/// AMOLED 三档）。
///
/// 单独成表而不并入 `kSurfaceStrings`：后者在 P9 受保护文件清单内，本阶段
/// 不改动该文件。解析规则与 [AppStrings.id] 一致：当前语言 → 英语 → 中文，
/// 缺行原样返回 key。
const Map<String, Map<String, String>> kAppearanceR1Strings =
    <String, Map<String, String>>{
  'itbCustomization.sectionTitle': <String, String>{
    'zh': '自定义外观',
    'en': 'Custom appearance',
    'es': 'Apariencia personalizada',
    'fr': 'Apparence personnalisée',
    'ja': 'カスタム外観',
    'ko': '사용자 지정 모양',
    'ru': 'Пользовательский вид',
  },
  'itbCustomization.sectionSubtitle': <String, String>{
    'zh': '配色方案 · 对比度 · 色盲 · 动态取色 · 背景 · 边框 · 阴影 · 主题库',
    'en': 'Schemes · contrast · color blindness · dynamic color · background · borders · shadows · theme library',
    'es': 'Esquemas · contraste · daltonismo · color dinámico · fondo · bordes · sombras · biblioteca de temas',
    'fr': 'Schémas · contraste · daltonisme · couleurs dynamiques · arrière-plan · bordures · ombres · bibliothèque',
    'ja': '配色 · コントラスト · 色覚 · 動的カラー · 背景 · 枠線 · シャドウ · テーマライブラリ',
    'ko': '배색 · 대비 · 색각 · 동적 색상 · 배경 · 테두리 · 그림자 · 테마 라이브러리',
    'ru': 'Схемы · контраст · дальтонизм · динамические цвета · фон · рамки · тени · библиотека тем',
  },
  'itbCustomization.open': <String, String>{
    'zh': '打开自定义外观',
    'en': 'Open custom appearance',
    'es': 'Abrir apariencia personalizada',
    'fr': 'Ouvrir l’apparence personnalisée',
    'ja': 'カスタム外観を開く',
    'ko': '사용자 지정 모양 열기',
    'ru': 'Открыть пользовательский вид',
  },
  'amoled.subtitle': <String, String>{
    'zh': '标准：表面压到 #000；扩展：所有表面层均为纯黑',
    'en': 'Standard: surfaces darkened to #000; Extended: every surface layer is pure black',
    'es': 'Estándar: superficies a #000; Ampliado: todas las capas son negro puro',
    'fr': 'Standard : surfaces à #000 ; Étendu : toutes les surfaces en noir pur',
    'ja': '標準：サーフェスを #000 に。拡張：すべてのサーフェス層を純黒に',
    'ko': '표준: 표면을 #000으로. 확장: 모든 표면 레이어를 순수 검정으로',
    'ru': 'Стандарт: поверхности до #000; Расширенный: все слои поверхности чисто чёрные',
  },
  'amoled.off': <String, String>{
    'zh': '关闭',
    'en': 'Off',
    'es': 'Desactivado',
    'fr': 'Désactivé',
    'ja': 'オフ',
    'ko': '끄기',
    'ru': 'Выкл',
  },
  'amoled.standard': <String, String>{
    'zh': '标准',
    'en': 'Standard',
    'es': 'Estándar',
    'fr': 'Standard',
    'ja': '標準',
    'ko': '표준',
    'ru': 'Стандарт',
  },
  'amoled.extended': <String, String>{
    'zh': '扩展',
    'en': 'Extended',
    'es': 'Ampliado',
    'fr': 'Étendu',
    'ja': '拡張',
    'ko': '확장',
    'ru': 'Расширенный',
  },
  'itb.iconShape': <String, String>{
    'zh': '图标形状',
    'en': 'Icon shape',
    'es': 'Forma de icono',
    'fr': 'Forme des icônes',
    'ja': 'アイコンの形',
    'ko': '아이콘 모양',
    'ru': 'Форма значков',
  },
  'itb.iconShapeSubtitle': <String, String>{
    'zh': '快捷入口与设置图标的容器形状',
    'en': 'Container shape for shortcut tiles and setting icons',
    'es': 'Forma del contenedor para accesos directos e iconos de ajustes',
    'fr': 'Forme du conteneur des raccourcis et des icônes de réglages',
    'ja': 'ショートカットと設定アイコンのコンテナ形状',
    'ko': '바로가기 타일과 설정 아이콘의 컨테이너 모양',
    'ru': 'Форма контейнера для плиток и значков настроек',
  },
};

/// 按当前 [AppStrings.language] 取本阶段新增文案。
String appearanceR1String(AppStrings s, String key) {
  final Map<String, String>? row = kAppearanceR1Strings[key];
  if (row == null) return key;
  final String? value = row[s.language.code] ?? row['en'] ?? row['zh'];
  return (value == null || value.isEmpty) ? key : value;
}
