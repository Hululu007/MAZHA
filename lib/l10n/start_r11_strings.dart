import 'package:m3_catvod/l10n/app_strings.dart';

/// R1.1 首次启动「开始使用」流程文案（7 语言）。
///
/// 新增独立表而不是改 `kSurfaceStrings`（P9 受保护）；引导页的文案全部走
/// [startR11String]，源码里不出现单引号中文字面量。解析顺序：
/// 当前语言 → 英语 → 中文，缺行原样返回 key。
const Map<String, Map<String, String>>
kStartR11Strings = <String, Map<String, String>>{
  'startR11.title': <String, String>{
    'zh': '开始使用',
    'en': 'Get started',
    'es': 'Empezar',
    'fr': 'Commencer',
    'ja': 'はじめる',
    'ko': '시작하기',
    'ru': 'Начало работы',
  },
  'startR11.subtitle': <String, String>{
    'zh': '添加一个可用的订阅源，马上开始观影',
    'en': 'Add a working subscription and start watching',
    'es': 'Añade una suscripción válida y empieza a ver',
    'fr': 'Ajoutez un abonnement valide et commencez à regarder',
    'ja': '有効な購読ソースを追加して視聴を始めましょう',
    'ko': '사용 가능한 구독 소스를 추가하고 바로 시청하세요',
    'ru': 'Добавьте рабочую подписку и начинайте смотреть',
  },
  'startR11.fieldLabel': <String, String>{
    'zh': '订阅地址',
    'en': 'Subscription URL',
    'es': 'URL de suscripción',
    'fr': "URL d'abonnement",
    'ja': '購読URL',
    'ko': '구독 URL',
    'ru': 'URL подписки',
  },
  'startR11.hint': <String, String>{
    'zh': '粘贴订阅地址或 TVBox 配置 JSON',
    'en': 'Paste a subscription URL or TVBox config JSON',
    'es': 'Pega una URL de suscripción o un JSON de configuración de TVBox',
    'fr': 'Collez une URL d’abonnement ou un JSON de configuration TVBox',
    'ja': '購読URLまたはTVBox設定JSONを貼り付け',
    'ko': '구독 URL 또는 TVBox 설정 JSON을 붙여넣기',
    'ru': 'Вставьте URL подписки или JSON конфигурации TVBox',
  },
  'startR11.paste': <String, String>{
    'zh': '粘贴',
    'en': 'Paste',
    'es': 'Pegar',
    'fr': 'Coller',
    'ja': '貼り付け',
    'ko': '붙여넣기',
    'ru': 'Вставить',
  },
  'startR11.add': <String, String>{
    'zh': '添加并开始',
    'en': 'Add and start',
    'es': 'Añadir y empezar',
    'fr': 'Ajouter et commencer',
    'ja': '追加して開始',
    'ko': '추가하고 시작',
    'ru': 'Добавить и начать',
  },
  'startR11.parsing': <String, String>{
    'zh': '正在解析订阅…',
    'en': 'Parsing subscription…',
    'es': 'Analizando suscripción…',
    'fr': 'Analyse de l’abonnement…',
    'ja': '購読を解析中…',
    'ko': '구독 분석 중…',
    'ru': 'Разбор подписки…',
  },
  'startR11.empty': <String, String>{
    'zh': '先填一个订阅地址',
    'en': 'Enter a subscription URL first',
    'es': 'Introduce una URL de suscripción',
    'fr': 'Saisissez une URL d’abonnement',
    'ja': '購読URLを入力してください',
    'ko': '구독 URL을 먼저 입력하세요',
    'ru': 'Сначала введите URL подписки',
  },
  'startR11.invalid': <String, String>{
    'zh': '没有解析到可用内容，请检查订阅地址',
    'en': 'No usable content found — check the subscription URL',
    'es': 'No se encontró contenido utilizable; comprueba la URL',
    'fr': 'Aucun contenu exploitable — vérifiez l’URL',
    'ja': '利用できるコンテンツが見つかりません。URLを確認してください',
    'ko': '사용할 수 있는 콘텐츠가 없습니다. 구독 URL을 확인하세요',
    'ru': 'Не удалось получить содержимое — проверьте URL подписки',
  },
  'startR11.failed': <String, String>{
    'zh': '解析失败：{error}',
    'en': 'Could not parse: {error}',
    'es': 'No se pudo analizar: {error}',
    'fr': 'Échec de l’analyse : {error}',
    'ja': '解析に失敗しました：{error}',
    'ko': '분석하지 못했습니다: {error}',
    'ru': 'Не удалось разобрать: {error}',
  },
  'startR11.privacy': <String, String>{
    'zh': '订阅地址只保存在本机',
    'en': 'The subscription URL stays on this device',
    'es': 'La URL solo se guarda en este dispositivo',
    'fr': 'L’URL reste sur cet appareil',
    'ja': '購読URLはこの端末にのみ保存されます',
    'ko': '구독 URL은 이 기기에만 저장됩니다',
    'ru': 'URL подписки хранится только на этом устройстве',
  },
  'startR11.welcomeTitle': <String, String>{
    'zh': '欢迎使用 MAZHA',
    'en': 'Welcome to MAZHA',
    'es': 'Te damos la bienvenida a MAZHA',
    'fr': 'Bienvenue dans MAZHA',
    'ja': 'MAZHA へようこそ',
    'ko': 'MAZHA에 오신 것을 환영합니다',
    'ru': 'Добро пожаловать в MAZHA',
  },
  'startR11.welcomeSubtitle': <String, String>{
    'zh': '添加订阅源，开始你的观影之旅',
    'en': 'Add a subscription source to start watching',
    'es': 'Añade una fuente de suscripción para empezar a ver',
    'fr': 'Ajoutez une source d’abonnement pour commencer à regarder',
    'ja': '購読ソースを追加して視聴を始めましょう',
    'ko': '구독 소스를 추가하고 시청을 시작하세요',
    'ru': 'Добавьте источник подписки, чтобы начать просмотр',
  },
  'startR11.startAction': <String, String>{
    'zh': '开始使用',
    'en': 'Get started',
    'es': 'Empezar',
    'fr': 'Commencer',
    'ja': 'はじめる',
    'ko': '시작하기',
    'ru': 'Начать',
  },
  'startR11.addTitle': <String, String>{
    'zh': '添加订阅源',
    'en': 'Add a source',
    'es': 'Añadir una fuente',
    'fr': 'Ajouter une source',
    'ja': '購読ソースを追加',
    'ko': '구독 소스 추가',
    'ru': 'Добавить источник',
  },
  'startR11.addSubtitle': <String, String>{
    'zh': '粘贴或输入订阅地址，MAZHA 会校验后自动保存',
    'en': 'Paste or enter a subscription URL — MAZHA verifies and saves it',
    'es':
        'Pega o escribe una URL de suscripción; MAZHA la verifica y la guarda',
    'fr': 'Collez ou saisissez une URL d’abonnement — MAZHA la vérifie et l’enregistre',
    'ja': '購読URLを貼り付けるか入力してください。MAZHA が確認して保存します',
    'ko': '구독 URL을 붙여넣거나 입력하세요. MAZHA가 확인 후 저장합니다',
    'ru': 'Вставьте или введите URL подписки — MAZHA проверит и сохранит его',
  },
  'startR11.back': <String, String>{
    'zh': '返回',
    'en': 'Back',
    'es': 'Atrás',
    'fr': 'Retour',
    'ja': '戻る',
    'ko': '뒤로',
    'ru': 'Назад',
  },
  'startR11.retry': <String, String>{
    'zh': '重试',
    'en': 'Try again',
    'es': 'Reintentar',
    'fr': 'Réessayer',
    'ja': '再試行',
    'ko': '다시 시도',
    'ru': 'Повторить',
  },
};

/// 按当前 [AppStrings.language] 取首次启动引导文案。
String startR11String(AppStrings s, String key) {
  final Map<String, String>? row = kStartR11Strings[key];
  if (row == null) return key;
  final String? value = row[s.language.code] ?? row['en'] ?? row['zh'];
  return (value == null || value.isEmpty) ? key : value;
}
