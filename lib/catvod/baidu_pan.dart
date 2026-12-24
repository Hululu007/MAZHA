// P11: Baidu Pan share protocol client.
//
// Rebuilt from the observed public share flow:
//   GET  /share/init      -> t
//   POST /share/verify    -> BDCLND
//   GET  /s/<short>       -> shareid / share_uk
//   GET  /share/list      -> entries (unsigned web list or signed mobile list)
// Every request merges Set-Cookie explicitly; no cookie is ever logged.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:m3_catvod/catvod/cloud_http.dart';
import 'package:m3_catvod/catvod/pan_cookie.dart';

const String baiduPanBrowserUa =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
const String baiduPanShareUa =
    'netdisk;12.24.6;WinBox;android-android;12;JSbridge4.4.0;jointBridge;1.1.0';
const String baiduPanDownloadUa = 'netdisk;P2SP;3.0.0;windows;;;';
const String _shareDevice = '73CED981D0F186D12BC18CAE1684FFD5|VSRCQTF6W';
const String _shareSecret = 'ebrcUYiuxaZv2XGu7KIYKxUrqfnOfpDF';
const String _shareVersionSalt = '11.30.2ae5821440fab5e1a61a025f014bd8972';

class BaiduShareRef {
  const BaiduShareRef({required this.short, this.passcode = ''});

  final String short;
  final String passcode;
}

BaiduShareRef? parseBaiduShareLink(String link) {
  final RegExpMatch? hit = RegExp(
    r'(?:https?://)?(?:pan|yun)\.baidu\.com/s/([0-9A-Za-z_-]+)',
    caseSensitive: false,
  ).firstMatch(link);
  if (hit == null) return null;
  final Uri? uri = Uri.tryParse(link);
  final String passcode =
      uri?.queryParameters['pwd'] ??
      uri?.queryParameters['password'] ??
      uri?.queryParameters['passcode'] ??
      '';
  return BaiduShareRef(short: hit.group(1)!, passcode: passcode.trim());
}

String verifySurl(String short) =>
    short.startsWith('1') ? short.substring(1) : short;

String baiduShareRand(String bduss, String uid, String time) {
  String sha1Hex(String value) => sha1.convert(utf8.encode(value)).toString();
  return sha1Hex(
    '${sha1Hex(bduss)}$uid$_shareSecret$time'
    '$_shareDevice$_shareVersionSalt',
  );
}

class BaiduShareInfo {
  const BaiduShareInfo({
    required this.short,
    required this.surl,
    required this.passcode,
    required this.shareId,
    required this.uk,
    required this.sekey,
    required this.shareCookie,
  });

  final String short;
  final String surl;
  final String passcode;
  final String shareId;
  final String uk;
  final String sekey;
  final String shareCookie;
}

class BaiduPanFile {
  const BaiduPanFile({
    required this.fsId,
    required this.name,
    required this.isDir,
    required this.size,
    required this.path,
  });

  final String fsId;
  final String name;
  final bool isDir;
  final int size;
  final String path;
}

class BaiduDownloadTarget {
  const BaiduDownloadTarget({required this.url, required this.headers});

  final String url;
  final Map<String, String> headers;
}

class BaiduPanClient {
  BaiduPanClient({CloudHttpTransport? transport})
    : _http = transport ?? TvBoxCloudHttpTransport();

  final CloudHttpTransport _http;

  static final RegExp _tRe = RegExp(r'"t"\s*:\s*"?(\d{13})');
  static final RegExp _tAltRe = RegExp(r'\bt\s*[:=]\s*"?(\d{13})');
  static final RegExp _shareIdRe = RegExp(r'"shareid"\s*:\s*(\d+)');
  static final RegExp _shareUkRe = RegExp(r'"share_uk"\s*:\s*"?(\d+)');
  static final RegExp _shareUkAltRe = RegExp(r'"uk"\s*:\s*"?(\d+)');

  int? _intOrNull(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    final String raw = '${value ?? ''}'.trim();
    return raw.isEmpty ? null : int.tryParse(raw);
  }

  String _str(Object? value) {
    if (value is String) return value.trim();
    if (value is num || value is bool) return value.toString();
    return '';
  }

  String _cookieValueOf(String cookie, String name) {
    final RegExpMatch? match = RegExp(
      '(?:^|;\\s*)${RegExp.escape(name)}=([^;]*)',
      caseSensitive: false,
    ).firstMatch(cookie);
    return match?.group(1) ?? '';
  }

  String _decodeCookieValue(String value) {
    try {
      return Uri.decodeComponent(value);
    } on Object {
      return value;
    }
  }

  Iterable<String> _cookiePairs(String cookie) => cookie
      .split(';')
      .map((String e) => e.trim())
      .where((String e) => e.isNotEmpty);

