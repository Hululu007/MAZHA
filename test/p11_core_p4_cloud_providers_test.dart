import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/baidu_pan.dart';
import 'package:m3_catvod/catvod/baidu_session.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/cloud_drive_provider.dart';
import 'package:m3_catvod/catvod/cloud_http.dart';
import 'package:m3_catvod/catvod/kernel_route.dart';
import 'package:m3_catvod/catvod/secure_store.dart';
import 'package:m3_catvod/catvod/uc_pan.dart';
import 'package:m3_catvod/catvod/uc_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    BaiduCredential.resetForTest();
    UcCredential.resetForTest();
  });

  tearDown(() {
    BaiduCredential.resetForTest();
    UcCredential.resetForTest();
  });

  group('UC 协议客户端', () {
    test('解析分享链接，提取 pwd_id 与查询提取码', () {
      final UcShareRef? ref = parseUcShareLink(
        'https://drive.uc.cn/s/share01?pwd=abcd',
      );
      expect(ref, isNotNull);
      expect(ref!.pwdId, 'share01');
      expect(ref.passcode, 'abcd');
      expect(parseUcShareLink('https://example.test/s/x'), isNull);
    });

    test(
      'resolveShare → listShare → resolveDownload 合并 Cookie 并透传提取码',
      () async {
        final _FakeHttp http = _FakeHttp((CloudHttpRequest request) async {
          final String path = request.uri.path;
          if (path.endsWith('/share/sharepage/token')) {
            expect(request.method, 'POST');
            final Map<String, dynamic> body =
                jsonDecode(request.body ?? '{}') as Map<String, dynamic>;
            expect(body['pwd_id'], 'share01');
            expect(body['passcode'], 'abcd');
            expect(request.headers['Cookie'], isNull);
            return CloudHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'code': 0,
                'data': <String, Object?>{'stoken': 'st-1'},
              }),
              setCookies: const <String>['__pugs=guest; Path=/'],
            );
          }
          if (path.endsWith('/share/sharepage/detail')) {
            expect(request.method, 'GET');
            expect(request.uri.queryParameters['pwd_id'], 'share01');
            expect(request.uri.queryParameters['stoken'], 'st-1');
            expect(request.uri.queryParameters['pdir_fid'], '0');
            expect(request.uri.queryParameters['_page'], '1');
            expect(request.uri.queryParameters['_size'], '50');
            expect(request.headers['Cookie'], contains('__puus=account'));
            expect(request.headers['Cookie'], contains('__pugs=guest'));
            return CloudHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'code': 0,
                'data': <String, Object?>{
                  'list': <Map<String, Object?>>[
                    <String, Object?>{
                      'fid': 'd1',
                      'file_name': 'folder',
                      'dir': true,
                    },
                    <String, Object?>{
                      'fid': 'f1',
                      'share_fid_token': 'tf-1',
                      'file_name': 'ep1.mp4',
                      'size': 123,
                    },
                  ],
                },
              }),
            );
          }
          if (path.endsWith('/file/download')) {
            expect(request.method, 'POST');
            final Map<String, dynamic> body =
                jsonDecode(request.body ?? '{}') as Map<String, dynamic>;
            expect(body['fids'], <String>['f1']);
            expect(body['fid_token_list'], <String>['tf-1']);
            expect(body['pwd_id'], 'share01');
            expect(body['stoken'], 'st-1');
            return CloudHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'code': 0,
                'data': <Map<String, Object?>>[
                  <String, Object?>{
                    'download_url': 'https://dl.uc.example.test/ep1.mp4',
                  },
                ],
              }),
              setCookies: const <String>['__pus=fresh; Path=/'],
            );
          }
          fail('unexpected UC path $path');
        });
        final UcPanClient client = UcPanClient(transport: http);
        final UcShareInfo info = await client.resolveShare(
          'https://drive.uc.cn/s/share01?pwd=abcd',
        );
        expect(info.stoken, 'st-1');
        expect(info.shareCookie, contains('__pugs=guest'));

        final List<UcPanFile> files = await client.listShare(
          info,
          cookie: '__puus=account',
        );
        expect(files, hasLength(2));
        expect(files.first.isDir, isTrue);
        expect(files.last.fid, 'f1');
        expect(files.last.token, 'tf-1');
        expect(files.last.isDir, isFalse);

        final UcDownloadTarget target = await client.resolveDownload(
          info,
          files.last,
          cookie: '__puus=account',
        );
        expect(target.url, 'https://dl.uc.example.test/ep1.mp4');
        expect(target.headers['Cookie'], contains('__puus=account'));
        expect(target.headers['Cookie'], contains('__pugs=guest'));
        expect(target.headers['Cookie'], contains('__pus=fresh'));
      },
    );

    test('UC HTTP 401 与提取码错误被映射为稳定错误码', () async {
      final UcPanClient unauth = UcPanClient(
        transport: _FakeHttp(
          (_) async => const CloudHttpResponse(statusCode: 401, body: '{}'),
        ),
      );
      await expectLater(
        unauth.resolveShare('https://drive.uc.cn/s/share01'),
        throwsA(
          isA<CloudPanException>()
              .having((e) => e.code, 'code', 'auth_required')
              .having((e) => e.needsAuth, 'needsAuth', isTrue),
        ),
      );

      final UcPanClient badPasscode = UcPanClient(
        transport: _FakeHttp(
          (_) async => CloudHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'code': 41004,
              'message': '提取码错误',
            }),
          ),
        ),
      );
      await expectLater(
        badPasscode.resolveShare('https://drive.uc.cn/s/share01?pwd=bad'),
        throwsA(
          isA<CloudPanException>().having(
            (e) => e.code,
            'code',
            'passcode_required',
          ),
        ),
      );
      expect(() => parseUcShareLink('not-a-uc-link'), returnsNormally);
    });
  });

  group('百度网盘协议客户端', () {
    test('解析短链、去掉 surl 前导 1，并生成稳定 rand', () {
      final BaiduShareRef? ref = parseBaiduShareLink(
        'https://pan.baidu.com/s/1AbCdEf?pwd=xy12',
      );
      expect(ref, isNotNull);
      expect(ref!.short, '1AbCdEf');
      expect(ref.passcode, 'xy12');
      expect(verifySurl(ref.short), 'AbCdEf');
      expect(verifySurl('AbCdEf'), 'AbCdEf');

      final String rand = baiduShareRand('BDUSS=abc', '42', '1700000000000');
      expect(rand, hasLength(40));
      expect(
        rand,
        sha1
            .convert(
              utf8.encode(
                '${sha1.convert(utf8.encode('BDUSS=abc'))}42'
                'ebrcUYiuxaZv2XGu7KIYKxUrqfnOfpDF'
                '1700000000000'
                '73CED981D0F186D12BC18CAE1684FFD5|VSRCQTF6W'
                '11.30.2ae5821440fab5e1a61a025f014bd8972',
              ),
            )
            .toString(),
      );
    });

    test('resolveShare 走 init → verify → 分享页，并解析 sekey', () async {
      final _FakeHttp http = _FakeHttp((CloudHttpRequest request) async {
        final String path = request.uri.path;
        if (path == '/share/init') {
          expect(request.uri.queryParameters['surl'], 'AbCdEf');
          return const CloudHttpResponse(
            statusCode: 200,
            body: '<script>yunData = {"t":"1700000000000"};</script>',
          );
        }
        if (path == '/share/verify') {
          expect(request.method, 'POST');
          expect(request.uri.queryParameters['surl'], 'AbCdEf');
          expect(request.uri.queryParameters['t'], '1700000000000');
          expect(request.body, 'pwd=xy12&vcode=&vcode_str=');
          return CloudHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{'errno': 0}),
            setCookies: const <String>['BDCLND=abc%3Ddef; Path=/'],
          );
        }
        if (path == '/s/1AbCdEf') {
          return const CloudHttpResponse(
            statusCode: 200,
            body: 'window.yunData = {"shareid":123456,"share_uk":"7890"};',
          );
        }
        fail('unexpected Baidu path $path');
      });
      final BaiduPanClient client = BaiduPanClient(transport: http);
      final BaiduShareInfo info = await client.resolveShare(
        'https://pan.baidu.com/s/1AbCdEf?pwd=xy12',
      );
      expect(info.shareId, '123456');
      expect(info.uk, '7890');
      expect(info.sekey, 'abc=def');
      expect(info.shareCookie, contains('BDCLND=abc%3Ddef'));
    });

    test('listShare 读取 root 列表并把 Cookie 合并', () async {
      final _FakeHttp http = _FakeHttp((CloudHttpRequest request) async {
        expect(request.uri.path, '/share/list');
        expect(request.uri.queryParameters['shareid'], '123456');
        expect(request.uri.queryParameters['uk'], '7890');
        expect(request.uri.queryParameters['root'], '1');
        expect(request.headers['Cookie'], contains('BDUSS=bduss'));
        expect(request.headers['Cookie'], contains('BDCLND=abc%3Ddef'));
        return CloudHttpResponse(
          statusCode: 200,
          body: jsonEncode(<String, Object?>{
            'errno': 0,
            'list': <Map<String, Object?>>[
              <String, Object?>{
                'fs_id': 111,
                'server_filename': 'ep1.mp4',
                'isdir': 0,
                'size': 123,
                'path': '/ep1.mp4',
              },
              <String, Object?>{
                'fs_id': 222,
                'server_filename': 'sub',
                'isdir': 1,
                'path': '/sub',
              },
            ],
          }),
        );
      });
      final BaiduPanClient client = BaiduPanClient(transport: http);
      const BaiduShareInfo info = BaiduShareInfo(
        short: '1AbCdEf',
        surl: 'AbCdEf',
        passcode: 'xy12',
        shareId: '123456',
        uk: '7890',
        sekey: 'abc=def',
        shareCookie: 'BDCLND=abc%3Ddef',
      );
      final List<BaiduPanFile> files = await client.listShare(
        info,
        accountCookie: 'BDUSS=bduss',
      );
      expect(files, hasLength(2));
      expect(files.first.fsId, '111');
      expect(files.first.isDir, isFalse);
      expect(files.last.isDir, isTrue);
    });

    test('签名取链在 -7/105 时交换 shareId/uk 重试，并带下载 UA 与 Cookie', () async {
      int signedCalls = 0;
      final _FakeHttp http = _FakeHttp((CloudHttpRequest request) async {
        if (request.uri.host == 'mbd.baidu.com') {
          expect(request.headers['Cookie'], contains('BDUSS=bduss'));
          return CloudHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'errno': 0,
              'data': <String, Object?>{
                'fields': <String, Object?>{'uid': '42'},
              },
            }),
          );
        }
        expect(request.uri.path, '/share/list');
        signedCalls++;
        expect(request.uri.queryParameters['fid'], '111');
        expect(request.uri.queryParameters['sekey'], 'abc=def');
        expect(request.uri.queryParameters['rand'], hasLength(40));
        if (signedCalls == 1) {
          expect(request.uri.queryParameters['shareid'], '123456');
          expect(request.uri.queryParameters['uk'], '7890');
          return CloudHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{'errno': -7}),
          );
        }
        expect(request.uri.queryParameters['shareid'], '7890');
        expect(request.uri.queryParameters['uk'], '123456');
        return CloudHttpResponse(
          statusCode: 200,
          body: jsonEncode(<String, Object?>{
            'errno': 0,
            'list': <Map<String, Object?>>[
              <String, Object?>{
                'fs_id': 111,
                'isdir': 0,
                'dlink': 'https://d.pcs.baidu.com/file/abc',
              },
            ],
          }),
        );
      });
      final BaiduPanClient client = BaiduPanClient(transport: http);
      const BaiduShareInfo info = BaiduShareInfo(
        short: '1AbCdEf',
        surl: 'AbCdEf',
        passcode: 'xy12',
        shareId: '123456',
        uk: '7890',
        sekey: 'abc=def',
        shareCookie: 'BDCLND=abc%3Ddef',
      );
      const BaiduPanFile file = BaiduPanFile(
        fsId: '111',
        name: 'ep1.mp4',
        isDir: false,
        size: 123,
        path: '/ep1.mp4',
      );
      final BaiduDownloadTarget target = await client.resolveDownload(
        info,
        file,
        accountCookie: 'BDUSS=bduss',
      );
      expect(target.url, 'https://d.pcs.baidu.com/file/abc');
      expect(target.headers['User-Agent'], baiduPanDownloadUa);
      expect(target.headers['Cookie'], contains('BDUSS=bduss'));
      expect(target.headers['Cookie'], contains('BDCLND=abc%3Ddef'));
      expect(signedCalls, 2);
    });

    test('无 BDUSS 时取链在发请求前进入授权错误', () async {
      final _FakeHttp http = _FakeHttp(
        (_) async => fail('no request should be sent'),
      );
      final BaiduPanClient client = BaiduPanClient(transport: http);
      const BaiduShareInfo info = BaiduShareInfo(
        short: '1AbCdEf',
        surl: 'AbCdEf',
        passcode: '',
        shareId: '123456',
        uk: '7890',
        sekey: 'abc=def',
        shareCookie: 'BDCLND=abc%3Ddef',
      );
      await expectLater(
        client.resolveDownload(
          info,
          const BaiduPanFile(
            fsId: '111',
            name: 'ep1.mp4',
            isDir: false,
            size: 1,
            path: '/ep1.mp4',
          ),
          accountCookie: 'STOKEN=not-enough',
        ),
        throwsA(
          isA<CloudPanException>()
              .having((e) => e.code, 'code', 'auth_required')
              .having((e) => e.needsAuth, 'needsAuth', isTrue),
        ),
      );
      expect(http.requests, isEmpty);
    });

    test('列表接口 errno -6 映射为授权错误', () async {
      final BaiduPanClient client = BaiduPanClient(
        transport: _FakeHttp(
          (_) async => CloudHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{'errno': -6}),
          ),
        ),
      );
      await expectLater(
        client.listShare(
          const BaiduShareInfo(
            short: '1AbCdEf',
            surl: 'AbCdEf',
            passcode: '',
            shareId: '123456',
            uk: '7890',
            sekey: 'abc=def',
            shareCookie: 'BDCLND=abc%3Ddef',
          ),
          accountCookie: 'BDUSS=bduss',
        ),
        throwsA(
          isA<CloudPanException>().having(
            (e) => e.code,
            'code',
            'auth_required',
          ),
        ),
      );
    });
  });

  group('统一 Provider 与注册表', () {
    test('BaiduCloudDriveProvider 映射分享、列表、下载并支持刷新', () async {
      final _FakeBaiduClient client = _FakeBaiduClient();
      final BaiduCloudDriveProvider provider = BaiduCloudDriveProvider(
        pan: client,
        credential: BaiduCredential(
          store: _MemoryStore(<String, String>{
            'baidu.cookie.v1': 'BDUSS=bduss; STOKEN=stoken',
          }),
        ),
        clock: () => DateTime.utc(2026, 1, 1),
      );

      final CloudDriveShare share = await provider.resolveShare(
        'https://pan.baidu.com/s/1AbCdEf?pwd=xy12',
      );
      expect(share.providerId, 'baidu');
      expect(share.shareId, '123456');
      expect(share.passcode, 'xy12');
      expect(share.extra['sekey'], 'abc=def');
      expect(share.toString(), isNot(contains('abc=def')));

      final List<CloudDriveFile> files = await provider.listFiles(share);
      expect(files, hasLength(1));
      expect(files.single.id, '111');
      expect(files.single.isVideo, isTrue);
      expect(await provider.selectFile('111'), isNotNull);

      final CloudDriveDownload download = await provider.resolveDownload(
        share,
        files.single,
        persistToDrive: true,
      );
      expect(download.url, 'https://d.pcs.baidu.com/file/abc');
      expect(download.headers['User-Agent'], baiduPanDownloadUa);
      expect(download.headers['Cookie'], contains('BDUSS=bduss'));
      expect(download.expiresAt, DateTime.utc(2026, 1, 1, 0, 15));
      expect(
        download.extra.keys,
        containsAll(<String>['shareUrl', 'sharePasscode']),
      );
      expect(client.downloadCalls, 1);

      final CloudDriveDownload refreshed = await provider.refreshDownloadUrl(
        download,
      );
      expect(refreshed.url, download.url);
      expect(client.resolveCalls, 2);
      expect(client.downloadCalls, 2);
    });

    test('UcCloudDriveProvider 用会话 Cookie 完成分享 → 文件 → 直链', () async {
      final _FakeUcClient client = _FakeUcClient();
      final UcCloudDriveProvider provider = UcCloudDriveProvider(
        pan: client,
        credential: UcCredential(
          store: _MemoryStore(<String, String>{
            'uc.cookie.v1': '__puus=session; __pus=guest',
          }),
        ),
        clock: () => DateTime.utc(2026, 1, 1),
      );

      final CloudDriveShare share = await provider.resolveShare(
        'https://drive.uc.cn/s/share01?pwd=abcd',
      );
      expect(share.providerId, 'uc');
      expect(share.shareId, 'share01');
      expect(share.extra['stoken'], 'st-1');
      expect(share.toString(), isNot(contains('st-1')));

      final List<CloudDriveFile> files = await provider.listFiles(share);
      expect(files.single.id, 'f1');
      final CloudDriveDownload download = await provider.resolveDownload(
        share,
        files.single,
      );
      expect(download.url, 'https://dl.uc.example.test/ep1.mp4');
      expect(download.headers['Cookie'], contains('__puus=session'));
      expect(download.expiresAt, DateTime.utc(2026, 1, 1, 0, 10));
      expect(client.downloadCalls, 1);
    });

    test('注册表包含 quark/aliyun/baidu/uc 四个统一 Provider', () {
      final CloudDriveProviderRegistry registry = CloudDriveProviderRegistry();
      expect(
        registry.ids,
        containsAll(<String>['quark', 'aliyun', 'baidu', 'uc']),
      );
      expect(registry['baidu'], isA<BaiduCloudDriveProvider>());
      expect(registry['uc'], isA<UcCloudDriveProvider>());
    });
  });

  group('CatVodRepository 统一分享派发', () {
    test('百度分享 URL 通过注入 Provider 解析为 Media3 可播放结果', () async {
      final _FakeBaiduClient client = _FakeBaiduClient();
      final BaiduCloudDriveProvider provider = BaiduCloudDriveProvider(
        pan: client,
        credential: BaiduCredential(
          store: _MemoryStore(<String, String>{
            'baidu.cookie.v1': 'BDUSS=bduss; STOKEN=stoken',
          }),
        ),
        clock: () => DateTime.utc(2026, 1, 1),
      );
      final CatVodRepository repo = CatVodRepository(
        routeMode: RouteMode.off,
        api: _DirectApi(),
        dio: _offlineDio(),
        cloudDriveRegistry: CloudDriveProviderRegistry(
          providers: <String, CloudDriveProvider>{'baidu': provider},
        ),
      );
      final PlayerContent content = await repo.player(
        siteKey: '玩偶',
        flag: '分享原畫#02',
        id: 'https://pan.baidu.com/s/1AbCdEf?pwd=xy12',
      );
      expect(content.url, 'https://d.pcs.baidu.com/file/abc');
      expect(content.parse, 0);
      expect(content.header['Cookie'], contains('BDUSS=bduss'));
      expect(client.downloadCalls, 1);
    });

    test('Provider 的授权错误保留稳定 code 并包装为 SourcePlayException', () async {
      final CatVodRepository repo = CatVodRepository(
        routeMode: RouteMode.off,
        api: _DirectApi(),
        dio: _offlineDio(),
        cloudDriveRegistry: CloudDriveProviderRegistry(
          providers: <String, CloudDriveProvider>{
            'uc': _ThrowingProvider('uc'),
          },
        ),
      );
      await expectLater(
        repo.player(
          siteKey: '玩偶',
          flag: '代理普畫#03',
          id: 'https://drive.uc.cn/s/UcShare01',
        ),
        throwsA(
          isA<SourcePlayException>()
              .having((e) => e.code, 'code', 'auth_required')
              .having((e) => e.message, 'message', contains('UC 需要登录')),
        ),
      );
    });
  });
}

