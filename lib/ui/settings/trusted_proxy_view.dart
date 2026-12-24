// P10-F F6：Fake-IP 可信代理配置页。
//
// 默认关闭。页面只接受“精确 host + 窄 fake-IP CIDR”规则与本地/私网代理端点，
// 保存前由 TrustedProxyPolicy.validate() 统一校验；关闭会删除持久化配置并立即
// 恢复 TvBoxNetworkGuard 的严格拦截。
import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/tvbox/trusted_proxy_policy.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_feedback.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';

class TrustedProxyView extends StatefulWidget {
  const TrustedProxyView({super.key, this.store, this.onChanged});

  final TrustedProxyPolicyStore? store;
  final ValueChanged<TrustedProxyPolicy>? onChanged;

  @override
  State<TrustedProxyView> createState() => _TrustedProxyViewState();
}

class _TrustedProxyViewState extends State<TrustedProxyView> {
  late final TrustedProxyPolicyStore _store;
  final TextEditingController _hostCtrl = TextEditingController(
    text: '127.0.0.1',
  );
  final TextEditingController _portCtrl = TextEditingController(text: '7890');

  bool _enabled = false;
  List<TrustedProxyRule> _rules = <TrustedProxyRule>[];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? TrustedProxyPolicyStore();
    _load();
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final TrustedProxyPolicy policy = await _store.load();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _enabled = policy.enabled;
      _hostCtrl.text = policy.proxyHost;
      _portCtrl.text = '${policy.proxyPort}';
      _rules = List<TrustedProxyRule>.of(policy.rules);
    });
  }

  Future<void> _addRule() async {
    final TrustedProxyRule? rule = await showDialog<TrustedProxyRule>(
      context: context,
      builder: (BuildContext dialogContext) => const _AddRuleDialog(),
    );
    if (rule != null && mounted) {
      setState(() {
        _rules = <TrustedProxyRule>[..._rules, rule];
        _error = null;
      });
    }
  }

  Future<void> _save() async {
    final TrustedProxyPolicy policy = TrustedProxyPolicy(
      enabled: _enabled,
      proxyHost: _hostCtrl.text.trim(),
      proxyPort: int.tryParse(_portCtrl.text.trim()) ?? -1,
      rules: _rules,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _store.save(policy);
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onChanged?.call(policy);
      ExpressiveFeedback.success(context, '可信代理配置已保存并立即生效');
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _disable() async {
    await _store.disable();
    if (!mounted) return;
    setState(() {
      _enabled = false;
      _rules = <TrustedProxyRule>[];
      _error = null;
    });
    widget.onChanged?.call(TrustedProxyPolicy.disabled);
    ExpressiveFeedback.success(context, '可信代理已关闭，严格网络校验已恢复');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('可信代理（Fake-IP）')),
      body: _loading
          ? const ExpressivePageLoading()
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: <Widget>[
                Text(
                  '默认关闭。仅当 Clash 等本地代理把指定域名解析到 198.18.0.0/15 内的窄网段时，'
                  '才为这些精确域名放行并强制经过经验证的代理端点；其他地址继续按原 SSRF 规则拦截。',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  value: _enabled,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用可信代理'),
                  subtitle: Text(_enabled ? '已启用' : '默认关闭'),
                  onChanged: _saving
                      ? null
                      : (bool value) => setState(() => _enabled = value),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _hostCtrl,
                        decoration: const InputDecoration(
                          labelText: '代理 IP（回环/私网）',
                          hintText: '127.0.0.1',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 112,
                      child: TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '端口',
                          hintText: '7890',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '域名 / CIDR 规则',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    ExpressiveButton(
                      label: '添加规则',
                      variant: ExpressiveButtonVariant.tonal,
                      size: ExpressiveButtonSize.small,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      onPressed: _saving ? null : _addRule,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_rules.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('尚未添加规则'),
                  ),
                for (int index = 0; index < _rules.length; index++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_rules[index].host),
                    subtitle: Text(_rules[index].cidrs.join(', ')),
                    trailing: IconButton(
                      tooltip: '删除规则',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                              final List<TrustedProxyRule> next =
                                  List<TrustedProxyRule>.of(_rules)
                                    ..removeAt(index);
                              _rules = next;
                            }),
                    ),
                  ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                ExpressiveButton(
                  label: _saving ? '保存中…' : '保存并应用',
                  expand: true,
                  onPressed: _saving ? null : _save,
                ),
                const SizedBox(height: 10),
                ExpressiveButton(
                  label: '关闭并清除配置',
                  variant: ExpressiveButtonVariant.outlined,
                  expand: true,
                  onPressed: _saving ? null : _disable,
                ),
              ],
            ),
    );
  }
}

class _AddRuleDialog extends StatefulWidget {
  const _AddRuleDialog();

  @override
  State<_AddRuleDialog> createState() => _AddRuleDialogState();
}

class _AddRuleDialogState extends State<_AddRuleDialog> {
  final TextEditingController _host = TextEditingController();
  final TextEditingController _cidrs = TextEditingController();

  @override
  void dispose() {
    _host.dispose();
    _cidrs.dispose();
    super.dispose();
  }

  void _submit() {
    final TrustedProxyRule rule = TrustedProxyRule(
      host: _host.text.trim().toLowerCase(),
      cidrs: _cidrs.text
          .split(',')
          .map((String value) => value.trim())
          .where((String value) => value.isNotEmpty)
          .toList(),
    );
    Navigator.pop(context, rule);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加域名规则'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _host,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '精确域名',
                hintText: 'raw.githubusercontent.com',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _cidrs,
              decoration: const InputDecoration(
                labelText: 'Fake-IP CIDR（逗号分隔）',
                hintText: '198.18.0.6/24',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        ExpressiveButton(
          variant: ExpressiveButtonVariant.text,
          size: ExpressiveButtonSize.small,
          label: '取消',
          onPressed: () => Navigator.pop(context),
        ),
        ExpressiveButton(
          variant: ExpressiveButtonVariant.filled,
          size: ExpressiveButtonSize.small,
          label: '添加',
          onPressed: _submit,
        ),
      ],
    );
  }
}
