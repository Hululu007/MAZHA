import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';

/// 一个 SpiderHost 对话框选项。
@immutable
class SpiderDialogChoice {
  const SpiderDialogChoice({required this.value, required this.label});

  final String value;
  final String label;

  static SpiderDialogChoice? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final String value = _string(raw['value']);
    if (value.isEmpty) return null;
    final String label = _string(raw['label']);
    return SpiderDialogChoice(
      value: value,
      label: label.isEmpty ? value : label,
    );
  }
}

/// 字段级校验错误。原生 required 错误没有文案，展示时需要回退到 code。
@immutable
class SpiderDialogFieldError {
  const SpiderDialogFieldError({
    required this.code,
    required this.count,
    required this.message,
  });

  final String code;
  final int count;
  final String message;

  bool get isPresent => code.isNotEmpty || message.isNotEmpty;

  String get displayMessage {
    final String text = message.trim();
    if (text.isEmpty) {
      return code.isEmpty ? '输入内容不符合要求' : code;
    }
    if (code.isEmpty || text.contains('[$code]')) return text;
    return '$text [$code]';
  }
}

@immutable
class SpiderDialogField {
  const SpiderDialogField({
    required this.name,
    required this.type,
    required this.label,
    required this.helperText,
    required this.required,
    required this.min,
    required this.max,
    required this.enabled,
    required this.multiple,
    required this.value,
    required this.values,
    required this.choices,
    required this.error,
  });

  final String name;
  final String type;
  final String label;
  final String helperText;
  final bool required;
  final int min;
  final int max;
  final bool enabled;

  /// 原生 `multiple`，`multiselect` 类型恒为 true。
  final bool multiple;

  /// 单值字段的当前值。
  final String value;

  /// 多选字段的当前值。
  final List<String> values;

  final List<SpiderDialogChoice> choices;
  final SpiderDialogFieldError? error;

  bool get isSelect => type == 'select';
  bool get isMultiSelect => type == 'multiselect' || multiple;
  bool get isChoice => isSelect || isMultiSelect;
  String get displayLabel => label.isNotEmpty ? label : name;
  String? get errorText =>
      error?.isPresent == true ? error!.displayMessage : null;

  static SpiderDialogField? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final String name = _string(raw['name']);
    if (name.isEmpty) return null;
    final String type = _string(raw['type'], fallback: 'text');
    final bool multiple = raw['multiple'] == true || type == 'multiselect';
    final List<SpiderDialogChoice> choices = <SpiderDialogChoice>[];
    final Object? rawChoices = raw['choices'];
    if (rawChoices is List) {
      for (final Object? item in rawChoices) {
        final SpiderDialogChoice? choice = SpiderDialogChoice.fromJson(item);
        if (choice != null) choices.add(choice);
      }
    }
    final List<String> values = <String>[];
    final Object? rawValue = raw['value'];
    if (multiple && rawValue is List) {
      for (final Object? item in rawValue) {
        if (item != null) values.add(item.toString());
      }
    }
    final SpiderDialogFieldError? error = _fieldError(raw['error']);
    final String label = _string(raw['label']);
    return SpiderDialogField(
      name: name,
      type: type,
      label: label.isEmpty ? name : label,
      helperText: _string(raw['helperText']),
      required: raw['required'] == true,
      min: _int(raw['min'], fallback: 0),
      max: _int(raw['max'], fallback: 1 << 31),
      enabled: raw['enabled'] != false,
      multiple: multiple,
      value: multiple ? '' : _string(rawValue),
      values: List<String>.unmodifiable(values),
      choices: List<SpiderDialogChoice>.unmodifiable(choices),
      error: error,
    );
  }
}

SpiderDialogFieldError? _fieldError(Object? raw) {
  if (raw is! Map) return null;
  final SpiderDialogFieldError error = SpiderDialogFieldError(
    code: _string(raw['code']),
    count: _int(raw['count'], fallback: 0),
    message: _string(raw['message']),
  );
  return error.isPresent ? error : null;
}

@immutable
class SpiderDialogButton {
  const SpiderDialogButton({
    required this.id,
    required this.label,
    required this.enabled,
  });

  final String id;
  final String label;
  final bool enabled;

  static SpiderDialogButton? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final String id = _string(raw['id']);
    if (id.isEmpty) return null;
    final String label = _string(raw['label']);
    return SpiderDialogButton(
      id: id,
      label: label.isEmpty ? id : label,
      enabled: raw['enabled'] != false,
    );
  }
}

@immutable
class SpiderDialogData {
  const SpiderDialogData({
    required this.id,
    required this.title,
    required this.message,
    required this.copyable,
    required this.cancelable,
    required this.defaultButtons,
    required this.qrcode,
    required this.qrcodeSize,
    required this.image,
    required this.busy,
    required this.activeButton,
    required this.inputs,
    required this.buttons,
  });

