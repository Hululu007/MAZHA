// P10-F F3/F4：网盘文件 → PlayerView 的临时播放句柄。
//
// 句柄只含随机 id，不含 Token / Cookie / 分享密码 / 签名 URL；分享对象
// （含夸克 stoken）与转存结果只保存在本进程内存，应用重启后句柄失效，
// 由界面提示用户重新选择文件。这样历史记录/日志不会残留授权材料。
import 'dart:math';

import 'package:m3_catvod/catvod/cloud_drive_provider.dart';

class CloudDrivePlaybackEntry {
  CloudDrivePlaybackEntry({
    required this.providerId,
    required this.share,
    required this.file,
    this.download,
  });

  final String providerId;
  final CloudDriveShare share;
  final CloudDriveFile file;
  CloudDriveDownload? download;
}

class CloudDrivePlaybackRegistry {
  CloudDrivePlaybackRegistry({this.providers});

  final CloudDriveProviderRegistry? providers;
  final Map<String, CloudDrivePlaybackEntry> _entries =
      <String, CloudDrivePlaybackEntry>{};
  final Random _random = Random.secure();
  int _seq = 0;

  String register({
    required String providerId,
    required CloudDriveShare share,
    required CloudDriveFile file,
    CloudDriveDownload? download,
  }) {
    final String id = _newId();
    _entries[id] = CloudDrivePlaybackEntry(
      providerId: providerId,
      share: share,
      file: file,
      download: download,
    );
    return 'clouddrive://play/$id';
  }

  String _newId() {
    final String random = _random
        .nextInt(0x7fffffff)
        .toRadixString(36)
        .padLeft(6, '0');
    _seq++;
    return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '_${_seq.toRadixString(36)}_$random';
  }

  CloudDrivePlaybackEntry? lookup(String uri) {
    final Uri? parsed = Uri.tryParse(uri);
    if (parsed == null || parsed.scheme != 'clouddrive') return null;
    if (parsed.host != 'play') return null;
    if (parsed.pathSegments.isEmpty) return null;
    return _entries[parsed.pathSegments.first];
  }

  /// Initial call copies the shared file to the user's own drive when the
  /// provider requires it. Later calls (including PlayerView reparse) re-issue
  /// the download URL from the cached transfer instead of copying again.
  Future<CloudDriveDownload> resolveDownload(String uri) async {
    final CloudDrivePlaybackEntry? entry = lookup(uri);
    if (entry == null) {
      throw const CloudDriveException(
        'clouddrive',
        'playback_handle_expired',
        '播放句柄已失效，请回到「分享解析」重新选择文件',
      );
    }
    final CloudDriveProvider? provider =
        (providers ?? cloudDriveProviders)[entry.providerId];
    if (provider == null) {
      throw CloudDriveException(
        entry.providerId,
        'unsupported_provider',
        '该网盘尚未接入统一播放链路',
      );
    }
    final CloudDriveDownload? cached = entry.download;
    final CloudDriveDownload download = cached == null
        ? await provider.resolveDownload(
            entry.share,
            entry.file,
            persistToDrive: true,
          )
        : await provider.refreshDownloadUrl(cached);
    entry.download = download;
    return download;
  }

  void clearProvider(String providerId) {
    _entries.removeWhere(
      (String _, CloudDrivePlaybackEntry entry) =>
          entry.providerId == providerId,
    );
  }

  void clear() {
    _entries.clear();
  }
}

final CloudDrivePlaybackRegistry cloudDrivePlaybackRegistry =
    CloudDrivePlaybackRegistry();
