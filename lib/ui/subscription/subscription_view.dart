import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/single_file_sources.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/explore/vod_link_match.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/widgets/glass.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/null_status.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/subscription/subscription_success_sheet.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/tvbox/config_source_manager.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart'
    as expressive_icon;
import 'package:material_ui/material_ui.dart';

/// 打开「订阅源」页（首页空态、首页右上角、我的页入口都走这里）。
///
/// [initialInput] 用于从链接匹配结果带入地址，不改变原有添加流程。
Future<void> openSubscriptionPage(
  BuildContext context, {
  String? initialInput,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SubscriptionView(initialInput: initialInput),
    ),
  );
}

/// 订阅源管理：自己填地址 / 粘 JSON → 立刻解析 → 显示站点数。
///
/// 这里**没有任何内置源**，第一次进来是空的，填什么解析什么。
class SubscriptionView extends ConsumerStatefulWidget {
  const SubscriptionView({super.key, this.initialInput});

  final String? initialInput;

  @override
  ConsumerState<SubscriptionView> createState() => _SubscriptionViewState();
}

class _SubscriptionViewState extends ConsumerState<SubscriptionView> {
  final _controller = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    final String? initial = widget.initialInput?.trim();
    if (initial != null && initial.isNotEmpty) {
      _controller.text = initial;
    }
    _controller.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onInputChanged);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// 粘贴剪贴板文字并直接走原添加流程（空剪贴板给明确提示）。
  Future<void> _pasteAndSubmit() async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) {
      return;
    }
    final String text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      setState(() => _message = '剪贴板里没有文字，先把订阅地址复制一下');
      return;
    }
    unawaited(ExpressiveHaptics.selection());
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    setState(() => _message = null);
    await _submit();
  }

  void _clearInput() {
    unawaited(ExpressiveHaptics.press());
    _controller.clear();
    setState(() => _message = null);
  }

  Future<void> _submit() async {
    final input = _controller.text.trim();
    if (input.isEmpty) {
      setState(() => _message = '先填一个订阅地址，或粘一段 TVBox 配置 JSON');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      // 先落盘再让 provider 解析：解析逻辑只有一份，避免两套代码走岔。
      await ref.read(subscriptionListProvider.notifier).add(input);
      // R1.1 修复：空订阅起手时 current 里还没有 URL，reloadCurrent() 会直接
      // 空转；显式 switchTo(input) 才能解析刚加入的地址。
      await ref.read(activeSourceProvider.notifier).switchTo(input);
      final parsed = await ref.read(parsedConfigProvider.future);
      if (!mounted) {
        return;
      }
      if (parsed == null) {
        setState(() => _message = '没有解析到内容');
        return;
      }
      _controller.clear();
      setState(() => _message = null);
      // 成功：大勾 + 彩带 + 马达；用户点「我知道了」就直接回首页看效果
      final confirmed = await showSubscribeSuccessSheet(
        context,
        siteCount: parsed.siteCount,
        elapsedMs: parsed.elapsedMs,
        sourceUrl: parsed.sourceUrl,
      );
      if (confirmed == true && mounted) {
        ref.read(shellProvider.notifier).select(0);
        Navigator.of(context).maybePop();
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _message = '解析失败：$error');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _useUrl(String url) async {
    unawaited(ExpressiveHaptics.selection());
    await ref.read(activeSourceProvider.notifier).switchTo(url);
    if (mounted) {
      setState(() => _message = '已切换到 $url');
    }
  }

  Future<void> _removeUrl(String url) async {
    unawaited(ExpressiveHaptics.press());
    // 删除与「删的正好是当前源」的处理都收在 notifier 里（A0-1）：
    // 改绑剩余第一条 / 全部删光回 idle / generation 自增让迟到结果作废。
    await ref.read(activeSourceProvider.notifier).forgetSource(url);
    if (mounted) {
      setState(() => _message = '已删除 $url');
    }
  }

  /// 改绑订阅地址（A2）：身份不变、当前源跟着走。
  Future<void> _editUrl(String url) async {
    await ExpressiveHaptics.press();
    if (!mounted) {
      return;
    }
    final String? next = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => _EditUrlDialog(initial: url),
    );
    if (next == null || !mounted) {
      return;
    }
    final SubscriptionReplaceResult result = await ref
        .read(activeSourceProvider.notifier)
        .rebindSource(url, next);
    if (!mounted) {
      return;
    }
    setState(() => _message = result.message);
  }

  /// 单文件站源导入（A5）：地址 + 正文二选一，校验交给纯函数。
  ///
  /// 触觉由触发它的 `ExpressiveButton` 统一发，这里不再补一次（P4-6 去重）。
  Future<void> _importSingleFile() async {
    final SingleFileImportResult? result =
        await showDialog<SingleFileImportResult>(
          context: context,
          builder: (BuildContext context) => const _SingleFileImportDialog(),
        );
    if (result == null || !mounted) {
      return;
    }
    if (!result.accepted && result.status != SingleFileImportStatus.duplicate) {
      setState(() => _message = result.message);
      return;
    }
    await ref.read(activeSourceProvider.notifier).reapplyKernel();
    if (mounted) {
      setState(
        () => _message = result.status == SingleFileImportStatus.duplicate
            ? '已覆盖同名单文件站源'
            : '已导入单文件站源',
      );
    }
  }

  Future<void> _removeSingleFile(String url) async {
    unawaited(ExpressiveHaptics.press());
    await ref.read(singleFileSourcesProvider.notifier).remove(url);
    await ref.read(activeSourceProvider.notifier).reapplyKernel();
    if (mounted) {
      setState(() => _message = '已移除单文件站源');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(subscriptionListProvider);
    final parsed = ref.watch(parsedConfigProvider);
    final List<SingleFileSource> singleFiles = ref.watch(
      singleFileSourcesProvider,
    );
    final int fileCount = singleFiles.length;
    final colorScheme = context.colorScheme;
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    final Duration swapDuration = reduce
        ? Duration.zero
        : ExpressiveTokens.durationInstant;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
              child: Row(
                children: [
                  GlassIconButton(
                    glyph: AppGlyphs.arrowBack,
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '订阅源',
                    style: AppTextStyle.pageTitle.of(context, emphasized: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(
                        ExpressiveTokens.cornerXxl,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '添加点播源',
                          style: AppTextStyle.pageTitle.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '支持三种输入：TVBox 配置地址、直接粘配置 JSON、'
                          '或者一个列着配置链接的网页（自动挑第一个能解析的）',
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 16),
                        Material(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: AppRadius.full,
                          clipBehavior: Clip.antiAlias,
                          child: SizedBox(
                            height: 56,
                            child: Row(
                              children: [
                                const SizedBox(width: 18),
                                GlyphIcon(
                                  AppGlyphs.link,
                                  size: 20,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _controller,
                                    focusNode: _focus,
                                    minLines: 1,
                                    maxLines: 1,
                                    textInputAction: TextInputAction.go,
                                    onSubmitted: (_) {
                                      if (!_busy) {
                                        unawaited(_submit());
                                      }
                                    },
                                    style: AppTextStyle.body.of(context),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      border: InputBorder.none,
                                      hintText: 'https://…/tvbox.json',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: _controller,
                                  builder: (context, value, _) {
                                    final bool hasText = value.text.isNotEmpty;
                                    return AnimatedSwitcher(
                                      duration: swapDuration,
                                      transitionBuilder: (child, animation) =>
                                          ScaleTransition(
                                            scale: animation,
                                            child: RotationTransition(
                                              turns: animation,
                                              child: child,
                                            ),
                                          ),
                                      child: hasText
                                          ? Padding(
                                              key: const ValueKey(
                                                'vod-source-clear',
                                              ),
                                              padding: const EdgeInsets.only(
                                                right: 2,
                                              ),
                                              child:
                                                  expressive_icon.ExpressiveIconButton(
                                                    icon: const GlyphIcon(
                                                      AppGlyphs.close,
                                                      size: 16,
                                                    ),
                                                    label: '清空输入',
                                                    visualSize: 32,
                                                    tooltip: '清空输入',
                                                    onPressed: _busy
                                                        ? null
                                                        : _clearInput,
                                                  ),
                                            )
                                          : Padding(
                                              key: const ValueKey(
                                                'vod-source-paste',
                                              ),
                                              padding: const EdgeInsets.only(
                                                right: 10,
                                              ),
                                              child: ExpressiveButton(
                                                variant: ExpressiveButtonVariant
                                                    .tonal,
                                                size:
                                                    ExpressiveButtonSize.small,
                                                label: '粘贴',
                                                onPressed: _busy
                                                    ? null
                                                    : _pasteAndSubmit,
                                              ),
                                            ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_controller.text.trim().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _LinkMatchHint(
                            match: matchVodLink(
                              _controller.text,
                              existingUrls: <String>[
                                ...state.urls,
                                for (final SingleFileSource source
                                    in singleFiles)
                                  source.url,
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        ExpressiveButton(
                          onPressed: _busy ? null : _submit,
                          loading: _busy,
                          label: '添加并解析',
                          expand: true,
                        ),
                        if (_message != null) ...[
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              GlyphIcon(
                                _looksLikeErrorMessage(_message!)
                                    ? AppGlyphs.warning
                                    : AppGlyphs.checkCircle,
                                size: 16,
                                color: _looksLikeErrorMessage(_message!)
                                    ? colorScheme.error
                                    : colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _message!,
                                  style: AppTextStyle.caption1
                                      .of(context)
                                      .copyWith(
                                        color: _looksLikeErrorMessage(_message!)
                                            ? colorScheme.error
                                            : colorScheme.primary,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (parsed.isLoading) ...[
                          const SizedBox(height: 10),
                          Text(
                            '正在解析当前源…',
                            style: AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _ConfigSourceCard(),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '已保存的源（${state.urls.length}）',
                          style: AppTextStyle.headline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                      ),
                      if (state.urls.isNotEmpty)
                        ExpressiveButton(
                          variant: ExpressiveButtonVariant.text,
                          onPressed: () {
                            ref
                                .read(activeSourceProvider.notifier)
                                .reloadCurrent();
                          },
                          icon: const GlyphIcon(AppGlyphs.refresh, size: 16),
                          label: '重新解析',
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (state.urls.isEmpty)
                    const NullStatus(
                      label: '还没有订阅源',
                      description: '上面填一个地址，解析成功后这里会出现条目',
                    )
                  else
                    for (final url in state.urls)
                      _SubscriptionTile(
                        url: url,
                        active: url == state.activeUrl,
                        health: state.health[url],
                        onUse: () => _useUrl(url),
                        onEdit: () => _editUrl(url),
                        onDelete: () => _removeUrl(url),
                      ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '单文件站源（$fileCount）',
                          style: AppTextStyle.headline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                      ),
                      ExpressiveButton(
                        variant: ExpressiveButtonVariant.text,
                        onPressed: _importSingleFile,
                        icon: const GlyphIcon(AppGlyphs.add, size: 16),
                        label: '导入 JS',
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (singleFiles.isEmpty)
                    const NullStatus(
                      label: '还没有单文件站源',
                      description: '导入一个 .js 站源，它会挂在当前订阅源下参与搜索与播放',
                    )
                  else
                    for (final source in singleFiles)
                      _SingleFileTile(
                        source: source,
                        onDelete: () => _removeSingleFile(source.url),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A5 导入对话框：地址、名称、正文三格。校验交给纯函数，界面只负责传值。
class _SingleFileImportDialog extends ConsumerStatefulWidget {
  const _SingleFileImportDialog();

  @override
  ConsumerState<_SingleFileImportDialog> createState() =>
      _SingleFileImportDialogState();
}

class _SingleFileImportDialogState
    extends ConsumerState<_SingleFileImportDialog> {
  final TextEditingController _url = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _content = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final result = await ref
        .read(singleFileSourcesProvider.notifier)
        .import(url: _url.text, name: _name.text, content: _content.text);
    if (!mounted) {
      return;
    }
    if (result.status == SingleFileImportStatus.pythonUnsupported ||
        result.status == SingleFileImportStatus.notJavaScript ||
        result.status == SingleFileImportStatus.tooLarge ||
        result.status == SingleFileImportStatus.emptyUrl) {
      setState(() => _error = result.message);
      return;
    }
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('导入单文件站源'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _url,
            decoration: const InputDecoration(
              labelText: 'js 地址或 local://名字',
              hintText: 'https://…/spider.js',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: '显示名称（可选）'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _content,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(labelText: '脚本内容（可选，留空则按地址抓取）'),
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              _error,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        ExpressiveButton(
          variant: ExpressiveButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
          label: '取消',
        ),
        ExpressiveButton(
          variant: ExpressiveButtonVariant.filled,
          onPressed: _submit,
          label: '导入',
        ),
      ],
    );
  }
}

class _SingleFileTile extends StatelessWidget {
  const _SingleFileTile({required this.source, required this.onDelete});

  final SingleFileSource source;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final bool runnable = source.runnable;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: SurfaceLevel.card.colorOf(colorScheme),
        borderRadius: AppRadius.all(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              GlyphIcon(
                runnable ? AppGlyphs.link : AppGlyphs.error,
                size: 18,
                color: runnable
                    ? colorScheme.onSurfaceVariant
                    : colorScheme.error,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      source.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.body.of(context, emphasized: true),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      runnable ? source.url : '不支持 Python 站源运行',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(
                            color: runnable
                                ? colorScheme.onSurfaceVariant
                                : colorScheme.error,
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onDelete,
                icon: const GlyphIcon(AppGlyphs.delete, size: 18),
                tooltip: '移除',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubscriptionTile extends StatelessWidget {
  const _SubscriptionTile({
    required this.url,
    required this.active,
    required this.onUse,
    required this.onDelete,
    required this.onEdit,
    this.health,
  });

  final String url;
  final bool active;
  final VoidCallback onUse;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final SubscriptionHealth? health;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final broken = health?.ok == false;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: active
            ? colorScheme.secondaryContainer
            : SurfaceLevel.card.colorOf(colorScheme),
        borderRadius: AppRadius.all(14),
        child: InkWell(
          borderRadius: AppRadius.all(14),
          onTap: active ? null : onUse,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: [
                GlyphIcon(
                  broken
                      ? AppGlyphs.error
                      : (active ? AppGlyphs.checkCircle : AppGlyphs.link),
                  size: 18,
                  color: active
                      ? colorScheme.onSecondaryContainer
                      : (broken
                            ? colorScheme.error
                            : colorScheme.onSurfaceVariant),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        url,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.subheadline.of(
                          context,
                          emphasized: active,
                        ),
                      ),
                      if (active)
                        Text(
                          '当前使用',
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(
                                color: colorScheme.onSecondaryContainer,
                              ),
                        ),
                      if (health?.ok == false)
                        Text(
                          '上次解析失败：${health?.error ?? '未知原因'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: colorScheme.error),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '修改地址',
                  onPressed: onEdit,
                  icon: const GlyphIcon(AppGlyphs.edit, size: 18),
                ),
                IconButton(
                  tooltip: '删除',
                  onPressed: onDelete,
                  icon: const GlyphIcon(AppGlyphs.delete, size: 18),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 改绑订阅地址（A2）：只改地址，不碰订阅身份与收藏。
class _EditUrlDialog extends StatefulWidget {
  const _EditUrlDialog({required this.initial});

  final String initial;

  @override
  State<_EditUrlDialog> createState() => _EditUrlDialogState();
}

class _EditUrlDialogState extends State<_EditUrlDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('修改订阅地址'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(labelText: '新的订阅地址'),
          ),
          const SizedBox(height: 8),
          Text(
            '改完仍是同一条订阅：收藏、观看记录与墓碑都不会断开。',
            style: AppTextStyle.caption2.of(context),
          ),
        ],
      ),
      actions: [
        ExpressiveButton(
          variant: ExpressiveButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
          label: '取消',
        ),
        ExpressiveButton(
          variant: ExpressiveButtonVariant.filled,
          onPressed: () {
            final String value = _controller.text.trim();
            if (value.isEmpty) {
              return;
            }
            Navigator.of(context).pop(value);
          },
          label: '改绑',
        ),
      ],
    );
  }
}

bool _looksLikeErrorMessage(String message) =>
    message.startsWith('解析失败') ||
    message.startsWith('先填') ||
    message.startsWith('没有解析') ||
    message.startsWith('剪贴板');

/// 实时匹配提示：只展示 matchVodLink 的真实结果，不自动改动输入。
class _LinkMatchHint extends StatelessWidget {
  const _LinkMatchHint({required this.match});

  final VodLinkMatch match;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colorScheme;
    final bool bad =
        match.kind == VodLinkMatchKind.invalid ||
        match.kind == VodLinkMatchKind.unrecognized;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlyphIcon(
          bad
              ? AppGlyphs.warning
              : match.kind == VodLinkMatchKind.existing
              ? AppGlyphs.checkCircle
              : AppGlyphs.addCircle,
          size: 16,
          color: bad ? cs.error : cs.primary,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${match.title} · ${match.message}',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: bad ? cs.error : cs.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// P10-F F1: current config-source status, connection test, refresh and
/// rollback. It sits in the existing subscription page without changing the
/// source list layout.
class _ConfigSourceCard extends ConsumerStatefulWidget {
  const _ConfigSourceCard();

  @override
  ConsumerState<_ConfigSourceCard> createState() => _ConfigSourceCardState();
}

class _ConfigSourceCardState extends ConsumerState<_ConfigSourceCard> {
  bool _busy = false;
  String? _summary;
  String? _jarSummary;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadSummary);
    Future<void>.microtask(_loadJarSummary);
  }

  Future<void> _loadJarSummary() async {
    try {
      final Map<String, Object?> status = await CatVodApi.instance
          .spiderJarStatus();
      final Object? jars = status['jars'];
      final Object? errors = status['errors'];
      final int jarCount = jars is List ? jars.length : 0;
      final int errorCount = errors is Map ? errors.length : 0;
      if (!mounted) return;
      setState(() {
        _jarSummary = jarCount == 0 && errorCount == 0
            ? 'Spider JAR：尚未加载'
            : 'Spider JAR：缓存 $jarCount 个'
                  '${errorCount == 0 ? '' : ' · 最近失败 $errorCount 项'}';
      });
    } on Object {
      if (!mounted) return;
      setState(() => _jarSummary = 'Spider JAR：状态读取不可用（内核尚未就绪）');
    }
  }

  Future<String> _refreshJars() async {
    final Map<String, Object?> result = await CatVodApi.instance
        .refreshSpiderJars();
    final Object? refreshed = result['refreshedSpecs'];
    final int count = refreshed is List ? refreshed.length : 0;
    if (_activeUrl().isNotEmpty) {
      await ref.read(activeSourceProvider.notifier).reloadCurrent();
    }
    await _loadJarSummary();
    return '已刷新 $count 个 Spider JAR 缓存并重新应用当前配置';
  }

  Future<String> _clearJars() async {
    final int removed = await CatVodApi.instance.clearSpiderJarCache();
    await _loadJarSummary();
    return '已清理 $removed 个 Spider JAR 缓存，下次应用配置时重新下载';
  }

  String _activeUrl() {
    final ActiveSource? active = ref.read(activeSourceProvider).value;
    return (active?.url ?? ref.read(subscriptionListProvider).activeUrl ?? '')
        .trim();
  }

  Future<void> _loadSummary() async {
    final String url = _activeUrl();
    if (url.isEmpty) {
      if (mounted) setState(() => _summary = '尚未选择点播源');
      return;
    }
    try {
      final ConfigSourceManager manager = await ref.read(
        configSourceManagerProvider.future,
      );
      final ConfigSourceStatus? status = await manager.statusFor(url);
      if (!mounted) return;
      setState(() {
        _summary = status == null
            ? '尚未完成配置源校验'
            : '${status.ok ? '最近成功' : '最近失败'} · '
                  '${status.stale ? '沿用缓存' : '已验证'}'
                  '${status.lastError.isEmpty ? '' : ' · ${status.lastError}'}';
      });
    } on Object catch (error) {
      if (mounted) setState(() => _summary = '状态读取失败：$error');
    }
  }

  Future<void> _run(Future<String> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _summary = null;
    });
    try {
      final String message = await action();
      if (mounted) setState(() => _summary = message);
    } on Object catch (error) {
      if (mounted) setState(() => _summary = '操作失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _test() async {
    final String url = _activeUrl();
    if (url.isEmpty) return '先选择一个点播源';
    final ConfigSourceManager manager = await ref.read(
      configSourceManagerProvider.future,
    );
    final List<ConfigSourceEntry> entries = await manager.loadSources(
      activeUrl: url,
    );
    final ConfigSourceEntry entry = entries.firstWhere(
      (e) => e.url == url,
      orElse: () => entries.firstWhere(
        (e) => e.role == ConfigSourceRole.primary && e.enabled,
        orElse: () => entries.firstWhere((e) => e.enabled),
      ),
    );
    final ConfigConnectionDiagnostic d = await manager.testSource(entry);
    if (!d.ok) {
      return '连接测试失败[${d.errorStage.isEmpty ? 'unknown' : d.errorStage}] ${d.errorMessage}';
    }
    return '连接测试通过 · HTTP ${d.httpStatus ?? '-'} · ${d.durationMs}ms'
        '${d.configVersion == null ? '' : ' · v${d.configVersion!.substring(0, 8)}'}';
  }

  Future<String> _refresh() async {
    final bool ok = await ref
        .read(activeSourceProvider.notifier)
        .refreshConfigSource();
    if (!ok) {
      await _loadSummary();
      return '刷新未采用新内容，继续使用上次有效配置';
    }
    return '已刷新并应用最新配置';
  }

  Future<String> _rollback() async {
    final bool ok = await ref
        .read(activeSourceProvider.notifier)
        .rollbackConfigSource();
    return ok ? '已回滚到上一有效配置版本' : '没有可用的历史配置版本';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(ExpressiveTokens.cornerXxl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '配置源校验',
            style: AppTextStyle.headline.of(context, emphasized: true),
          ),
          const SizedBox(height: 6),
          Text(
            '连接测试不会覆盖当前配置；刷新按主源→备用源→镜像逐级尝试，'
            '失败时保留上次有效配置。',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: cs.onSurfaceVariant),
          ),
          if (_summary != null) ...[
            const SizedBox(height: 8),
            Text(
              _summary!,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: cs.primary),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ExpressiveButton(
                variant: ExpressiveButtonVariant.tonal,
                size: ExpressiveButtonSize.small,
                label: '连接测试',
                onPressed: _busy ? null : () => _run(_test),
              ),
              ExpressiveButton(
                variant: ExpressiveButtonVariant.tonal,
                size: ExpressiveButtonSize.small,
                label: '刷新配置',
                loading: _busy,
                onPressed: _busy ? null : () => _run(_refresh),
              ),
              ExpressiveButton(
                variant: ExpressiveButtonVariant.text,
                size: ExpressiveButtonSize.small,
                label: '回滚版本',
                onPressed: _busy ? null : () => _run(_rollback),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: cs.outlineVariant),
          const SizedBox(height: 10),
          Text(
            _jarSummary ?? 'Spider JAR：检查中…',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ExpressiveButton(
                variant: ExpressiveButtonVariant.tonal,
                size: ExpressiveButtonSize.small,
                label: '刷新 JAR',
                onPressed: _busy ? null : () => _run(_refreshJars),
              ),
              ExpressiveButton(
                variant: ExpressiveButtonVariant.text,
                size: ExpressiveButtonSize.small,
                label: '清理 JAR 缓存',
                onPressed: _busy ? null : () => _run(_clearJars),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
