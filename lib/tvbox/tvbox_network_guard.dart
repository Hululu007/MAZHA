import 'dart:io';
import 'dart:typed_data';

/// P10-E security gate for HTTP/JS-adjacent site fetching.
///
/// This is intentionally independent from the media ProxySecurity engine
/// (which stays the final authority for playable URLs): config/API/parse/live
/// requests must not become an SSRF side door into loopback, RFC1918,
/// link-local or cloud-metadata addresses. Every redirect hop is checked.
class TvBoxNetworkGuard {
  const TvBoxNetworkGuard({this.allowPrivate = false});

  /// Test-only escape hatch. Production call sites never set this.
  final bool allowPrivate;

  Future<void> check(Uri uri) async {
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw const FormatException('仅支持 http/https 地址');
    }
    if (uri.host.trim().isEmpty) {
      throw const FormatException('地址缺少主机名');
    }
    if (uri.userInfo.isNotEmpty) {
      throw const FormatException('地址不允许携带 userinfo');
    }
    if (allowPrivate) return;
    final String host = uri.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.localhost')) {
      throw const FormatException('安全策略拒绝回环地址');
    }
    final InternetAddress? literal = InternetAddress.tryParse(host);
    if (literal != null) {
      _rejectIfBlocked(literal);
      return;
    }
    final List<InternetAddress> addresses;
    try {
      addresses = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
    } on Object {
      throw const FormatException('域名解析失败或超时');
    }
    if (addresses.isEmpty) {
      throw const FormatException('域名没有解析结果');
    }
    for (final InternetAddress address in addresses) {
      _rejectIfBlocked(address);
    }
  }

  void _rejectIfBlocked(InternetAddress address) {
    if (address.type == InternetAddressType.IPv4) {
      final List<int> b = address.rawAddress;
      if (b.length != 4) throw const FormatException('非法 IPv4 地址');
      final int a0 = b[0], a1 = b[1], a2 = b[2];
      final bool blocked =
          a0 == 0 ||
          a0 == 10 ||
          a0 == 127 ||
          (a0 == 100 && a1 >= 64 && a1 <= 127) ||
          (a0 == 169 && a1 == 254) ||
          (a0 == 172 && a1 >= 16 && a1 <= 31) ||
          (a0 == 192 && a1 == 0 && a2 == 0) ||
          (a0 == 192 && a1 == 0 && a2 == 2) ||
          (a0 == 192 && a1 == 88 && a2 == 99) ||
          (a0 == 192 && a1 == 168) ||
          (a0 == 198 && (a1 == 18 || a1 == 19)) ||
          (a0 == 198 && a1 == 51 && a2 == 100) ||
          (a0 == 203 && a1 == 0 && a2 == 113) ||
          a0 >= 224;
      if (blocked) {
        throw FormatException('安全策略拒绝受限 IPv4 地址 ${address.address}');
      }
      return;
    }
    final List<int> b = address.rawAddress;
    if (b.length != 16) throw const FormatException('非法 IPv6 地址');
    // IPv4-mapped ::ffff:a.b.c.d
    bool zeros0to9 = true;
    for (int i = 0; i < 10; i++) {
      if (b[i] != 0) zeros0to9 = false;
    }
    if (zeros0to9 && b[10] == 0xff && b[11] == 0xff) {
      _rejectIfBlocked(
        InternetAddress.fromRawAddress(Uint8List.fromList(b.sublist(12))),
      );
      return;
    }
    // IPv4-compatible ::a.b.c.d (deprecated but still routable)
    bool zeros0to11 = true;
    for (int i = 0; i < 12; i++) {
      if (b[i] != 0) zeros0to11 = false;
    }
    if (zeros0to11 && (b[12] != 0 || b[13] != 0 || b[14] != 0 || b[15] != 0)) {
      _rejectIfBlocked(
        InternetAddress.fromRawAddress(Uint8List.fromList(b.sublist(12))),
      );
      return;
    }
    final bool loopback =
        zeros0to11 && b[12] == 0 && b[13] == 0 && b[14] == 0 && b[15] == 1;
    final bool unspecified =
        zeros0to11 && b[12] == 0 && b[13] == 0 && b[14] == 0 && b[15] == 0;
    final bool uniqueLocal = (b[0] & 0xfe) == 0xfc;
    final bool linkLocal = b[0] == 0xfe && (b[1] & 0xc0) == 0x80;
    final bool multicast = b[0] == 0xff;
    final bool documentation =
        b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x0d && b[3] == 0xb8;
    final bool teredo =
        b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x00 && b[3] == 0x00;
    final bool nat64 =
        b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b;
    if (loopback ||
        unspecified ||
        uniqueLocal ||
        linkLocal ||
        multicast ||
        documentation ||
        teredo ||
        nat64) {
      throw FormatException('安全策略拒绝受限 IPv6 地址 ${address.address}');
    }
  }
}
