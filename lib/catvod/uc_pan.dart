// P11: UC drive share protocol client.
//
// The protocol was rebuilt from the observed UC mobile API contract:
//   POST /share/sharepage/token             -> stoken
//   GET  /share/sharepage/detail            -> share entries
//   POST /file/download                     -> signed download URL
// Session cookies stay in memory and are never logged.
import 'dart:convert';

import 'package:m3_catvod/catvod/cloud_http.dart';
import 'package:m3_catvod/catvod/pan_cookie.dart';

const String ucPanUa =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

class UcShareRef {
  const UcShareRef({required this.pwdId, this.passcode = ''});

  final String pwdId;
  final String passcode;
}

UcShareRef? parseUcShareLink(String link) {
  final RegExpMatch? hit = RegExp(
    r'(?:https?://)?(?:drive|fast)\.uc\.cn/s/([0-9A-Za-z_-]+)',
    caseSensitive: false,
  ).firstMatch(link);
  if (hit == null) return null;
  final Uri? uri = Uri.tryParse(link);
  final String passcode =
      uri?.queryParameters['pwd'] ??
      uri?.queryParameters['password'] ??
      uri?.queryParameters['passcode'] ??
      '';
  return UcShareRef(pwdId: hit.group(1)!, passcode: passcode.trim());
}

class UcShareInfo {
  const UcShareInfo({
    required this.pwdId,
    required this.passcode,
    required this.stoken,
    this.shareCookie = '',
  });

  final String pwdId;
  final String passcode;
  final String stoken;
  final String shareCookie;
}

class UcPanFile {
  const UcPanFile({
    required this.fid,
    required this.token,
    required this.name,
    required this.isDir,
    required this.size,
  });

  final String fid;
  final String token;
  final String name;
  final bool isDir;
  final int size;
}

class UcDownloadTarget {
  const UcDownloadTarget({required this.url, required this.headers});

  final String url;
  final Map<String, String> headers;
}

class UcPanClient {
  UcPanClient({CloudHttpTransport? transport})
    : _http = transport ?? TvBoxCloudHttpTransport();

  final CloudHttpTransport _http;

  static const String _base = 'https://pc-api.uc.cn/1/clouddrive';