class _FakeHttp implements CloudHttpTransport {
  _FakeHttp(this.handler);

  final Future<CloudHttpResponse> Function(CloudHttpRequest request) handler;
  final List<CloudHttpRequest> requests = <CloudHttpRequest>[];

  @override
  Future<CloudHttpResponse> send(CloudHttpRequest request) {
    requests.add(request);
    return handler(request);
  }
}

class _MemoryStore implements SecureKeyValueStore {
  _MemoryStore(this.values);

  final Map<String, String> values;

  @override
  bool get isHardwareBacked => false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _FakeBaiduClient extends BaiduPanClient {
  int resolveCalls = 0;
  int listCalls = 0;
  int downloadCalls = 0;

  @override
  Future<BaiduShareInfo> resolveShare(
    String link, {
    String passcode = '',
    String accountCookie = '',
  }) async {
    resolveCalls++;
    return const BaiduShareInfo(
      short: '1AbCdEf',
      surl: 'AbCdEf',
      passcode: 'xy12',
      shareId: '123456',
      uk: '7890',
      sekey: 'abc=def',
      shareCookie: 'BDCLND=abc%3Ddef',
    );
  }

  @override
  Future<List<BaiduPanFile>> listShare(
    BaiduShareInfo info, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 100,
    String accountCookie = '',
  }) async {
    listCalls++;
    return const <BaiduPanFile>[
      BaiduPanFile(
        fsId: '111',
        name: 'ep1.mp4',
        isDir: false,
        size: 123,
        path: '/ep1.mp4',
      ),
    ];
  }

