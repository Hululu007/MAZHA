import 'package:flutter/foundation.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';

/// 站源自己要求的验证方式。它和 MAZHA 官方网盘账号授权是两条不同的业务：
/// 官方授权走 [PanLoginCenter]；这里的二维码来自第三方站源（例如 Guard），
/// 仅用于该站源的登录/加速，不能标成 MAZHA 账号授权。
enum SiteQrMode { accelerate, login }

@immutable
class SiteQrInteraction {
  const SiteQrInteraction({
    required this.id,
    required this.provider,
    required this.siteKey,
    required this.siteName,
    required this.mode,
    required this.qrData,
  });

  final String id;
  final String provider;
  final String siteKey;
  final String siteName;
  final SiteQrMode mode;

  /// Guard 原始二维码内容。只保存在内存里；不写日志、不落盘。
  final String qrData;

  String get providerLabel => switch (provider) {
    'quark' => '夸克网盘',
    'uc' => 'UC 网盘',
    'baidu' => '百度网盘',
    'aliyun' => '阿里云盘',
    _ => provider.isEmpty ? '站源' : provider,
  };

  String get siteLabel => siteName.isNotEmpty ? siteName : '当前站源';
}

/// P14-A：Guard 原生二维码 → Flutter 统一展示层的事件桥。
///
/// 只管理“需要用户扫码”这一种交互；官方账号授权、Spider 输入确认与普通播放
/// 提示继续走各自的业务控制器，后续只复用同一展示外壳。
class SiteInteractionController extends ChangeNotifier {
  SiteInteractionController({
    Future<bool> Function(String provider)? dismissGuard,
  }) : _dismissGuard =
           dismissGuard ??
           ((provider) => CatVodApi.instance.dismissGuardInteraction(provider));

  static final SiteInteractionController instance = SiteInteractionController();

  final Future<bool> Function(String provider) _dismissGuard;

  SiteQrInteraction? _active;
  bool _busy = false;
  String? _errorMessage;

  SiteQrInteraction? get active => _active;
  bool get busy => _busy;
  String? get errorMessage => _errorMessage;

  /// 处理原生桥事件；未知字段/类型直接忽略，不猜测、不伪造二维码。
  void handleEvent(Map<String, Object?> event) {
    final String type = event['type']?.toString() ?? '';
    final String id = event['id']?.toString() ?? '';
    if (type == 'shown') {
      final String qrData = event['qrData']?.toString() ?? '';
      if (id.isEmpty || qrData.isEmpty) return;
      final bool accelerate = event['mode']?.toString() == 'accelerate';
      _active = SiteQrInteraction(
        id: id,
        provider: event['provider']?.toString() ?? '',
        siteKey: event['siteKey']?.toString() ?? '',
        siteName: event['siteName']?.toString() ?? '',
        mode: accelerate ? SiteQrMode.accelerate : SiteQrMode.login,
        qrData: qrData,
      );
      _busy = false;
      _errorMessage = null;
      notifyListeners();
      return;
    }
    if (type == 'closed') {
      final SiteQrInteraction? current = _active;
      if (current == null) return;
      if (id.isNotEmpty && id != current.id) return;
      _active = null;
      _busy = false;
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// 关闭当前站源验证。原生关闭成功后才清掉面板；失败时面板留在原地并
  /// 给出就近错误提示，用户可以重试或稍后再关。
  Future<void> dismiss() async {
    final SiteQrInteraction? current = _active;
    if (current == null || _busy) return;
    final String token = current.id;
    _busy = true;
    _errorMessage = null;
    notifyListeners();
    bool ok = false;
    try {
      ok = await _dismissGuard(current.provider);
    } on Object {
      ok = false;
    }
    if (_active?.id != token) return;
    if (ok) {
      _active = null;
      _busy = false;
      _errorMessage = null;
    } else {
      _busy = false;
      _errorMessage = '站源验证尚未关闭，请再试一次';
    }
    notifyListeners();
  }

  /// 测试/切换账号时清理当前面板；不会调用原生关闭。
  @visibleForTesting
  void clear() {
    _active = null;
    _busy = false;
    _errorMessage = null;
    notifyListeners();
  }
}