  Map<String, String> _headers({String cookie = '', String referer = ''}) {
    final String clean = sanitizeCookie(cookie);
    return <String, String>{
      'User-Agent': ucPanUa,
      'Accept': 'application/json, text/plain, */*',
      'Referer': referer.isEmpty ? 'https://drive.uc.cn/' : referer,
      'Origin': 'https://drive.uc.cn',
      if (clean.isNotEmpty) 'Cookie': clean,
    };
  }

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$_base$path').replace(
        queryParameters: <String, String>{
          'pr': 'UCBrowser',
          'fr': 'pc',
          ...?query,
        },
      );

  int _intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? -1;
  }

  String _messageOf(Map<String, dynamic> json) =>
      '${json['message'] ?? json['msg'] ?? ''}';

  void _checkCode(int code, String message, {bool passcode = false}) {
    if (code == 0) return;
    final bool auth = code == 401 || code == 31001;
    final bool pass =
        passcode ||
        code == 41004 ||
        code == 41006 ||
        message.contains('提取码') ||
        message.contains('密码') ||
        message.contains('口令');
    throw CloudPanException(
      auth
          ? 'auth_required'
          : pass
          ? 'passcode_required'
          : 'upstream_error',
      message.isEmpty ? 'UC 返回错误码 $code' : message,
      needsAuth: auth,
    );
  }

  Future<UcShareInfo> resolveShare(
    String link, {
    String passcode = '',
    String cookie = '',
  }) async {
    final UcShareRef? ref = parseUcShareLink(link);
    if (ref == null) {
      throw const CloudPanException('invalid_link', '未识别为 UC 网盘分享链接');
    }
    final String code = passcode.trim().isEmpty
        ? ref.passcode
        : passcode.trim();
    String shareCookie = '';
    final CloudHttpResponse response = await _http.send(
      CloudHttpRequest(
        method: 'POST',
        uri: _uri('/share/sharepage/token'),
        headers: <String, String>{
          ..._headers(),
          'Content-Type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'pwd_id': ref.pwdId,
          'passcode': code,
        }),
      ),
    );
    shareCookie = mergeSetCookies(shareCookie, response.setCookies);
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const CloudPanException(
        'auth_required',
        'UC 分享需要登录或授权',
        needsAuth: true,
      );
    }
    final Object? decoded = response.body.trim().isEmpty
        ? null
        : jsonDecode(response.body);
    if (decoded is! Map) {
      throw const CloudPanException('upstream_error', 'UC 分享令牌响应格式异常');
    }
    final Map<String, dynamic> json = decoded.cast<String, dynamic>();
    final int codeValue = _intOf(json['code']);
    final String message = _messageOf(json);
    _checkCode(codeValue, message, passcode: true);
    final Map<String, dynamic> data = json['data'] is Map
        ? (json['data'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final String stoken = '${data['stoken'] ?? ''}'.trim();
    if (stoken.isEmpty) {
      throw const CloudPanException('upstream_error', 'UC 分享未返回访问令牌');
    }
    return UcShareInfo(
      pwdId: ref.pwdId,
      passcode: code,
      stoken: stoken,
      shareCookie: shareCookie,
    );
  }

  Future<List<UcPanFile>> listShare(
    UcShareInfo info, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String cookie = '',
  }) async {
    final String pdir = parentId.trim().isEmpty || parentId == 'root'
        ? '0'
        : parentId.trim();
    final String merged = mergeSetCookies(
      sanitizeCookie(cookie),
      info.shareCookie
          .split(';')
          .map((String e) => e.trim())
          .where((String e) => e.isNotEmpty),
    );
    final CloudHttpResponse response = await _http.send(
      CloudHttpRequest(
        method: 'GET',
        uri: _uri('/share/sharepage/detail', <String, String>{
          'pwd_id': info.pwdId,
          'stoken': info.stoken,
          'pdir_fid': pdir,
          'force': '0',
          '_page': '$page',
          '_size': '$pageSize',
          '_fetch_banner': '0',
          '_fetch_share': '0',
          '_fetch_total': '1',
        }),
        headers: _headers(
          cookie: merged,
          referer: 'https://drive.uc.cn/s/${info.pwdId}',
        ),
      ),
    );
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const CloudPanException(
        'auth_required',
        'UC 分享文件列表需要登录或授权',
        needsAuth: true,
      );
    }
    final Object? decoded = response.body.trim().isEmpty
        ? null
        : jsonDecode(response.body);
    if (decoded is! Map) {
      throw const CloudPanException('upstream_error', 'UC 文件列表响应格式异常');
    }
    final Map<String, dynamic> json = decoded.cast<String, dynamic>();
    final int code = _intOf(json['code']);
    final String message = _messageOf(json);
    _checkCode(code, message);
    final Map<String, dynamic> data = json['data'] is Map
        ? (json['data'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final Object? rawList = data['list'];
    if (rawList is! List) return const <UcPanFile>[];
    final List<UcPanFile> out = <UcPanFile>[];
    for (final Object? raw in rawList) {
      if (raw is! Map) continue;
      final Map<String, dynamic> item = raw.cast<String, dynamic>();
      final String fid = '${item['fid'] ?? ''}'.trim();
      if (fid.isEmpty) continue;
      final String token =
          '${item['share_fid_token'] ?? item['fid_token'] ?? item['token'] ?? ''}'
              .trim();
      final String name = '${item['file_name'] ?? item['fname'] ?? ''}'.trim();
      final bool dir = _isDir(item);
      out.add(
        UcPanFile(
          fid: fid,
          token: token,
          name: name.isEmpty ? '未命名文件' : name,
          isDir: dir,
          size: _intOf(item['size']),
        ),
      );
    }
    return out;
  }

  bool _isDir(Map<String, dynamic> item) {
    final Object? dir = item['dir'];
    if (dir is bool) return dir;
    final int fileType = _intOf(item['file_type']);
    if (fileType == 0 || fileType == 2) return true;
    final String format = '${item['format_type'] ?? ''}'.trim();
    if (fileType == 1 || format.isNotEmpty) return false;
    final Object? size = item['size'];
    if (size is num) return size == 0;
    return true;
  }

  Future<UcDownloadTarget> resolveDownload(
    UcShareInfo info,
    UcPanFile file, {
    String cookie = '',
  }) async {
    String merged = mergeSetCookies(
      sanitizeCookie(cookie),
      info.shareCookie
          .split(';')
          .map((String e) => e.trim())
          .where((String e) => e.isNotEmpty),
    );
    final CloudHttpResponse response = await _http.send(
      CloudHttpRequest(
        method: 'POST',
        uri: _uri('/file/download'),
        headers: <String, String>{
          ..._headers(
            cookie: merged,
            referer: 'https://drive.uc.cn/s/${info.pwdId}',
          ),
          'Content-Type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'fids': <String>[file.fid],
          'fid_token_list': <String>[file.token],
          'pwd_id': info.pwdId,
          'stoken': info.stoken,
        }),
      ),
    );
    merged = mergeSetCookies(merged, response.setCookies);
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const CloudPanException(
        'auth_required',
        'UC 下载地址需要网盘授权',
        needsAuth: true,
      );
    }
    final Object? decoded = response.body.trim().isEmpty
        ? null
        : jsonDecode(response.body);
    if (decoded is! Map) {
      throw const CloudPanException('upstream_error', 'UC 下载地址响应格式异常');
    }
    final Map<String, dynamic> json = decoded.cast<String, dynamic>();
    final int code = _intOf(json['code']);
    final String message = _messageOf(json);
    _checkCode(code, message);
    final Object? data = json['data'];
    String url = '';
    if (data is List && data.isNotEmpty && data.first is Map) {
      url = '${(data.first as Map)['download_url'] ?? ''}'.trim();
    } else if (data is Map) {
      url = '${data['download_url'] ?? ''}'.trim();
    }
    if (url.isEmpty) {
      throw const CloudPanException('upstream_error', 'UC 未返回可播放的下载地址');
    }
    return UcDownloadTarget(
      url: url,
      headers: <String, String>{
        'User-Agent': ucPanUa,
        'Referer': 'https://drive.uc.cn/',
        'Accept': '*/*',
        'Cookie': merged,
      },
    );
  }
}