  String _mergeAccountAndShare(String accountCookie, String shareCookie) =>
      mergeSetCookies(sanitizeCookie(accountCookie), _cookiePairs(shareCookie));

  String _mergeShareCookie(String shareCookie, List<String> setCookies) =>
      mergeSetCookies(shareCookie, setCookies);

  void _throwStatus(int status, String what) {
    if (status == 401 || status == 403) {
      throw CloudPanException('auth_required', '$what需要登录或授权', needsAuth: true);
    }
    if (status < 200 || status >= 400) {
      throw CloudPanException('upstream_error', '$what失败（HTTP $status）');
    }
  }

  Object? _decodeBody(String body, String what) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on Object {
      throw CloudPanException('upstream_error', '$what响应不是有效 JSON');
    }
  }

  CloudPanException _errnoError(int? errno, String message) {
    final bool auth = errno == -6;
    final bool passcode =
        message.contains('提取码') ||
        message.contains('密码') ||
        message.contains('验证码') ||
        message.contains('口令');
    final String text = message.isNotEmpty
        ? message
        : errno == null
        ? '百度网盘返回异常'
        : '百度网盘返回错误码 $errno';
    return CloudPanException(
      auth
          ? 'auth_required'
          : passcode
          ? 'passcode_required'
          : 'upstream_error',
      text,
      needsAuth: auth,
    );
  }

  Future<BaiduShareInfo> resolveShare(
    String link, {
    String passcode = '',
    String accountCookie = '',
  }) async {
    final BaiduShareRef? ref = parseBaiduShareLink(link);
    if (ref == null) {
      throw const CloudPanException('invalid_link', '未识别为百度网盘分享链接');
    }
    final String pwd = passcode.trim().isEmpty ? ref.passcode : passcode.trim();
    final String surl = verifySurl(ref.short);
    String shareCookie = '';
    final String baseCookie = sanitizeCookie(accountCookie);

    Future<CloudHttpResponse> send({
      required String method,
      required Uri uri,
      Map<String, String> headers = const <String, String>{},
      String? body,
    }) async {
      final String cookie = _mergeAccountAndShare(baseCookie, shareCookie);
      final CloudHttpResponse response = await _http.send(
        CloudHttpRequest(
          method: method,
          uri: uri,
          headers: <String, String>{
            'User-Agent': baiduPanBrowserUa,
            'Accept': 'application/json, text/plain, */*',
            'Referer': 'https://pan.baidu.com/',
            ...headers,
            if (cookie.isNotEmpty) 'Cookie': cookie,
          },
          body: body,
        ),
      );
      shareCookie = _mergeShareCookie(shareCookie, response.setCookies);
      return response;
    }

    if (pwd.isNotEmpty) {
      final Uri initUri = Uri.parse('https://pan.baidu.com/share/init')
          .replace(queryParameters: <String, String>{'surl': surl});
      final CloudHttpResponse init = await send(
        method: 'GET',
        uri: initUri,
        headers: <String, String>{
          'Accept': 'text/html,application/xhtml+xml,*/*',
          'Referer': 'https://pan.baidu.com/',
        },
      );
      _throwStatus(init.statusCode, '百度分享页');
      String t = _tRe.firstMatch(init.body)?.group(1) ?? '';
      if (t.isEmpty) {
        t = _tAltRe.firstMatch(init.body)?.group(1) ?? '';
      }
      if (t.isEmpty) {
        throw const CloudPanException(
          'upstream_error',
          '分享页打不开（取不到 t，分享可能已失效）',
        );
      }
      final Uri verifyUri = Uri.parse('https://pan.baidu.com/share/verify')
          .replace(
            queryParameters: <String, String>{
              'surl': surl,
              't': t,
              'channel': 'chunlei',
              'web': '1',
              'app_id': '250528',
              'bdstoken': 'null',
              'logid': '',
              'clienttype': '0',
            },
          );
      final CloudHttpResponse verify = await send(
        method: 'POST',
        uri: verifyUri,
        headers: <String, String>{
          'Content-Type': 'application/x-www-form-urlencoded',
          'Referer': initUri.toString(),
        },
        body: 'pwd=${Uri.encodeComponent(pwd)}&vcode=&vcode_str=',
      );
      _throwStatus(verify.statusCode, '百度提取码验证');
      final Object? decoded = _decodeBody(verify.body, '百度提取码验证');
      if (decoded is! Map) {
        throw const CloudPanException('upstream_error', '提取码验证响应格式异常');
      }
      final Map<String, dynamic> json = decoded.cast<String, dynamic>();
      final int? errno = _intOrNull(json['errno']);
      final String message = _str(
        json['errmsg'] ?? json['msg'] ?? json['error'],
      );
      if (errno != 0) {
        throw _errnoError(errno, message);
      }
    }

    if (pwd.isNotEmpty && _cookieValueOf(shareCookie, 'BDCLND').isEmpty) {
      throw const CloudPanException(
        'upstream_error',
        '提取码已通过但未拿到分享会话（BDCLND 缺失）',
      );
    }

    final CloudHttpResponse page = await send(
      method: 'GET',
      uri: Uri.parse('https://pan.baidu.com/s/${ref.short}'),
      headers: <String, String>{
        'Accept': 'text/html,application/xhtml+xml,*/*',
      },
    );
    _throwStatus(page.statusCode, '百度分享页');
    final String shareid = _shareIdRe.firstMatch(page.body)?.group(1) ?? '';
    final String uk =
        _shareUkRe.firstMatch(page.body)?.group(1) ??
        _shareUkAltRe.firstMatch(page.body)?.group(1) ??
        '';
    if (shareid.isEmpty || uk.isEmpty) {
      throw const CloudPanException('upstream_error', '分享页信息不完整，请检查提取码或分享是否有效');
    }
    final String sekey = _decodeCookieValue(
      _cookieValueOf(shareCookie, 'BDCLND'),
    );
    return BaiduShareInfo(
      short: ref.short,
      surl: surl,
      passcode: pwd,
      shareId: shareid,
      uk: uk,
      sekey: sekey,
      shareCookie: shareCookie,
    );
  }

  Future<List<BaiduPanFile>> listShare(
    BaiduShareInfo info, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 100,
    String accountCookie = '',
  }) async {
    final bool root =
        parentId.trim().isEmpty || parentId == 'root' || parentId == '0';
    final Uri uri = Uri.https('pan.baidu.com', '/share/list', <String, String>{
      'shareid': info.shareId,
      'uk': info.uk,
      'web': '1',
      'app_id': '250528',
      'channel': 'chunlei',
      'clienttype': '0',
      'page': '$page',
      'num': '$pageSize',
      'order': 'name',
      'desc': '0',
      if (root) 'root': '1' else 'dir': parentId,
    });
    final String cookie = _mergeAccountAndShare(
      accountCookie,
      info.shareCookie,
    );
    final CloudHttpResponse response = await _http.send(
      CloudHttpRequest(
        method: 'GET',
        uri: uri,
        headers: <String, String>{
          'User-Agent': baiduPanBrowserUa,
          'Accept': 'application/json, text/plain, */*',
          'Referer': 'https://pan.baidu.com/s/${info.short}',
          if (cookie.isNotEmpty) 'Cookie': cookie,
        },
      ),
    );
    _throwStatus(response.statusCode, '百度分享文件列表');
    final Object? decoded = _decodeBody(response.body, '百度分享文件列表');
    if (decoded is! Map) {
      throw const CloudPanException('upstream_error', '百度分享文件列表响应格式异常');
    }
    final Map<String, dynamic> json = decoded.cast<String, dynamic>();
    final int? errno = _intOrNull(json['errno']);
    final String message = _str(json['errmsg'] ?? json['msg'] ?? json['error']);
    if (errno != null && errno != 0) {
      throw _errnoError(errno, message);
    }
    final Object? rawList = json['list'];
    if (rawList is! List) return const <BaiduPanFile>[];
    final List<BaiduPanFile> out = <BaiduPanFile>[];
    for (final Object? raw in rawList) {
      if (raw is! Map) continue;
      final Map<String, dynamic> item = raw.cast<String, dynamic>();
      final String fsId = _str(item['fs_id']);
      if (fsId.isEmpty) continue;
      final bool isDir = _intOrNull(item['isdir']) == 1;
      final String path = _str(item['path']);
      final String name = _str(item['server_filename']);
      out.add(
        BaiduPanFile(
          fsId: fsId,
          name: name.isEmpty ? '未命名文件' : name,
          isDir: isDir,
          size: _intOrNull(item['size']) ?? 0,
          path: path,
        ),
      );
    }
    return out;
  }

  Future<BaiduDownloadTarget> resolveDownload(
    BaiduShareInfo info,
    BaiduPanFile file, {
    required String accountCookie,
  }) async {
    if (file.isDir) {
      throw const CloudPanException('upstream_error', '目录没有可播放的下载地址');
    }
    if (info.shareId.isEmpty ||
        info.uk.isEmpty ||
        file.fsId.isEmpty ||
        info.sekey.isEmpty) {
      throw const CloudPanException('upstream_error', '分享会话信息不完整，请重新打开分享');
    }
    final String baseCookie = sanitizeCookie(accountCookie);
    final String bduss = _cookieValueOf(baseCookie, 'BDUSS');
    if (bduss.isEmpty) {
      throw const CloudPanException(
        'auth_required',
        '百度网盘取直链需要登录，请先在「网盘账号」完成百度登录',
        needsAuth: true,
      );
    }
    String cookie = _mergeAccountAndShare(baseCookie, info.shareCookie);
    if (_cookieValueOf(cookie, 'BDCLND').isEmpty) {
      cookie = mergeSetCookies(cookie, <String>[
        'BDCLND=${Uri.encodeComponent(info.sekey)}',
      ]);
    }

    final CloudHttpResponse user = await _http.send(
      CloudHttpRequest(
        method: 'GET',
        uri: Uri.parse(
          'https://mbd.baidu.com/userx/v1/info/get'
          '?appname=baiduboxapp&fields=%5B%22bg_image%22,%22member%22,'
          '%22uid%22,%22avatar%22,%22avatar_member%22%5D&lang=zh-cn',
        ),
        headers: <String, String>{
          'User-Agent': baiduPanShareUa,
          'Accept': 'application/json, text/plain, */*',
          'Cookie': cookie,
        },
      ),
    );
    _throwStatus(user.statusCode, '百度账号信息');
    final Object? decodedUser = _decodeBody(user.body, '百度账号信息');
    if (decodedUser is! Map) {
      throw const CloudPanException('upstream_error', '百度账号信息响应格式异常');
    }
    final Map<String, dynamic> userJson = decodedUser.cast<String, dynamic>();
    final int? userErrno = _intOrNull(userJson['errno']);
    if (userErrno != null && userErrno != 0) {
      throw _errnoError(userErrno, '');
    }
    final Object? data = userJson['data'];
    final Object? fields = data is Map ? data['fields'] : null;
    final String uid = fields is Map ? _str(fields['uid']) : '';
    if (uid.isEmpty) {
      throw const CloudPanException(
        'auth_required',
        '未能取到百度账号 uid，登录态可能失效',
        needsAuth: true,
      );
    }

    final List<({String shareId, String uk})> orders =
        <({String shareId, String uk})>[
          (shareId: info.shareId, uk: info.uk),
          if (info.shareId != info.uk) (shareId: info.uk, uk: info.shareId),
        ];
    String lastError = '分享接口未返回有效下载地址';
    for (final ({String shareId, String uk}) order in orders) {
      final String time = DateTime.now().millisecondsSinceEpoch.toString();
      final Uri uri = Uri.https(
        'pan.baidu.com',
        '/share/list',
        <String, String>{
          'shareid': order.shareId,
          'uk': order.uk,
          'fid': file.fsId,
          'sekey': info.sekey,
          'origin': 'dlna',
          'devuid': _shareDevice,
          'clienttype': '1',
          'channel': 'android_12_zhao_bd-netdisk_1024266h',
          'version': '11.30.2',
          'time': time,
          'rand': baiduShareRand(bduss, uid, time),
        },
      );
      final CloudHttpResponse response = await _http.send(
        CloudHttpRequest(
          method: 'GET',
          uri: uri,
          headers: <String, String>{
            'User-Agent': baiduPanShareUa,
            'Accept': 'application/json, text/plain, */*',
            'Referer': 'https://pan.baidu.com/s/${info.short}',
            'Cookie': cookie,
          },
        ),
      );
      _throwStatus(response.statusCode, '百度签名取链');
      final Object? decoded = _decodeBody(response.body, '百度签名取链');
      if (decoded is! Map) {
        throw const CloudPanException('upstream_error', '百度签名取链响应格式异常');
      }
      final Map<String, dynamic> json = decoded.cast<String, dynamic>();
      final int? errno = _intOrNull(json['errno']);
      if (errno == -7 || errno == 105) {
        final CloudPanException error = _errnoError(errno, '分享参数异常');
        lastError = error.message;
        continue;
      }
      if (errno != null && errno != 0) {
        throw _errnoError(errno, '');
      }
      final Object? rawList = json['list'];
      if (rawList is! List) {
        lastError = '分享接口未返回文件列表';
        continue;
      }
      for (final Object? raw in rawList) {
        if (raw is! Map) continue;
        final Map<String, dynamic> item = raw.cast<String, dynamic>();
        if (_str(item['fs_id']) != file.fsId ||
            _intOrNull(item['isdir']) == 1) {
          continue;
        }
        final String dlink = _str(item['dlink']);
        if (dlink.startsWith('http://') || dlink.startsWith('https://')) {
          return BaiduDownloadTarget(
            url: dlink,
            headers: <String, String>{
              'Cookie': cookie,
              'User-Agent': baiduPanDownloadUa,
              'Referer': 'https://pan.baidu.com/',
              'Accept': '*/*',
            },
          );
        }
      }
      lastError = '分享接口未定位到所选文件';
    }
    throw CloudPanException('upstream_error', lastError);
  }
}
