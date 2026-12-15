import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';

import 'latest_value_writer.dart';

/// P5-4-R7：**系统媒体音量**（`flutter_volume_controller`，AudioStream.music）。
///
/// - 读取：`getVolume`（真实系统音量 0..1；Android 返回 int 档位换算值）；
/// - 写入：`setVolume` 经 [LatestValueWriter] 串行合并（高频手势只保留最新值），
///   挂载时 `updateShowSystemUI(false)` 让插件写音量时不弹系统浮窗，离开时恢复 `true`；
/// - 监听：物理音量键 / 其它来源的音量变化经 `addListener` 回调给 UI（仅 Android/iOS 平台可用；
///   平台缺失时不挂监听，`available` 保持 false）。
///
/// 注意：插件明确说明 `updateShowSystemUI` **不控制物理键弹出的系统浮窗**（Android 系统行为）。
class SystemVolumeController {
  SystemVolumeController({this.onExternalChange});

  /// 外部音量变化（物理键等）回调；拖动期间的回声由调用方按需过滤。
  ValueChanged<double>? onExternalChange;

  final LatestValueWriter<double> _writer = LatestValueWriter<double>(
    (double value) => FlutterVolumeController.setVolume(value),
  );

  double? _value;
  StreamSubscription<double>? _listener;
  bool _attached = false;
  bool _disposed = false;

  /// 最近一次已知的系统音量（0..1）；平台不可用时为 null。
  double? get value => _value;

  /// 是否已拿到真实系统音量。
  bool get available => _value != null;

  /// 真实发起的写入次数（测试断言合并）。
  int get writeCount => _writer.writeCount;

  /// 是否有尚未写出的合并值。
  bool get pending => _writer.pending;

  /// 挂载：隐藏系统浮窗 + 读取真实音量 + 订阅外部变化。
  Future<void> attach() async {
    if (_disposed || _attached) return;
    _attached = true;
    try {
      await FlutterVolumeController.updateShowSystemUI(false);
    } on MissingPluginException {
      // 无平台实现。
    } on PlatformException {
      // 忽略：不影响手势本身。
    }
    final double? v = await _read();
    if (_disposed) return;
    _value = v;
    if (v == null) return;
    try {
      _listener = FlutterVolumeController.addListener((double changed) {
        if (_disposed) return;
        final double next = changed.isNaN ? 0.0 : changed.clamp(0.0, 1.0);
        final double? previous = _value;
        _value = next;
        if (previous != null && (previous - next).abs() < 1e-4) return;
        onExternalChange?.call(next);
      }, emitOnStart: false);
    } on MissingPluginException {
      _listener = null;
    } on PlatformException {
      _listener = null;
    }
  }

  Future<double?> _read() async {
    try {
      final double? v = await FlutterVolumeController.getVolume();
      if (v == null || v.isNaN || v.isInfinite) return null;
      return v.clamp(0.0, 1.0);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 提交系统音量（最新值优先串行写入）。平台不可用时只更新本地值。
  void set(double value) {
    if (_disposed) return;
    final double v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    _value = v;
    _writer.submit(v);
  }

  /// 写入完成后回读真实值（Android 档位量化：`(max * volume).toInt()`）。
  Future<double?> refresh() async {
    if (_disposed) return _value;
    final double? v = await _read();
    if (v == null || _disposed) return _value;
    _value = v;
    return _value;
  }

  /// 等待排队写入全部完成。
  Future<void> flush() => _writer.flush();

  /// 离开播放器：等写入完成 + 取消监听 + 恢复系统浮窗默认行为。
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _writer.flush();
    final StreamSubscription<double>? listener = _listener;
    _listener = null;
    if (listener != null) {
      await listener.cancel();
    }
    try {
      FlutterVolumeController.removeListener();
    } catch (_) {
      // 无平台实现。
    }
    try {
      await FlutterVolumeController.updateShowSystemUI(true);
    } on MissingPluginException {
      // 无平台实现。
    } on PlatformException {
      // 忽略。
    }
  }
}