  @override
  Future<BaiduDownloadTarget> resolveDownload(
    BaiduShareInfo info,
    BaiduPanFile file, {
    required String accountCookie,
  }) async {
    downloadCalls++;
    return const BaiduDownloadTarget(
      url: 'https://d.pcs.baidu.com/file/abc',
      headers: <String, String>{
        'Cookie': 'BDUSS=bduss; STOKEN=stoken',
        'User-Agent': baiduPanDownloadUa,
        'Referer': 'https://pan.baidu.com/',
        'Accept': '*/*',
      },
    );
  }
}

class _FakeUcClient extends UcPanClient {
  int downloadCalls = 0;

  @override
  Future<UcShareInfo> resolveShare(
    String link, {
    String passcode = '',
    String cookie = '',
  }) async => const UcShareInfo(
    pwdId: 'share01',
    passcode: 'abcd',
    stoken: 'st-1',
    shareCookie: '__pugs=guest',
  );

  @override
  Future<List<UcPanFile>> listShare(
    UcShareInfo info, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String cookie = '',
  }) async => const <UcPanFile>[
    UcPanFile(
      fid: 'f1',
      token: 'tf-1',
      name: 'ep1.mp4',
      isDir: false,
      size: 10,
    ),
  ];

  @override
  Future<UcDownloadTarget> resolveDownload(
    UcShareInfo info,
    UcPanFile file, {
    String cookie = '',
  }) async {
    downloadCalls++;
    return const UcDownloadTarget(
      url: 'https://dl.uc.example.test/ep1.mp4',
      headers: <String, String>{
        'Cookie': '__puus=session; __pus=guest',
        'User-Agent': ucPanUa,
      },
    );
  }
}

