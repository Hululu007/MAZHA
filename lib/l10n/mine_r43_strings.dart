import 'package:m3_catvod/l10n/app_strings.dart';

/// R4.3「我的」页新增文案（订阅源信息面板 / 直播快捷卡 / 订阅源管理入口）。
///
/// 单独成表而不并入 `kSurfaceStrings`：后者在 P9 受保护文件清单内，
/// R4.3 不改动该文件。解析规则与 [AppStrings.id] 一致：
/// 当前语言 → 英语 → 中文，缺行原样返回 key。
const Map<String, Map<String, String>> kMineR43Strings =
    <String, Map<String, String>>{
      'mine.subscriptions': <String, String>{
        'zh': '订阅源',
        'en': 'Subscriptions',
        'es': 'Suscripciones',
        'fr': 'Abonnements',
        'ja': '購読ソース',
        'ko': '구독 소스',
        'ru': 'Подписки',
      },
      'mine.live': <String, String>{
        'zh': '直播',
        'en': 'Live',
        'es': 'En vivo',
        'fr': 'Direct',
        'ja': 'ライブ',
        'ko': '라이브',
        'ru': 'Эфир',
      },
      'mine.trustedProxy': <String, String>{
        'zh': '可信代理（Fake-IP）',
        'en': 'Trusted proxy (Fake-IP)',
        'es': 'Proxy confiable (Fake-IP)',
        'fr': 'Proxy de confiance (Fake-IP)',
        'ja': '信頼プロキシ（Fake-IP）',
        'ko': '신뢰 프록시(Fake-IP)',
        'ru': 'Доверенный прокси (Fake-IP)',
      },
      'mine.trustedProxyOff': <String, String>{
        'zh': '默认关闭',
        'en': 'Off by default',
        'es': 'Desactivado por defecto',
        'fr': 'Désactivé par défaut',
        'ja': '既定でオフ',
        'ko': '기본 꺼짐',
        'ru': 'Отключено по умолчанию',
      },
    };

/// 按当前 [AppStrings.language] 取 R4.3 文案。
String mineR43String(AppStrings s, String key) {
  final Map<String, String>? row = kMineR43Strings[key];
  if (row == null) return key;
  final String? value = row[s.language.code] ?? row['en'] ?? row['zh'];
  return (value == null || value.isEmpty) ? key : value;
}
