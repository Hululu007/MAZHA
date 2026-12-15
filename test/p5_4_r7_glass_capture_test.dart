import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// P5-4-R7：液态玻璃 TextureLayer 视频采样（源码守卫 + 清理契约）。
///
/// 运行时验证（真机 logcat 的 `GLASS_TEX captured` 与三档玻璃对照）见
/// `docs/player/P5_4_R7_VIDEO_GLASS_AND_STOPS.md`；这里固化实现契约，
/// 防止后续改动把 TextureLayer 分支或每 pass 清理删掉。
String _source() {
  return File('lib/ui/liquid_glass_capture.dart').readAsStringSync();
}

void main() {
  group('TextureLayer 采样契约', () {
    test('G1 _Replay._walk 处理 TextureLayer 并调用 _drawTexture', () {
      final String src = _source();
      expect(src.contains('case final TextureLayer texture:'), isTrue);
      expect(src.contains('_drawTexture(texture);'), isTrue);
      // 原有分支不得被删除/替换。
      expect(src.contains('case final PictureLayer'), isTrue);
      expect(src.contains('case final _LiquidGlassVeilLayer'), isTrue);
    });

    test('G2 _drawTexture 用 SceneBuilder.addTexture + toImageSync 栅格化', () {
      final String src = _source();
      final int start = src.indexOf('void _drawTexture(');
      expect(start, greaterThan(0));
      final String body = src.substring(start, start + 3000);
      expect(body.contains('ui.SceneBuilder()'), isTrue);
      expect(body.contains('addTexture('), isTrue);
      expect(body.contains('toImageSync('), isTrue);
      expect(body.contains('texture.textureId'), isTrue);
      expect(body.contains('scene.dispose()'), isTrue);
    });

    test('G3 外部纹理图像每 pass 缓存共享，并在 _capture 结束时统一 dispose/clear', () {
      final String src = _source();
      expect(
        src.contains('static final Map<Object, ui.Image> _textureImages'),
        isTrue,
      );
      final int disposeIdx = src.indexOf('for (final image in _textureImages.values)');
      final int clearIdx = src.indexOf('_textureImages.clear();');
      expect(disposeIdx, greaterThan(0));
      expect(clearIdx, greaterThan(disposeIdx));
      // dispose 与 clear 之间必须有 image.dispose()。
      final String between = src.substring(disposeIdx, clearIdx);
      expect(between.contains('image.dispose();'), isTrue);
      // 清理必须在 _publish 之后（同一次 _capture 的收尾）。
      final int publishIdx = src.indexOf('_publish(entry, atlas);');
      expect(disposeIdx, greaterThan(publishIdx));
    });

    test('G4 每帧让 band 不相等，避免沿用上一帧 atlas（旧帧泄漏防护）', () {
      final String src = _source();
      final int start = src.indexOf('void _drawTexture(');
      final String body = src.substring(start, start + 3000);
      expect(body.contains('drawn.add(Object());'), isTrue);
    });

    test('G5 运行时探针默认关闭，仅 --dart-define=MAZHA_GLASS_TRACE=true 开启', () {
      final String src = _source();
      expect(src.contains("bool.fromEnvironment('MAZHA_GLASS_TRACE')"), isTrue);
      expect(src.contains('GLASS_TEX captured'), isTrue);
      expect(src.contains('GLASS_TEX fail'), isTrue);
    });

    test('G6 纹理尺寸异常时安全跳过（空矩形/超限），不抛异常', () {
      final String src = _source();
      final int start = src.indexOf('void _drawTexture(');
      final String body = src.substring(start, start + 3000);
      expect(body.contains('rect.isEmpty'), isTrue);
      expect(body.contains('width > 4096 || height > 4096'), isTrue);
      expect(body.contains('try {'), isTrue);
      expect(body.contains('catch (error)'), isTrue);
    });
  });
}
