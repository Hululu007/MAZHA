import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/input.dart';
import 'package:m3_catvod/ui/interaction/spider_interaction_controller.dart';
import 'package:m3_catvod/ui/qr_code.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/typography.dart';

/// Spider 对话框的统一 Flutter 表单。字段、按钮与错误都来自原生 session
/// 快照；本组件不修改会话状态，只把用户输入交回 [SpiderInteractionController]。
class SpiderInteractionBody extends StatefulWidget {
  const SpiderInteractionBody({
    super.key,
    required this.controller,
    required this.dialog,
    required this.maxWidth,
  });

  final SpiderInteractionController controller;
  final SpiderDialogData dialog;
  final double maxWidth;

  @override
  State<SpiderInteractionBody> createState() => _SpiderInteractionBodyState();
}

class _SpiderInteractionBodyState extends State<SpiderInteractionBody> {
  final Map<String, TextEditingController> _text =
      <String, TextEditingController>{};
  final Map<String, Set<String>> _selected = <String, Set<String>>{};
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _syncFields(oldDialog: null, dialog: widget.dialog);
    _restoreDraft();
  }

  @override
  void didUpdateWidget(covariant SpiderInteractionBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dialog.id != widget.dialog.id) {
      _saveDraft(oldWidget.dialog.id, oldWidget.dialog);
      _disposeDrafts();
      _copied = false;
      _syncFields(oldDialog: null, dialog: widget.dialog);
      _restoreDraft();
    } else {
      if (oldWidget.dialog.message != widget.dialog.message) _copied = false;
      _syncFields(oldDialog: oldWidget.dialog, dialog: widget.dialog);
    }
  }

  @override
  void dispose() {
    _saveDraft(widget.dialog.id, widget.dialog);
    _disposeDrafts();
    super.dispose();
  }

  void _saveDraft(String id, SpiderDialogData dialog) {
    if (widget.controller.active?.id != id) return;
    widget.controller.saveDraft(id, _collectValues(dialog));
  }

  void _restoreDraft() {
    final Map<String, Object?>? draft = widget.controller.draftFor(
      widget.dialog.id,
    );
    if (draft == null) return;
    for (final SpiderDialogField field in widget.dialog.inputs) {
      final Object? value = draft[field.name];
      if (field.isChoice) {
        final Set<String> allowed = field.choices
            .map((SpiderDialogChoice choice) => choice.value)
            .toSet();
        if (field.isMultiSelect) {
          if (value is List) {
            _selected[field.name] = value
                .map((Object? item) => item.toString())
                .where(allowed.contains)
                .toSet();
          }
        } else if (value is String) {
          _selected[field.name] = <String>{
            allowed.contains(value) ? value : '',
          };
        }
      } else if (value is String) {
        _text[field.name]?.text = value;
      }
    }
  }

  void _disposeDrafts() {
    for (final TextEditingController controller in _text.values) {
      controller.dispose();
    }
    _text.clear();
    _selected.clear();
  }

  /// 对齐原生 `chooseInitialValue`：仅当服务端值变化时丢弃草稿。选择字段
  /// 另按当前 choices 归一化，避免把已不存在的选项提交给 session。
  void _syncFields({
    required SpiderDialogData? oldDialog,
    required SpiderDialogData dialog,
  }) {
    final Map<String, SpiderDialogField> oldFields =
        <String, SpiderDialogField>{
          for (final SpiderDialogField field
              in oldDialog?.inputs ?? const <SpiderDialogField>[])
            field.name: field,
        };
    final Set<String> names = dialog.inputs
        .map((SpiderDialogField field) => field.name)
        .toSet();
    for (final String name
        in _text.keys.where((String name) => !names.contains(name)).toList()) {
      _text.remove(name)?.dispose();
    }
    _selected.removeWhere(
      (String name, Set<String> _) => !names.contains(name),
    );

    for (final SpiderDialogField field in dialog.inputs) {
      final SpiderDialogField? old = oldFields[field.name];
      final bool serverChanged = old == null || !_sameServerValue(old, field);
      if (field.isChoice) {
        _text.remove(field.name)?.dispose();
        final Set<String> allowed = field.choices
            .map((SpiderDialogChoice choice) => choice.value)
            .toSet();
        final Set<String> previous = _selected[field.name] ?? <String>{};
        if (field.isMultiSelect) {
          final Set<String> current = field.values
              .where(allowed.contains)
              .toSet();
          _selected[field.name] = serverChanged
              ? current
              : previous.where(allowed.contains).toSet();
        } else {
          final String normalized = allowed.contains(field.value)
              ? field.value
              : '';
          final String draft = previous.isEmpty ? normalized : previous.first;
          _selected[field.name] = <String>{
            allowed.contains(draft) ? draft : '',
          };
        }
      } else {
        _selected.remove(field.name);
        final TextEditingController? controller = _text[field.name];
        if (controller == null) {
          _text[field.name] = TextEditingController(text: field.value);
        } else if (serverChanged) {
          controller.text = field.value;
        }
      }
    }
  }

  bool _sameServerValue(SpiderDialogField a, SpiderDialogField b) {
    if (a.type != b.type ||
        a.multiple != b.multiple ||
        a.isMultiSelect != b.isMultiSelect) {
      return false;
    }
    if (a.isMultiSelect) {
      if (a.values.length != b.values.length) return false;
      for (int index = 0; index < a.values.length; index++) {
        if (a.values[index] != b.values[index]) return false;
      }
      return true;
    }
    return a.value == b.value;
  }

  Future<void> _copyMessage() async {
    await Clipboard.setData(ClipboardData(text: widget.dialog.message));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  Future<void> _submit(String buttonId) async {
    await widget.controller.submit(buttonId, _collectValues(widget.dialog));
  }

  Map<String, Object?> _collectValues(SpiderDialogData dialog) {
    final Map<String, Object?> result = <String, Object?>{};
    for (final SpiderDialogField field in dialog.inputs) {
      if (field.isMultiSelect) {
        result[field.name] = List<String>.from(
          _selected[field.name] ?? const <String>{},
        );
      } else if (field.isSelect) {
        final Set<String> selected = _selected[field.name] ?? const <String>{};
        result[field.name] = selected.isEmpty ? '' : selected.first;
      } else {
        result[field.name] = _text[field.name]?.text ?? '';
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final SpiderDialogData dialog = widget.dialog;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool canInteract =
        !dialog.busy &&
        !widget.controller.sending &&
        !widget.controller.dismissing;
    final double qrSize = math.max(
      96,
      math.min(
        dialog.qrcodeSize.toDouble(),
        math.max(96, widget.maxWidth - ExpressiveTokens.space6 * 3),
      ),
    );
    final List<Widget> actions = <Widget>[];
    if (dialog.copyable && dialog.message.isNotEmpty) {
      actions.add(
        ExpressiveButton(
          variant: ExpressiveButtonVariant.text,
          size: ExpressiveButtonSize.small,
          label: _copied ? '已复制' : '复制',
          icon: GlyphIcon(
            _copied ? AppGlyphs.check : AppGlyphs.copy,
            size: ExpressiveTokens.iconSm,
          ),
          onPressed: canInteract ? () => unawaited(_copyMessage()) : null,
        ),
      );
    }
    for (int index = 0; index < dialog.buttons.length; index++) {
      final SpiderDialogButton button = dialog.buttons[index];
      final bool active =
          dialog.activeButton == button.id ||
          widget.controller.sendingButtonId == button.id;
      final bool primary = index == dialog.buttons.length - 1;
      actions.add(
        ExpressiveButton(
          key: ValueKey<String>('spider-button-${button.id}'),
          variant: primary
              ? ExpressiveButtonVariant.filled
              : ExpressiveButtonVariant.outlined,
          size: ExpressiveButtonSize.small,
          label: active && !canInteract ? '处理中' : button.label,
          loading:
              widget.controller.sending &&
              widget.controller.sendingButtonId == button.id,
          onPressed: canInteract && button.enabled
              ? () => unawaited(_submit(button.id))
              : null,
        ),
      );
    }
    // 默认 OK 对话框沿用原生语义：额外提供显式取消；自定义按钮只看
    // cancelable（头部关闭/系统返回），不额外添按钮。
    if (dialog.defaultButtons) {
      actions.add(
        ExpressiveButton(
          variant: ExpressiveButtonVariant.outlined,
          size: ExpressiveButtonSize.small,
          label: '取消',
          onPressed: canInteract
              ? () => unawaited(widget.controller.dismiss())
              : null,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: ExpressiveTokens.controlHeightMd,
              height: ExpressiveTokens.controlHeightMd,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: colors.primaryContainer,
                shape: AppShape.md,
              ),
              child: GlyphIcon(
                dialog.qrcode != null || dialog.image != null
                    ? AppGlyphs.qrCode
                    : AppGlyphs.info,
                size: ExpressiveTokens.iconMd,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: ExpressiveTokens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      dialog.displayTitle,
                      style: AppTextStyle.title2.of(context, emphasized: true),
                    ),
                  ),
                  const SizedBox(height: ExpressiveTokens.space1),
                  Text(
                    '站源交互 · 请按站点提示完成',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (dialog.cancelable) ...<Widget>[
              const SizedBox(width: ExpressiveTokens.space2),
              ExpressiveIconButton(
                icon: const GlyphIcon(
                  AppGlyphs.close,
                  size: ExpressiveTokens.iconLg,
                ),
                tooltip: '关闭站源请求',
                onPressed: canInteract
                    ? () => unawaited(widget.controller.dismiss())
                    : null,
              ),
            ],
          ],
        ),
        if (dialog.message.isNotEmpty) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space4),
          SelectableText(
            dialog.message,
            style: AppTextStyle.subheadline.of(context),
          ),
        ],
        if (dialog.qrcode != null) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space4),
          Center(
            child: Container(
              padding: const EdgeInsets.all(ExpressiveTokens.space3),
              decoration: ShapeDecoration(
                color: colors.surfaceContainerLowest,
                shape: AppShape.xl,
              ),
              child: QrCodeView.fits(dialog.qrcode!)
                  ? Semantics(
                      image: true,
                      label: '站源对话框二维码，请使用对应 APP 扫描',
                      child: ExcludeSemantics(
                        child: QrCodeView(data: dialog.qrcode!, size: qrSize),
                      ),
                    )
                  : Text(
                      '二维码内容过长，站源请求暂不可用。',
                      textAlign: TextAlign.center,
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: colors.error),
                    ),
            ),
          ),
        ],
        if (dialog.image != null) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space4),
          _buildImage(context, dialog.image!),
        ],
        for (final SpiderDialogField field in dialog.inputs) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space4),
          _buildField(context, field, canInteract),
        ],
        if (widget.controller.sending ||
            widget.controller.dismissing) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space4),
          Text(
            widget.controller.dismissing ? '正在关闭站源请求…' : '等待站源响应…',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.onSurfaceVariant),
          ),
        ],
        if (actions.isNotEmpty) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space4),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: ExpressiveTokens.space2,
            runSpacing: ExpressiveTokens.space2,
            children: actions,
          ),
        ],
        if (widget.controller.errorMessage case final String error) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space3),
          DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.errorContainer,
              shape: AppShape.md,
            ),
            child: Padding(
              padding: const EdgeInsets.all(ExpressiveTokens.space3),
              child: Text(
                error,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colors.onErrorContainer),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildImage(BuildContext context, String data) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final int comma = data.indexOf(',');
    if (!data.startsWith('data:image/') || comma < 0) {
      return _inlineImageError(context);
    }
    try {
      final Uint8List bytes = base64Decode(data.substring(comma + 1));
      if (bytes.isEmpty) return _inlineImageError(context);
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: colors.surfaceContainerLowest,
          shape: AppShape.md,
        ),
        child: Image.memory(
          bytes,
          fit: BoxFit.contain,
          semanticLabel: '站源请求图片',
          errorBuilder: (
            BuildContext context,
            Object error,
            StackTrace? stack,
          ) => _inlineImageError(context),
        ),
      );
    } on Object {
      return _inlineImageError(context);
    }
  }

  Widget _inlineImageError(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.errorContainer,
        shape: AppShape.md,
      ),
      child: Padding(
        padding: const EdgeInsets.all(ExpressiveTokens.space3),
        child: Text(
          '图片内容无法解析，站源请求仍可继续。',
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: colors.onErrorContainer),
        ),
      ),
    );
  }

  Widget _buildField(
    BuildContext context,
    SpiderDialogField field,
    bool canInteract,
  ) {
    final bool enabled = field.enabled && canInteract;
    if (field.isChoice) {
      return _buildChoiceField(context, field, enabled);
    }
    final TextEditingController controller = _text[field.name]!;
    final InputDecoration decoration = InputDecoration(
      labelText: field.required
          ? '${field.displayLabel} *'
          : field.displayLabel,
      helperText: field.helperText.isEmpty ? null : field.helperText,
      errorText: field.errorText,
      helperMaxLines: 4,
      errorMaxLines: 4,
      alignLabelWithHint: field.type == 'textarea',
    );
    final Key key = ValueKey<String>('spider-input-${field.name}');
    switch (field.type) {
      case 'password':
        return SecretTextFormField(
          key: key,
          controller: controller,
          enabled: enabled,
          decoration: decoration,
          maxLines: 1,
        );
      case 'textarea':
        return TextField(
          key: key,
          controller: controller,
          enabled: enabled,
          minLines: 3,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          decoration: decoration,
        );
      case 'number':
        return TextField(
          key: key,
          controller: controller,
          enabled: enabled,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
          decoration: decoration,
        );
      case 'phone':
        return TextField(
          key: key,
          controller: controller,
          enabled: enabled,
          keyboardType: TextInputType.phone,
          decoration: decoration,
        );
      case 'text':
      default:
        return TextField(
          key: key,
          controller: controller,
          enabled: enabled,
          decoration: decoration,
        );
    }
  }

  Widget _buildChoiceField(
    BuildContext context,
    SpiderDialogField field,
    bool enabled,
  ) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final List<String> values = <String>[];
    final Map<String, String> labels = <String, String>{};
    for (final SpiderDialogChoice choice in field.choices) {
      values.add(choice.value);
      labels[choice.value] = choice.label;
    }
    if (field.isSelect) {
      final Set<String> selected = _selected[field.name] ?? const <String>{};
      final String current = selected.isEmpty ? '' : selected.first;
      if (!values.contains(current)) {
        values.insert(0, '');
        labels[''] = '请选择';
      }
    }
    final Set<String> selected = _selected[field.name] ?? const <String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          field.required ? '${field.displayLabel} *' : field.displayLabel,
          style: AppTextStyle.footnote.of(context),
        ),
        if (field.helperText.isNotEmpty) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space1),
          Text(
            field.helperText,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: ExpressiveTokens.space2),
        if (values.isEmpty)
          Text(
            '暂无可选项',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.onSurfaceVariant),
          )
        else
          ExpressiveChipGroup<String>(
            values: values,
            labelOf: (String value) =>
                value.isEmpty ? '请选择' : (labels[value] ?? value),
            selected: selected,
            mode: field.isMultiSelect
                ? ExpressiveChipGroupMode.multiple
                : ExpressiveChipGroupMode.single,
            role: field.isMultiSelect
                ? ExpressiveChipRole.multi
                : ExpressiveChipRole.choice,
            enabled: enabled,
            scrollable: false,
            onChanged: (Set<String> next) {
              if (!enabled) return;
              setState(() {
                if (field.isMultiSelect) {
                  _selected[field.name] = next
                      .where((String value) => value.isNotEmpty)
                      .toSet();
                } else {
                  final String value = next.isEmpty ? '' : next.first;
                  _selected[field.name] = <String>{value};
                }
              });
            },
          ),
        if (field.errorText case final String error) ...<Widget>[
          const SizedBox(height: ExpressiveTokens.space1),
          Text(
            error,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.error),
          ),
        ],
      ],
    );
  }
}
