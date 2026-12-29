import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _SetDllDirectoryWNative = Int32 Function(Pointer<Utf16> lpPathName);
typedef _SetDllDirectoryWDart = int Function(Pointer<Utf16> lpPathName);

/// Windows 测试运行时把 flutter_js 自带的 QuickJS 原生库目录加入 DLL 搜索路径。
///
/// `flutter_js` 把 `quickjs_c_bridge.dll` 放在 pub 缓存的
/// `windows/shared/`，不会自动复制到测试进程可执行文件旁。此前直接运行
/// `flutter test` 会在 5 个 JS 运行时测试上得到 `error code: 126`，只有手工把
/// 该目录前置到 PATH 才能通过。这里在测试进程启动任何用例前调用
/// `SetDllDirectoryW`，路径从 `.dart_tool/package_config.json` 解析出的
/// `flutter_js` 包根目录计算，不写死本机用户目录或包版本。
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (Platform.isWindows) {
    final Directory? shared = _resolveFlutterJsSharedDirectory();
    if (shared != null) _useDllDirectory(shared.path);
  }
  await testMain();
}

Directory? _resolveFlutterJsSharedDirectory() {
  final File? config = _findPackageConfig();
  if (config == null) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(config.readAsStringSync());
  } on Object {
    return null;
  }
  if (decoded is! Map || decoded['packages'] is! List) return null;
  for (final Object? item in decoded['packages'] as List<dynamic>) {
    if (item is! Map || item['name'] != 'flutter_js') continue;
    final Object? rootUriValue = item['rootUri'];
    if (rootUriValue is! String) return null;
    final Uri? packageRootUri;
    try {
      packageRootUri = config.absolute.uri.resolve(rootUriValue);
    } on Object {
      return null;
    }
    if (packageRootUri.scheme != 'file') return null;
    final Directory shared = Directory(
      '${Directory.fromUri(packageRootUri).path}'
      '${Platform.pathSeparator}windows${Platform.pathSeparator}shared',
    );
    final File dll = File(
      '${shared.path}${Platform.pathSeparator}quickjs_c_bridge.dll',
    );
    if (!dll.existsSync()) return null;
    return shared;
  }
  return null;
}

File? _findPackageConfig() {
  Directory directory = Directory.current.absolute;
  for (var depth = 0; depth < 8; depth++) {
    final File candidate = File(
      '${directory.path}${Platform.pathSeparator}.dart_tool'
      '${Platform.pathSeparator}package_config.json',
    );
    if (candidate.existsSync()) return candidate;
    final Directory parent = directory.parent;
    if (parent.path == directory.path) break;
    directory = parent;
  }
  return null;
}

void _useDllDirectory(String path) {
  final DynamicLibrary kernel32 = DynamicLibrary.open('kernel32.dll');
  final _SetDllDirectoryWDart setDllDirectory = kernel32
      .lookupFunction<_SetDllDirectoryWNative, _SetDllDirectoryWDart>(
        'SetDllDirectoryW',
      );
  final Pointer<Utf16> native = path.toNativeUtf16();
  try {
    setDllDirectory(native);
  } finally {
    calloc.free(native);
  }
}
