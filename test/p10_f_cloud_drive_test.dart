import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/catvod/cloud_drive_playback.dart';
import 'package:m3_catvod/catvod/cloud_drive_provider.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/ui/pan/cloud_drive_view.dart';

class _FakeCloudDriveProvider implements CloudDriveProvider {
  _FakeCloudDriveProvider() {
    session = CloudDriveSession(
      providerId: providerId,
      accountId: 'default',
      accessToken: 'secret-access-token',
      refreshToken: 'secret-refresh-token',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    );
    share = CloudDriveShare(
      providerId: providerId,
      shareId: 'abc123',
      url: 'https://pan.quark.cn/s/abc123',
      title: '测试分享',
      extra: const <String, Object?>{'stoken': 'secret-share-token'},
    );
    files = <String, List<CloudDriveFile>>{
      'root': <CloudDriveFile>[
        CloudDriveFile(
          providerId: providerId,
          id: 'dir1',
          name: '第一季',
          isDir: true,
        ),
        CloudDriveFile(
          providerId: providerId,
          id: 'v1',
          name: '第01集.mp4',
          isDir: false,
          size: 10 * 1024 * 1024,
        ),
        CloudDriveFile(
          providerId: providerId,
          id: 't1',
          name: '说明.txt',
          isDir: false,
          size: 128,
        ),
      ],
      'dir1': <CloudDriveFile>[
        CloudDriveFile(
          providerId: providerId,
          id: 'v2',
          name: '第02集.mkv',
          isDir: false,
          size: 20 * 1024 * 1024,
          parentId: 'dir1',
        ),
      ],
    };
  }

  @override
  final String providerId = 'quark';
  late CloudDriveSession? session;
  late CloudDriveShare share;
  late Map<String, List<CloudDriveFile>> files;
  bool failShareOnce = false;
  bool failSession = false;
  String? lastPasscode;
  int resolveCalls = 0;
  int refreshCalls = 0;

  @override
  Future<CloudDriveAccount> authenticate({Map<String, String>? options}) async {
    return CloudDriveAccount(
      providerId: providerId,
      accountId: 'default',
      displayName: '测试账号',
    );
  }

  @override
  Future<CloudDriveSession?> currentSession() async {
    if (failSession) {
      throw CloudDriveException(
        providerId,
        'network',
        'currentSession failed',
        retryable: true,
      );
    }
    return session;
  }

  @override
  Future<CloudDriveSession> refreshToken() async => session!;

  @override
  Future<void> validateSession() async {
    if (failSession) {
      throw CloudDriveException(
        providerId,
        'network',
        'validate failed',
        retryable: true,
      );
    }
  }

  @override
  Future<void> logout() async {
    session = null;
  }

  @override
  Future<void> revokeSession() async {
    session = null;
  }

  @override
  Future<CloudDriveShare> resolveShare(
    String link, {
    String passcode = '',
  }) async {
    if (failShareOnce) {
      failShareOnce = false;
      throw CloudDriveException(
        providerId,
        'network',
        'temporary network failure',
        retryable: true,
      );
    }
    if (session == null) {
      throw CloudDriveException(
        providerId,
        'auth_required',
        '需要授权',
        needsAuth: true,
      );
    }
    lastPasscode = passcode;
    return share;
  }

  @override
  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  }) async {
    if (session == null) {
      throw CloudDriveException(
        providerId,
        'auth_required',
        '需要授权',
        needsAuth: true,
      );
    }
    final List<CloudDriveFile> all =
        files[parentId] ?? const <CloudDriveFile>[];
    final int start = (page - 1).clamp(0, 1000) * pageSize;
    if (start >= all.length) return const <CloudDriveFile>[];
    return all.sublist(start, (start + pageSize).clamp(0, all.length));
  }

  @override
  Future<CloudDriveFile?> selectFile(String fileId) async {
    for (final List<CloudDriveFile> list in files.values) {
      for (final CloudDriveFile file in list) {
        if (file.id == fileId) return file;
      }
    }
    return null;
  }

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    if (!persistToDrive) {
      throw CloudDriveException(providerId, 'persist_required', '需要转存');
    }
    resolveCalls++;
    final DateTime now = DateTime.now();
    return CloudDriveDownload(
      providerId: providerId,
      fileId: file.id,
      savedFileId: 'saved-${file.id}',
      url: 'https://cdn.example/initial.mp4',
      headers: await getPlaybackHeaders(''),
      fetchedAt: now,
      expiresAt: now.add(const Duration(minutes: 20)),
    );
  }

  @override
  Future<CloudDriveDownload> refreshDownloadUrl(
    CloudDriveDownload previous,
  ) async {
    refreshCalls++;
    final DateTime now = DateTime.now();
    return CloudDriveDownload(
      providerId: providerId,
      fileId: previous.fileId,
      savedFileId: previous.savedFileId,
      url: 'https://cdn.example/refresh-$refreshCalls.mp4',
      headers: await getPlaybackHeaders(''),
      fetchedAt: now,
      expiresAt: now.add(const Duration(minutes: 20)),
      extra: previous.extra,
    );
  }

  @override
  Future<Map<String, String>> getPlaybackHeaders(String url) async {
    return <String, String>{
      'User-Agent': 'test-agent',
      'Referer': 'https://pan.quark.cn/',
    };
  }
}

