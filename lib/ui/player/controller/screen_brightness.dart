import 'package:flutter/services.dart';

/// P5-4-R4 §十·1：**设备真实屏幕亮度**（窗口级覆盖，不改系统设置、不申请权限）。
///
/// 通道：`mazha/screen_brightness`（`ScreenBrightnessBridge.kt`）。
/// - `get` → 当前亮度 0..1（窗口覆盖值，未覆盖时读系统亮度）；
/// - `set` → 设置窗口亮度 0.01..1（离开播放器时 `restore` 还原）；
/// - `restore` → 取消窗口覆盖，回到系统亮度。
///
/// 平台缺失 / 调用失败时返回 `null` / `false`（fail-closed：界面显示真实读取到的
/// 值，不伪造百分比）。
abstract final class ScreenBrightness {
  static const MethodChannel channel = MethodChannel('mazha/screen_brightness');

  /// 读取当前真实亮度；不可用时返回 null。
  static Future<double?> read() async {
    try {
      final num? v = await channel.invokeMethod<num>('get');
      if (v == null) return null;
      return v.toDouble().clamp(0.0, 1.0);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 设置窗口亮度；成功返回 true。
  static Future<bool> set(double value) async {
    try {
      await channel.invokeMethod<Object?>(
        'set',
        <String, Object?>{'value': value.clamp(0.01, 1.0)},
      );
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 还原为系统亮度（取消窗口覆盖）。
  static Future<void> restore() async {
    try {
      await channel.invokeMethod<Object?>('restore');
    } on MissingPluginException {
      // 无平台实现（测试 / 桌面）时不做事，也不留下临时亮度。
    } on PlatformException {
      // 同上：还原失败不影响退出流程。
    }
  }
}
