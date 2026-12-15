import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/providers/backdrop_provider.dart';
import 'package:m3_catvod/ui/detail/unified_open.dart';
import 'package:m3_catvod/ui/shell/app_shell.dart';

/// 抓一张当前屏幕快照放进 [backdropProvider]，再推详情页——
/// 抽屉背后的模糊底就是这张图，不受路由合成时机影响。
///
/// 首页（R4 起）与「全部内容」页共用这一个入口，避免两处各写一份。
Future<void> openVodDetail(
  BuildContext context, {
  required String siteKey,
  required String vodId,
  required String vodName,
}) async {
  final ProviderContainer container = ProviderScope.containerOf(
    context,
    listen: false,
  );
  final Object? object = appShellBackdropKey.currentContext?.findRenderObject();
  final RenderRepaintBoundary? boundary = object is RenderRepaintBoundary
      ? object
      : null;
  if (boundary != null && !boundary.debugNeedsPaint) {
    try {
      final image = await boundary.toImage(pixelRatio: 0.7);
      container.read(backdropProvider.notifier).set(image);
    } on Object {
      // 抓帧失败就退回纯色模糊，不影响进详情
    }
  }
  if (!context.mounted) {
    return;
  }
  await openUnifiedDetail(
    context,
    siteKey: siteKey,
    vodId: vodId,
    vodName: vodName,
  );
}
