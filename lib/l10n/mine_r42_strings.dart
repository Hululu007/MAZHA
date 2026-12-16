import 'package:m3_catvod/l10n/app_strings.dart';

/// R4.2「我的」页新增文案（Wallet 风格状态面板 / 快捷入口）。
///
/// 单独成表而不并入 `kSurfaceStrings`：后者在 P9 受保护文件清单内，
/// R4.2 不改动该文件。解析规则与 [AppStrings.id] 一致：
/// 当前语言 → 英语 → 中文，缺行原样返回 key。
const Map<String, Map<String, String>> kMineR42Strings =
    <String, Map<String, String>>{
  'mine.currentSource': <String, String>{
    'zh': '当前点播源',
    'en': 'Current VOD source',
    'es': 'Fuente de VOD actual',
    'fr': 'Source VOD actuelle',
    'ja': '現在のVODソース',
    'ko': '현재 VOD 소스',
    'ru': 'Текущий VOD-источник',
  },
  'mine.switchSource': <String, String>{
    'zh': '切换站源',
    'en': 'Switch source',
    'es': 'Cambiar fuente',
    'fr': 'Changer de source',
    'ja': 'ソースを切り替える',
    'ko': '소스 전환',
    'ru': 'Сменить источник',
  },
  'mine.noSource': <String, String>{
    'zh': '未选择站源',
    'en': 'No source selected',
    'es': 'Ninguna fuente seleccionada',
    'fr': 'Aucune source sélectionnée',
    'ja': 'ソース未選択',
    'ko': '선택된 소스 없음',
    'ru': 'Источник не выбран',
  },
  'mine.netdisk': <String, String>{
    'zh': '网盘',
    'en': 'Cloud drive',
    'es': 'Nube',
    'fr': 'Cloud',
    'ja': 'ネットストレージ',
    'ko': '클라우드',
    'ru': 'Облако',
  },
  'mine.vodSources': <String, String>{
    'zh': '影视资源来源',
    'en': 'Video sources',
    'es': 'Fuentes de video',
    'fr': 'Sources vidéo',
    'ja': '動画ソース',
    'ko': '영상 소스',
    'ru': 'Видеоисточники',
  },
};

/// 按当前 [AppStrings.language] 取 R4.2 文案。
String mineR42String(AppStrings s, String key) {
  final Map<String, String>? row = kMineR42Strings[key];
  if (row == null) return key;
  final String? value = row[s.language.code] ?? row['en'] ?? row['zh'];
  return (value == null || value.isEmpty) ? key : value;
}