  final String id;
  final String title;
  final String message;
  final bool copyable;
  final bool cancelable;
  final bool defaultButtons;
  final String? qrcode;
  final int qrcodeSize;
  final String? image;
  final bool busy;
  final String? activeButton;
  final List<SpiderDialogField> inputs;
  final List<SpiderDialogButton> buttons;

  String get displayTitle => title.trim().isNotEmpty ? title : '站源请求';

  /// 解析原生 `Session.snapshot()` 的 JSON 字符串；格式不符时返回 null，
  /// 不猜测、不伪造对话框。
  static SpiderDialogData? fromSnapshot(String raw, {String fallbackId = ''}) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Map<Object?, Object?> map = decoded;
      final String id = _string(map['id'], fallback: fallbackId);
      if (id.isEmpty) return null;
      final List<SpiderDialogField> inputs = <SpiderDialogField>[];
      final Object? rawInputs = map['inputs'];
      if (rawInputs is List) {
        for (final Object? item in rawInputs) {
          final SpiderDialogField? field = SpiderDialogField.fromJson(item);
          if (field != null) inputs.add(field);
        }
      }
      final List<SpiderDialogButton> buttons = <SpiderDialogButton>[];
      final Object? rawButtons = map['buttons'];
      if (rawButtons is List) {
        for (final Object? item in rawButtons) {
          final SpiderDialogButton? button = SpiderDialogButton.fromJson(item);
          if (button != null) buttons.add(button);
        }
      }
      final String? qrcode = _nullableString(map['qrcode']);
      final String? image = _nullableString(map['image']);
      final String activeButton = _string(map['activeButton']);
      return SpiderDialogData(
        id: id,
        title: _string(map['title']),
        message: _string(map['message']),
        copyable: map['copyable'] == true,
        cancelable: map['cancelable'] != false,
        defaultButtons: map['defaultButtons'] == true,
        qrcode: qrcode,
        qrcodeSize: _int(map['qrcodeSize'], fallback: 220).clamp(96, 1024),
        image: image,
        busy: map['busy'] == true,
        activeButton: activeButton.isEmpty ? null : activeButton,
        inputs: List<SpiderDialogField>.unmodifiable(inputs),
        buttons: List<SpiderDialogButton>.unmodifiable(buttons),
      );
    } on Object {
      return null;
    }
  }
}

String _string(Object? value, {String fallback = ''}) {
  if (value == null) return fallback;
  final String text = value.toString();
  return text.isEmpty ? fallback : text;
}

String? _nullableString(Object? value) {
  if (value == null) return null;
  final String text = value.toString();
  return text.isEmpty ? null : text;
}

int _int(Object? value, {required int fallback}) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

/// P14-A：SpiderHost 对话框会话 → Flutter 统一展示层。
///
/// 展示顺序由原生 `shown` 事件决定，多个对话框按到达顺序排队；每次只渲染
/// 队首，关闭/完成后切换到下一个。提交与取消仍由原生 `SpiderDialogSession`
/// 校验和执行，本控制器只转发，不伪造成功、不绕过其 120s 超时。
class SpiderInteractionController extends ChangeNotifier {
  SpiderInteractionController({
    Future<bool> Function(
      String id,
      String buttonId,
      Map<String, Object?> values,
    )?
    submit,
    Future<bool> Function(String id)? dismiss,
  }) : _submit =
           submit ??
           ((id, buttonId, values) =>
               CatVodApi.instance.submitSpiderDialog(id, buttonId, values)),
       _dismiss =
           dismiss ?? ((id) => CatVodApi.instance.dismissSpiderDialog(id));

  static final SpiderInteractionController instance =
      SpiderInteractionController();

  final Future<bool> Function(
    String id,
    String buttonId,
    Map<String, Object?> values,
  )
  _submit;
  final Future<bool> Function(String id) _dismiss;

  final List<SpiderDialogData> _queue = <SpiderDialogData>[];
  final Map<String, Map<String, Object?>> _drafts =
      <String, Map<String, Object?>>{};
  SpiderDialogData? _active;
  bool _sending = false;
  bool _dismissing = false;
  String? _sendingButtonId;
  String? _errorMessage;

  SpiderDialogData? get active => _active;
  bool get sending => _sending;
  bool get dismissing => _dismissing;
  String? get sendingButtonId => _sendingButtonId;
  String? get errorMessage => _errorMessage;

  /// 统一的交互宿主可能暂时被站源二维码抢占（例如另一个播放任务弹出 Guard
  /// 验证），Spider 表单的 State 会被卸载。草稿按 dialog id 暂存在控制器里，
  /// 直到服务端刷新或对话框关闭，避免用户输入被静默清空。
  Map<String, Object?>? draftFor(String id) => _drafts[id];