Future<void> _pumpView(WidgetTester tester, CloudDriveView view) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('zh'),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppStrings.delegate,
        M3UiLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: view,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('models classify videos, expiration, and redact secrets', () {
    const CloudDriveFile video = CloudDriveFile(
      providerId: 'quark',
      id: '1',
      name: 'Episode.MP4',
      isDir: false,
    );
    const CloudDriveFile image = CloudDriveFile(
      providerId: 'quark',
      id: '2',
      name: 'cover.jpg',
      isDir: false,
    );
    const CloudDriveFile folder = CloudDriveFile(
      providerId: 'quark',
      id: '3',
      name: 'folder.mp4',
      isDir: true,
    );
    expect(video.isVideo, isTrue);
    expect(image.isVideo, isFalse);
    expect(folder.isVideo, isFalse);

    final DateTime now = DateTime(2026, 1, 1, 12);
    final CloudDriveSession session = CloudDriveSession(
      providerId: 'quark',
      accountId: 'account-1',
      accessToken: 'secret-access',
      refreshToken: 'secret-refresh',
      expiresAt: now.add(const Duration(seconds: 30)),
    );
    expect(session.isExpired(now), isTrue);
    expect(session.toString(), isNot(contains('secret-access')));
    expect(session.toString(), isNot(contains('secret-refresh')));

    final CloudDriveDownload download = CloudDriveDownload(
      providerId: 'quark',
      fileId: '1',
      url: 'https://cdn.example/signed?token=secret',
      headers: const <String, String>{},
      fetchedAt: now,
      expiresAt: now.add(const Duration(minutes: 1)),
    );
    expect(download.needsRefresh(now), isTrue);
    expect(download.toString(), isNot(contains('token=secret')));

    const CloudDriveShare share = CloudDriveShare(
      providerId: 'quark',
      shareId: 'abc',
      url: 'https://pan.quark.cn/s/abc',
      passcode: 'pwd',
      extra: <String, Object?>{'stoken': 'secret-stoken'},
    );
    expect(share.toString(), isNot(contains('pwd')));
    expect(share.toString(), isNot(contains('secret-stoken')));
  });

  test(
    'playback registry copies once and refreshes without leaking secrets',
    () async {
      final _FakeCloudDriveProvider provider = _FakeCloudDriveProvider();
      final CloudDrivePlaybackRegistry registry = CloudDrivePlaybackRegistry(
        providers: CloudDriveProviderRegistry(
          providers: <String, CloudDriveProvider>{'quark': provider},
        ),
      );
      final CloudDriveFile video = provider.files['root']![1];
      final String handle = registry.register(
        providerId: 'quark',
        share: provider.share,
        file: video,
      );
      expect(handle, startsWith('clouddrive://play/'));
      expect(handle, isNot(contains('secret')));
      expect(registry.lookup(handle)?.file.name, '第01集.mp4');

      final CloudDriveDownload first = await registry.resolveDownload(handle);
      expect(provider.resolveCalls, 1);
      expect(provider.refreshCalls, 0);
      expect(first.url, 'https://cdn.example/initial.mp4');
      expect(first.savedFileId, 'saved-v1');

      final CloudDriveDownload second = await registry.resolveDownload(handle);
      expect(provider.resolveCalls, 1);
      expect(provider.refreshCalls, 1);
      expect(second.url, 'https://cdn.example/refresh-1.mp4');
      expect(second.savedFileId, first.savedFileId);

      registry.clearProvider('quark');
      await expectLater(
        registry.resolveDownload(handle),
        throwsA(
          isA<CloudDriveException>().having(
            (CloudDriveException error) => error.code,
            'code',
            'playback_handle_expired',
          ),
        ),
      );
    },
  );

  testWidgets('share flow lists files, filters, navigates, and confirms play', (
    WidgetTester tester,
  ) async {
    final _FakeCloudDriveProvider provider = _FakeCloudDriveProvider();
    final CloudDrivePlaybackRegistry registry = CloudDrivePlaybackRegistry(
      providers: CloudDriveProviderRegistry(
        providers: <String, CloudDriveProvider>{'quark': provider},
      ),
    );
    String? playedHandle;
    String? playedName;
    int playCalls = 0;
    await _pumpView(
      tester,
      CloudDriveView(
        provider: provider,
        playbackRegistry: registry,
        onPlay:
            (String handle, CloudDriveShare share, CloudDriveFile file) async {
              playCalls++;
              playedHandle = handle;
              playedName = file.name;
            },
      ),
    );

    expect(find.text('夸克网盘 · 已连接'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, provider.share.url);
    await tester.tap(find.text('解析分享'));
    await tester.pumpAndSettle();

    expect(find.text('测试分享'), findsOneWidget);
    expect(find.text('第一季'), findsOneWidget);
    expect(find.text('第01集.mp4'), findsOneWidget);
    expect(find.text('说明.txt'), findsOneWidget);

    await tester.tap(find.text('只看视频：关'));
    await tester.pumpAndSettle();
    expect(find.text('说明.txt'), findsNothing);
    expect(find.text('只看视频：开'), findsOneWidget);

    await tester.tap(find.text('名称排序：升序'));
    await tester.pumpAndSettle();
    expect(find.text('名称排序：降序'), findsOneWidget);

    await tester.tap(find.text('第一季'));
    await tester.pumpAndSettle();
    expect(find.text('第02集.mkv'), findsOneWidget);
    expect(find.text('第01集.mp4'), findsNothing);

    await tester.tap(find.byTooltip('返回上一级目录'));
    await tester.pumpAndSettle();
    expect(find.text('第01集.mp4'), findsOneWidget);

    await tester.tap(find.text('第01集.mp4'));
    await tester.pumpAndSettle();
    expect(find.text('转存并播放？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(playCalls, 0);

    await tester.tap(find.text('第01集.mp4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('转存并播放'));
    await tester.pumpAndSettle();

    expect(playCalls, 1);
    expect(provider.resolveCalls, 1);
    expect(playedName, '第01集.mp4');
    expect(playedHandle, isNotNull);
    expect(playedHandle!, startsWith('clouddrive://play/'));
    expect(playedHandle!, isNot(contains('secret')));
    expect(
      registry.lookup(playedHandle!)?.download?.url,
      'https://cdn.example/initial.mp4',
    );
  });

  testWidgets('network error keeps the form and retry succeeds', (
    WidgetTester tester,
  ) async {
    final _FakeCloudDriveProvider provider = _FakeCloudDriveProvider()
      ..failShareOnce = true;
    await _pumpView(tester, CloudDriveView(provider: provider));

    await tester.enterText(find.byType(TextField).first, provider.share.url);
    await tester.tap(find.text('解析分享'));
    await tester.pumpAndSettle();
    expect(find.text('网络连接失败，请检查网络后重试。'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('测试分享'), findsOneWidget);
    expect(find.text('第01集.mp4'), findsOneWidget);
  });

  testWidgets(
    'auth failure offers reauthorization and retries the same share',
    (WidgetTester tester) async {
      final _FakeCloudDriveProvider provider = _FakeCloudDriveProvider()
        ..session = null;
      await _pumpView(tester, CloudDriveView(provider: provider));

      expect(find.text('夸克网盘 · 未授权'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, provider.share.url);
      await tester.tap(find.text('解析分享'));
      await tester.pumpAndSettle();
      expect(find.text('授权已失效或尚未授权，请重新登录后再试。'), findsOneWidget);
      expect(find.text('重新授权'), findsOneWidget);

      provider.session = const CloudDriveSession(
        providerId: 'quark',
        accountId: 'default',
        accessToken: 'new-access-token',
      );
      await tester.tap(find.text('重新授权'));
      await tester.pumpAndSettle();
      expect(find.text('测试分享'), findsOneWidget);
      expect(find.text('第01集.mp4'), findsOneWidget);
      expect(find.text('解析分享'), findsOneWidget);
    },
  );
}
