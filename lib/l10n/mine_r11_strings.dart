import 'package:m3_catvod/l10n/app_strings.dart';

/// R1.1「我的」页重设计新增文案（顶部液态渐变区 / 大状态卡 / 双行信息卡）。
///
/// 单独成表而不并入 `kSurfaceStrings`：后者在 P9 受保护文件清单内，R1.1
/// 不改动该文件；`mine_view.dart` 也被 `l10n_coverage_test` 扫描（禁单引号
/// 中文字面量），所以新文案统一走 [mineR11String]。解析规则与
/// [AppStrings.id] 一致：当前语言 → 英语 → 中文，缺行原样返回 key。
const Map<String, Map<String, String>> kMineR11Strings =
    <String, Map<String, String>>{
  'mineR11.welcome': <String, String>{
    'zh': '欢迎回来',
    'en': 'Welcome back',
    'es': 'Bienvenido de nuevo',
    'fr': 'Bon retour',
    'ja': 'おかえりなさい',
    'ko': '다시 오신 걸 환영합니다',
    'ru': 'С возвращением',
  },
  'mineR11.connectivity': <String, String>{
    'zh': '连通率',
    'en': 'Connectivity',
    'es': 'Conectividad',
    'fr': 'Connectivité',
    'ja': '接続率',
    'ko': '연결률',
    'ru': 'Доступность',
  },
  'mineR11.untested': <String, String>{
    'zh': '未检测',
    'en': 'Not checked',
    'es': 'Sin verificar',
    'fr': 'Non vérifié',
    'ja': '未計測',
    'ko': '미검사',
    'ru': 'Не проверено',
  },
  'mineR11.checking': <String, String>{
    'zh': '检测中',
    'en': 'Checking',
    'es': 'Comprobando',
    'fr': 'Vérification',
    'ja': '計測中',
    'ko': '확인 중',
    'ru': 'Проверка',
  },
  'mineR11.status': <String, String>{
    'zh': '运行状态',
    'en': 'Status',
    'es': 'Estado',
    'fr': 'Statut',
    'ja': '状態',
    'ko': '상태',
    'ru': 'Статус',
  },
  'mineR11.overview': <String, String>{
    'zh': '运行概览',
    'en': 'Overview',
    'es': 'Resumen',
    'fr': 'Aperçu',
    'ja': '概要',
    'ko': '개요',
    'ru': 'Обзор',
  },
  'mineR11.manageSubscriptions': <String, String>{
    'zh': '管理订阅源',
    'en': 'Manage subscriptions',
    'es': 'Gestionar suscripciones',
    'fr': 'Gérer les abonnements',
    'ja': '購読ソースを管理',
    'ko': '구독 소스 관리',
    'ru': 'Управление подписками',
  },
};

/// 按当前 [AppStrings.language] 取 R1.1「我的」页文案。
String mineR11String(AppStrings s, String key) {
  final Map<String, String>? row = kMineR11Strings[key];
  if (row == null) return key;
  final String? value = row[s.language.code] ?? row['en'] ?? row['zh'];
  return (value == null || value.isEmpty) ? key : value;
}
