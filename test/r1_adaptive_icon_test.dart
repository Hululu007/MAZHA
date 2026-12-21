import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// MAZHA-ADAPTIVE-ICON-R1：Android 动态取色应用图标的资源守卫。
///
/// 覆盖：
/// 1. AndroidManifest 显式引用 mipmap 图标（彩色）/ roundIcon；
/// 2. API 26+ adaptive-icon：独立背景色 + 前景矢量 + Android 13 monochrome 矢量；
/// 3. 单色层必须是纯色矢量（透明背景、无位图、无渐变），不允许用固定 PNG 假装动态取色；
/// 4. 前景/单色几何一致且全部落在 66dp 安全圆内（2/3 裁切不丢图形）；
/// 5. 旧版 Android 保留彩色 PNG（各密度方形 + 圆形）。
const String _res = 'android/app/src/main/res';
const String _manifest = 'android/app/src/main/AndroidManifest.xml';

String _read(String path) => File(path).readAsStringSync();

Uint8List _readBytes(String path, int count) {
  final RandomAccessFile raf = File(path).openSync();
  try {
    return raf.readSync(count);
  } finally {
    raf.closeSync();
  }
}

int _u32be(Uint8List b, int offset) =>
    (b[offset] << 24) | (b[offset + 1] << 16) | (b[offset + 2] << 8) | b[offset + 3];

String? _attr(String xml, String name) {
  final RegExpMatch? m = RegExp('android:$name="([^"]*)"').firstMatch(xml);
  return m?.group(1);
}

String _pathData(String xml) {
  final RegExpMatch? m =
      RegExp(r'<path[\s\S]*?android:pathData="([^"]*)"').firstMatch(xml);
  return m?.group(1) ?? '';
}