class _ThrowingProvider implements CloudDriveProvider {
  _ThrowingProvider(this.providerId);

  @override
  final String providerId;

  @override
  Future<CloudDriveShare> resolveShare(
    String link, {
    String passcode = '',
  }) async {
    throw const CloudDriveException(
      'uc',
      'auth_required',
      'UC 需要登录后才能解析分享',
      needsAuth: true,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DirectApi extends CatVodApi {
  _DirectApi() : super(channel: const MethodChannel('test.p11.direct'));

  @override
  Future<ProxyDecision?> proxyDecision(
    String url, {
    Map<String, String> headers = const <String, String>{},
    String kind = '',
    bool forceProxy = false,
  }) async => ProxyDecision(
    action: ProxyDecision.direct,
    reason: 'test_direct',
    kind: kind,
    fallbackAllowed: true,
    host: Uri.tryParse(url)?.host ?? '',
  );

  @override
  Future<String?> proxyMediaUrlForDecision(
    String url, {
    Map<String, String> headers = const <String, String>{},
    String? kind,
    String parentRequestId = '',
  }) async => null;

  @override
  Future<ProxyStatus?> proxyStatus() async => null;
}

Dio _offlineDio() {
  final Dio dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
        handler.reject(
          DioException(requestOptions: options, message: 'offline test probe'),
        );
      },
    ),
  );
  return dio;
}
