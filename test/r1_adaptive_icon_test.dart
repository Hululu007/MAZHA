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

  test('API 26+ adaptive-icon：独立背景、品牌前景、monochrome 且无 v26 之前的 adaptive 声明', () {
    for (final String name in <String>['ic_launcher.xml', 'ic_launcher_round.xml']) {
      final String xml = _read('$_res/mipmap-anydpi-v26/$name');
      expect(xml, contains('<adaptive-icon'));
      expect(xml, contains('<background android:drawable="@color/ic_launcher_background" />'));
      expect(xml, contains('<foreground android:drawable="@drawable/ic_launcher_brand" />'));
      expect(xml, contains('<monochrome android:drawable="@drawable/ic_launcher_brand" />'));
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

  test('ic_launcher_brand 为 108dp 品牌矢量（M 折线 + 四尖星），无位图/渐变，几何与安全区正确', () {
    final String xml = _read('$_res/drawable/ic_launcher_brand.xml');
    // 旧 Material Symbols `crop_21_9` 前景与 weekend 旧文件均已移除（避免孤儿资源）。
    expect(File('$_res/drawable/crop_21_9_24.xml').existsSync(), isFalse);
    expect(File('$_res/drawable/ic_launcher_foreground.xml').existsSync(), isFalse);
    expect(File('$_res/drawable/ic_launcher_monochrome.xml').existsSync(), isFalse);
    expect(xml, contains('<vector'));
    expect(xml, contains('android:width="108dp"'));
    expect(xml, contains('android:height="108dp"'));
    expect(xml, contains('android:viewportWidth="108"'));
    expect(xml, contains('android:viewportHeight="108"'));
    expect('<path'.allMatches(xml).length, 2);
    expect(xml, contains('android:fillColor="#FFFFFFFF"'));
    expect(xml, contains('android:strokeColor="#FFFFFFFF"'));
    expect(xml, contains('android:strokeWidth="3.74"'));
    expect(xml, contains('android:strokeLineCap="round"'));
    expect(xml, contains('android:strokeLineJoin="round"'));
    expect(xml, isNot(contains('<bitmap')));
    expect(xml, isNot(contains('android:src')));
    expect(xml.toLowerCase(), isNot(contains('.png')));
    expect(xml, isNot(contains('<gradient')));
    expect(xml, isNot(contains('<solid')));
    expect(xml, isNot(contains('@color/')));
    final List<String> paths = RegExp(r'android:pathData="([^"]*)"')
        .allMatches(xml)
        .map((RegExpMatch m) => m.group(1)!)
        .toList();
    expect(paths.length, 2);
    // 只允许绝对命令（防止 x/y 解析歧义）。
    for (final String data in paths) {
      expect(RegExp(r'[a-z]').hasMatch(data), isFalse);
    }
    // 与 lib/ui/brand/mazha_brand_mark.dart 同一组归一化几何（unit=68，中心 54,54）。
    expect(paths[0], startsWith('M 33.6 70.32 '));
    expect(paths[1], startsWith('M 72.36 27.82 '));

    // M 笔画：包围盒中心 (54,54)，加圆头线宽后仍在 66dp 安全圆内。
    final List<math.Point<double>> mPts = _samplePath(paths[0]);
    expect(mPts, isNotEmpty);
    double mMinX = 108, mMaxX = 0, mMinY = 108, mMaxY = 0, mMaxR = 0;
    for (final math.Point<double> p in mPts) {
      mMinX = math.min(mMinX, p.x);
      mMaxX = math.max(mMaxX, p.x);
      mMinY = math.min(mMinY, p.y);
      mMaxY = math.max(mMaxY, p.y);
      final double r =
          math.sqrt(math.pow(p.x - 54, 2) + math.pow(p.y - 54, 2)) + 3.74 / 2;
      mMaxR = math.max(mMaxR, r);
    }
    expect((mMinX + mMaxX) / 2, closeTo(54.0, 0.75));
    expect((mMinY + mMaxY) / 2, closeTo(54.0, 0.75));
    expect(mMaxR, lessThanOrEqualTo(33.0), reason: 'M 笔画超出 66dp 安全圆（maxR=$mMaxR）');

    // 四尖星：包围盒中心应等于 (54+0.27*68, 54-0.30*68) = (72.36, 33.6)，最远星尖 ≈ 31.98dp。
    final List<math.Point<double>> sPts = _samplePath(paths[1]);
    expect(sPts, isNotEmpty);
    double sMinX = 108, sMaxX = 0, sMinY = 108, sMaxY = 0, sMaxR = 0;
    for (final math.Point<double> p in sPts) {
      sMinX = math.min(sMinX, p.x);
      sMaxX = math.max(sMaxX, p.x);
      sMinY = math.min(sMinY, p.y);
      sMaxY = math.max(sMaxY, p.y);
      sMaxR = math.max(
        sMaxR,
        math.sqrt(math.pow(p.x - 54, 2) + math.pow(p.y - 54, 2)),
      );
    }
    expect((sMinX + sMaxX) / 2, closeTo(72.36, 0.75));
    expect((sMinY + sMaxY) / 2, closeTo(33.6, 0.75));
    expect(sMaxR, lessThanOrEqualTo(33.0), reason: '星芒超出 66dp 安全圆（maxR=$sMaxR）');
    expect(sMaxR, greaterThan(29.0), reason: '品牌字形过小，未占满安全区（maxR=$sMaxR）');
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
