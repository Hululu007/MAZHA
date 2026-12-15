import 'dart:async';

/// P5-4-R7：**最新值优先**的串行异步写入器。
///
/// 左右手势的高频 `onVerticalDragUpdate` 不能每帧都直接打一次平台通道：
/// - 同一时刻最多只有 1 次写入在飞；
/// - 在飞期间的多次 `submit` 只保留**最后一个待写值**（中间的丢掉）；
/// - 写入失败被吞掉（平台异常不应打断手势），但失败后仍会继续处理更新的值。
///
/// 测试可读 [writeCount]（真实发起的写入次数）与 [pending]，用来断言不会堆积。
class LatestValueWriter<T> {
  LatestValueWriter(this._write, {this.onError});

  final Future<void> Function(T value) _write;
  final void Function(Object error)? onError;

  T? _pending;
  bool _hasPending = false;
  bool _writing = false;
  Future<void>? _idle;

  /// 真实发起的写入次数（不含被覆盖的待写值）。
  int writeCount = 0;

  /// 当前是否有尚未写出的最新值。
  bool get pending => _hasPending;

  /// 是否有写入在飞。
  bool get busy => _writing;

  /// 提交一个最新值。不等待完成；`flush` 可等待全部写完。
  void submit(T value) {
    _pending = value;
    _hasPending = true;
    if (_writing) return;
    _writing = true;
    _idle = _drain();
  }

  /// 等待当前排队与在飞的写入全部完成。
  Future<void> flush() async {
    final Future<void>? idle = _idle;
    if (idle != null) await idle;
  }

  Future<void> _drain() async {
    try {
      while (_hasPending) {
        final T value = _pending as T;
        _hasPending = false;
        writeCount += 1;
        try {
          await _write(value);
        } catch (e) {
          onError?.call(e);
        }
      }
    } finally {
      _writing = false;
      _idle = null;
    }
  }
}
