import 'package:m3_catvod/l10n/app_language.dart';
import 'package:m3_catvod/l10n/app_strings.dart';

/// R1.2「我的」页新增文案（七语齐全）。
///
/// 状态卡的大多数字段复用 [kMineR11Strings] 的既有键；本表只放 R1.2 新出现的
/// 行标题（数据与同步入口迁移为 FlClash 列表行后需要的副标题）。
const Map<String, Map<String, String>> kMineR12Strings = <String, Map<String, String>>{
  'mineR12.dataHub': <String, String>{
    'zh': '数据与同步',
    'en': 'Data & Sync',
    'es': 'Datos y sincronización',
    'fr': 'Données et synchronisation',
    'ja': 'データと同期',
    'ko': '데이터 및 동기화',
    'ru': 'Данные и синхронизация',
  },
  'mineR12.dataHubSubtitle': <String, String>{
    'zh': '整包备份 · 来源迁移 · WebDAV',
    'en': 'Full backup · Source migration · WebDAV',
    'es': 'Copia completa · Migración de fuentes · WebDAV',
    'fr': 'Sauvegarde complète · Migration de sources · WebDAV',
    'ja': '一括バックアップ · ソース移行 · WebDAV',
    'ko': '전체 백업 · 소스 마이그레이션 · WebDAV',
    'ru': 'Полный бэкап · Перенос источников · WebDAV',
  },
};

/// 按当前语言读取 R1.2 文案；缺失时回退英语、再回退中文，最终返回原 key。
String mineR12String(AppStrings s, String key) {
  final Map<String, String>? row = kMineR12Strings[key];
  if (row == null) return key;
  final String code = s.language.code;
  String? value = row[code];
  if (value == null || value.isEmpty) {
    value = row[AppLanguage.en.code] ?? row[AppLanguage.zhHans.code];
  }
  if (value == null || value.isEmpty) return key;
  return value;
}