/// 把 pathData 的贝塞尔采样成点集（仅支持绝对坐标 M/L/H/V/Q/C/Z，本图标按此生成）。
List<math.Point<double>> _samplePath(String d) {
  final List<String> tokens =
      RegExp(r'[A-Za-z]|-?\d+(?:\.\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  final List<math.Point<double>> pts = <math.Point<double>>[];
  double x = 0, y = 0;
  int i = 0;
  String? cmd;
  double num() => double.parse(tokens[i++]);
  void lineTo(double nx, double ny) {
    x = nx;
    y = ny;
    pts.add(math.Point<double>(x, y));
  }

  while (i < tokens.length) {
    final String t = tokens[i];
    if (RegExp(r'^[A-Za-z]$').hasMatch(t)) {
      cmd = t;
      i++;
      if (cmd == 'Z') continue;
    }
    switch (cmd) {
      case 'M':
      case 'L':
        lineTo(num(), num());
        cmd = 'L';
      case 'H':
        lineTo(num(), y);
      case 'V':
        lineTo(x, num());
      case 'Q':
        final double cx = num(), cy = num();
        final double ex = num(), ey = num();
        for (int k = 1; k <= 16; k++) {
          final double u = k / 16;
          final double a = 1 - u;
          pts.add(math.Point<double>(
            a * a * x + 2 * a * u * cx + u * u * ex,
            a * a * y + 2 * a * u * cy + u * u * ey,
          ));
        }
        x = ex;
        y = ey;
      case 'C':
        final double c1x = num(), c1y = num();
        final double c2x = num(), c2y = num();
        final double ex = num(), ey = num();
        for (int k = 1; k <= 16; k++) {
          final double u = k / 16;
          final double a = 1 - u;
          pts.add(math.Point<double>(
            a * a * a * x + 3 * a * a * u * c1x + 3 * a * u * u * c2x + u * u * u * ex,
            a * a * a * y + 3 * a * a * u * c1y + 3 * a * u * u * c2y + u * u * u * ey,
          ));
        }
        x = ex;
        y = ey;
      default:
        i++;
    }
  }
  return pts;
}

void main() {
  test('AndroidManifest 显式引用 adaptive 启动图标（icon + roundIcon）', () {
    final String xml = _read(_manifest);
    expect(_attr(xml, 'icon'), '@mipmap/ic_launcher');
    expect(_attr(xml, 'roundIcon'), '@mipmap/ic_launcher_round');
  });

  test('API 26+ adaptive-icon：独立背景、前景、monochrome 且无 v26 之前的 adaptive 声明', () {
    for (final String name in <String>['ic_launcher.xml', 'ic_launcher_round.xml']) {
      final String xml = _read('$_res/mipmap-anydpi-v26/$name');
      expect(xml, contains('<adaptive-icon'));
      expect(xml, contains('<background android:drawable="@color/ic_launcher_background" />'));
      expect(xml, contains('<foreground android:drawable="@drawable/crop_21_9_24" />'));
      expect(xml, contains('<monochrome android:drawable="@drawable/crop_21_9_24" />'));
      expect(xml, contains('</adaptive-icon>'));
    }
    // 旧版 Android（< 26）不认识 <adaptive-icon>，不能放在无版本限定的目录里。
    expect(File('$_res/mipmap-anydpi/ic_launcher.xml').existsSync(), isFalse);
    expect(File('$_res/mipmap-anydpi/ic_launcher_round.xml').existsSync(), isFalse);
  });

  test('背景色资源 = 默认品牌蓝 #FF007AFF', () {
    final String xml = _read('$_res/values/ic_launcher_background.xml');
    final RegExpMatch? m = RegExp(
      r'<color\s+name="ic_launcher_background">\s*(#[0-9A-Fa-f]{8})\s*</color>',
    ).firstMatch(xml);
    expect(m, isNotNull);
    expect(m!.group(1)!.toUpperCase(), '#FF007AFF');
  });

  test('crop_21_9_24 为 108dp 纯色单 path 矢量，无位图/渐变/背景，安全区与居中正确', () {
    final String xml = _read('$_res/drawable/crop_21_9_24.xml');
    // 旧 weekend 前景/单色文件已移除（避免孤儿资源）。
    expect(File('$_res/drawable/ic_launcher_foreground.xml').existsSync(), isFalse);
    expect(File('$_res/drawable/ic_launcher_monochrome.xml').existsSync(), isFalse);
    expect(xml, contains('<vector'));
    expect(xml, contains('android:width="108dp"'));
    expect(xml, contains('android:height="108dp"'));
    expect(xml, contains('android:viewportWidth="108"'));
    expect(xml, contains('android:viewportHeight="108"'));
    expect('<path'.allMatches(xml).length, 1);
    expect(xml, contains('android:fillColor="#FFFFFFFF"'));
    expect(xml, isNot(contains('<bitmap')));
    expect(xml, isNot(contains('android:src')));
    expect(xml.toLowerCase(), isNot(contains('.png')));
    expect(xml, isNot(contains('<gradient')));
    expect(xml, isNot(contains('<solid')));
    expect(xml, isNot(contains('@color/')));
    final String data = _pathData(xml);
    expect(data, isNotEmpty);
    // Material Symbols Rounded crop_21_9 (FILL=1,wght=700,GRAD=200,opsz=24) 归一化后的起点。
    expect(data, startsWith('M 33.03 70.64'));
    // 只允许绝对命令（防止 x/y 解析歧义）。
    expect(RegExp(r'[a-z]').hasMatch(data), isFalse);

    final List<math.Point<double>> pts = _samplePath(data);
    expect(pts, isNotEmpty);
    double maxR = 0;
    double minX = 108, maxX = 0, minY = 108, maxY = 0;
    for (final math.Point<double> p in pts) {
      final double r = math.sqrt(math.pow(p.x - 54, 2) + math.pow(p.y - 54, 2));
      if (r > maxR) maxR = r;
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    // Material adaptive icon 安全区为直径 66dp 的圆（半径 33dp）：
    // 图形必须完整落在圆内，否则圆形/圆角遮罩会裁掉 crop 框边角。
    expect(maxR, lessThanOrEqualTo(33.0), reason: '字形墨迹超出 66dp 安全圆（maxR=$maxR）');
    expect(maxR, greaterThan(29.0), reason: '字形过小，未占满安全区（maxR=$maxR）');
    // 居中检查（包围盒中心接近 54,54）。
    expect((minX + maxX) / 2, closeTo(54.0, 0.75));
    expect((minY + maxY) / 2, closeTo(54.0, 0.75));
  });

  test('旧版 Android 保留彩色 PNG：5 密度方形 + 圆形，尺寸与签名正确', () {
    const Map<String, int> density = <String, int>{
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    const List<int> pngSig = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    density.forEach((String dir, int px) {
      for (final String name in <String>['ic_launcher.png', 'ic_launcher_round.png']) {
        final String path = '$_res/mipmap-$dir/$name';
        expect(File(path).existsSync(), isTrue, reason: '缺少 $path');
        final Uint8List head = _readBytes(path, 24);
        expect(head.sublist(0, 8), pngSig, reason: '$path 不是 PNG');
        expect(_u32be(head, 16), px, reason: '$path 宽度应为 $px');
        expect(_u32be(head, 20), px, reason: '$path 高度应为 $px');
      }
    });
  });
}