  void saveDraft(String id, Map<String, Object?> values) {
    if (id.isEmpty) return;
    _drafts[id] = Map<String, Object?>.unmodifiable(values);
  }

  /// 处理原生 `spiderDialogEvent`。未知 action / 损坏快照直接忽略。
  void handleEvent(Map<String, Object?> event) {
    final String action = event['action']?.toString() ?? '';
    final String id = event['id']?.toString() ?? '';
    final Object? raw = event['snapshot'];
    final String snapshot = raw is String ? raw : '';

    switch (action) {
      case 'shown':
        final SpiderDialogData? data = SpiderDialogData.fromSnapshot(
          snapshot,
          fallbackId: id,
        );
        if (data == null) return;
        if (_active?.id == data.id) {
          _active = data;
          _errorMessage = null;
        } else {
          final int queued = _queue.indexWhere(
            (SpiderDialogData item) => item.id == data.id,
          );
          if (queued >= 0) {
            _queue[queued] = data;
          } else {
            _queue.add(data);
          }
          _promote();
          if (_active?.id == data.id) {
            _dismissing = false;
            _sending = false;
            _sendingButtonId = null;
            _errorMessage = null;
          }
        }
        notifyListeners();
        return;

      case 'refreshed':
        final SpiderDialogData? data = SpiderDialogData.fromSnapshot(
          snapshot,
          fallbackId: id,
        );
        if (data == null) return;
        _drafts.remove(data.id);
        if (_active?.id == data.id) {
          _active = data;
          _sending = false;
          _sendingButtonId = null;
          _dismissing = false;
          _errorMessage = null;
          notifyListeners();
          return;
        }
        final int queued = _queue.indexWhere(
          (SpiderDialogData item) => item.id == data.id,
        );
        if (queued >= 0) {
          _queue[queued] = data;
          notifyListeners();
        }
        return;

      case 'dismissed':
        if (id.isEmpty) return;
        _drafts.remove(id);
        if (_active?.id == id) {
          _active = null;
          _sending = false;
          _dismissing = false;
          _sendingButtonId = null;
          _errorMessage = null;
          _promote();
          notifyListeners();
          return;
        }
        final int before = _queue.length;
        _queue.removeWhere((SpiderDialogData item) => item.id == id);
        if (_queue.length != before) notifyListeners();
        return;
    }
  }

  void _promote() {
    if (_active == null && _queue.isNotEmpty) {
      _active = _queue.removeAt(0);
    }
  }

  /// 提交某个按钮。字段值由表单构造，控制器只做按钮可用性检查后转发。
  Future<void> submit(String buttonId, Map<String, Object?> values) async {
    final SpiderDialogData? current = _active;
    if (current == null || _sending || _dismissing || current.busy) return;
    final SpiderDialogButton? button = _button(current, buttonId);
    if (button == null || !button.enabled) return;
    final String id = current.id;
    _sending = true;
    _sendingButtonId = buttonId;
    _errorMessage = null;
    notifyListeners();
    bool ok = false;
    try {
      ok = await _submit(id, buttonId, values);
    } on Object {
      ok = false;
    }
    if (_active?.id != id) return;
    if (ok) {
      // 成功提交后由原生 refreshed/dismissed 事件结束等待态，保证展示的是
      // 新快照（含字段错误或 busy 状态），不在 Dart 侧提前猜测结果。
      return;
    }
    _sending = false;
    _sendingButtonId = null;
    _errorMessage = '提交失败，请重试';
    notifyListeners();
  }

  /// 取消当前对话框。只有原生确认完成（随后收到 dismissed）才关闭面板。
  Future<void> dismiss() async {
    final SpiderDialogData? current = _active;
    if (current == null || _sending || _dismissing) return;
    final String id = current.id;
    _dismissing = true;
    _errorMessage = null;
    notifyListeners();
    bool ok = false;
    try {
      ok = await _dismiss(id);
    } on Object {
      ok = false;
    }
    if (_active?.id != id) return;
    if (ok) {
      return;
    }
    _dismissing = false;
    _errorMessage = '站源验证尚未关闭，请再试一次';
    notifyListeners();
  }

  SpiderDialogButton? _button(SpiderDialogData dialog, String id) {
    for (final SpiderDialogButton button in dialog.buttons) {
      if (button.id == id) return button;
    }
    return null;
  }

  @visibleForTesting
  void clear() {
    _queue.clear();
    _drafts.clear();
    _active = null;
    _sending = false;
    _dismissing = false;
    _sendingButtonId = null;
    _errorMessage = null;
    notifyListeners();
  }
}
