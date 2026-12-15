import 'dart:convert';

/// 用户输入/粘贴的一段文字与现有点播源的关系（R3：地址匹配结果四态）。
///
/// 判定只使用 MAZHA 已有的真实数据：订阅源 URL 列表、单文件站源 URL，
/// 以及 `looksLikeConfigUrl` 同一套「像配置」的口径；不做任何相似度猜测。
enum VodLinkMatchKind { existing, addable, invalid, unrecognized }

class VodLinkMatch {
  const VodLinkMatch({
    required this.kind,
    required this.title,
    required this.message,
    this.actionLabel = '',
    this.normalized = '',
  });

  final VodLinkMatchKind kind;
  final String title;
  final String message;
  final String actionLabel;
  final String normalized;

  bool get canAdd => kind == VodLinkMatchKind.addable;
  bool get canManage => kind == VodLinkMatchKind.existing;
}

final RegExp _hostLike = RegExp(
  r'^(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}(?:[/?#]\S*)?$',
);

/// 当输入看起来像一个地址/配置（而不是片名关键词）时返回 true。
///
/// 命中条件：`{` 开头的 JSON 配置、带 `://` 的地址、`www.` 开头，
/// 或者「像域名」但没有协议前缀的文本（交给 [matchVodLink] 判成无法识别）。
bool looksLikeVodLinkInput(String raw) {
  final text = raw.trim();
  if (text.isEmpty) {
    return false;
  }
  if (text.startsWith('{')) {
    return true;
  }
  if (text.contains('://')) {
    return true;
  }
  final lower = text.toLowerCase();
  if (lower.startsWith('www.')) {
    return true;
  }
  return _hostLike.hasMatch(text);
}

/// 把输入分类成四种真实匹配结果：
/// - existing：已有的订阅源 / 单文件站源（URL 精确相等）
/// - addable：可添加的 http(s) 地址或合法 TVBox 配置 JSON
/// - invalid：格式不合法的地址 / 不是对象的 JSON / 非 http(s) 协议
/// - unrecognized：看起来像地址但缺少协议，既不是配置也不是片名搜索
VodLinkMatch matchVodLink(
  String raw, {
  required Iterable<String> existingUrls,
}) {
  final text = raw.trim();
  if (text.isEmpty) {
    return const VodLinkMatch(
      kind: VodLinkMatchKind.unrecognized,
      title: '无法识别的地址',
      message: '还没有输入内容',
    );
  }
  final known = <String>{
    for (final url in existingUrls)
      if (url.trim().isNotEmpty) url.trim(),
  };
  if (text.startsWith('{')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        return const VodLinkMatch(
          kind: VodLinkMatchKind.addable,
          title: '可添加点播源',
          message: '识别为 TVBox 配置 JSON，添加后会解析站点',
          actionLabel: '添加',
          normalized: 'json',
        );
      }
      return const VodLinkMatch(
        kind: VodLinkMatchKind.invalid,
        title: '无效地址',
        message: 'JSON 不是 TVBox 配置对象',
      );
    } on FormatException {
      return const VodLinkMatch(
        kind: VodLinkMatchKind.invalid,
        title: '无效地址',
        message: '这段内容不是有效的 JSON',
      );
    }
  }
  final lower = text.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) {
      return VodLinkMatch(
        kind: VodLinkMatchKind.invalid,
        title: '无效地址',
        message: '地址格式不正确：缺少主机名',
        normalized: text,
      );
    }
    if (known.contains(text)) {
      return VodLinkMatch(
        kind: VodLinkMatchKind.existing,
        title: '已有点播源',
        message: '这个地址已经在订阅源或单文件站源里',
        actionLabel: '管理',
        normalized: text,
      );
    }
    return VodLinkMatch(
      kind: VodLinkMatchKind.addable,
      title: '可添加点播源',
      message: '来自 ${uri.host} 的订阅地址，添加后解析站点',
      actionLabel: '添加',
      normalized: text,
    );
  }
  if (text.contains('://')) {
    return const VodLinkMatch(
      kind: VodLinkMatchKind.invalid,
      title: '无效地址',
      message: '只支持 http:// 或 https:// 地址',
    );
  }
  if (_hostLike.hasMatch(text) || lower.startsWith('www.')) {
    return VodLinkMatch(
      kind: VodLinkMatchKind.unrecognized,
      title: '无法识别的地址',
      message: '缺少 http:// 或 https:// 前缀',
      normalized: text,
    );
  }
  return const VodLinkMatch(
    kind: VodLinkMatchKind.unrecognized,
    title: '无法识别的地址',
    message: '既不是订阅地址，也不是片名搜索',
  );
}
