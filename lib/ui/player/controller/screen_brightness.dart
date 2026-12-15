import 'package:flutter/services.dart';
import 'package:screen_brightness/screen_brightness.dart' as sb;

import 'latest_value_writer.dart';

/// P5-4-R7：**设备真实屏幕亮度**（`screen_brightness` 插件，窗口级 application 亮度）。
///
/// - 读取：`ScreenBrightness().application`（真实窗口覆盖值，未覆盖时由插件回退到系统亮度）；
/// - 写入：`setApplicationScreenBrightness` 经 [LatestValueWriter] 串行合并——
///   同一时刻最多 1 次写入在飞，高频手势只保留最后一个待写值，避免每帧打平台通道；
/// - 退出：`resetApplicationScreenBrightness` 取消窗口覆盖，回到系统亮度。
///
/// 平台缺失 / 调用失败时返回 `null` / `false`（fail-closed：界面不伪造百分比）。
abstract final class ScreenBrightness {
  static final sb.ScreenBrightness _plugin = sb.ScreenBrightness.instance;

  static final LatestValueWriter<double> _writer = LatestValueWriter<double>(
    (double value) => _plugin.setApplicationScreenBrightness(value),
  );

  /// 真实发起的写入次数（测试用于断言不会被每帧提交）。
  static int get writeCount => _writer.writeCount;

  /// 是否还有合并中的待写值。
  static bool get pending => _writer.pending;

  /// 读取当前真实亮度（0..1）；不可用时返回 null。
  static Future<double?> read() async {
    try {
      final double v = await _plugin.application;
      if (v.isNaN || v.isInfinite) return null;
      return v.clamp(0.0, 1.0);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 提交窗口亮度（0.01..1，避免把窗口设成全黑）；最新值优先串行写出。
  static Future<bool> set(double value) async {
    final double v = value.clamp(0.01, 1.0);
    _writer.submit(v);
    return true;
  }

  /// 等待排队写入全部完成。
  static Future<void> flush() => _writer.flush();

  /// 还原为系统亮度（取消窗口覆盖）。
  static Future<void> restore() async {
    try {
      await _writer.flush();
      await _plugin.resetApplicationScreenBrightness();
    } on MissingPluginException {
      // 无平台实现（测试 / 桌面）时不做事，也不留下临时亮度。
    } on PlatformException {
      // 还原失败不影响退出流程。
    } catch (_) {
      // 兜底：任何意外都不阻断退出流程。
    }
  }
}
