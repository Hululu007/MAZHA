import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/inherited.dart';
import 'package:m3_catvod/ui/navigation_dock.dart';
import 'package:m3_catvod/ui/shell/app_shell.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';
import 'package:material_ui/material_ui.dart';

/// P10-A-R3：内外屏 Dock 布局策略与底部占位单源。
///
/// 内屏（右侧竖向悬浮 Dock）：零 Dock 避让、零 Dock 底部占位，仅系统安全区。
/// 外屏（底部横向 Dock）：Shell 统一给出「本体 + 底边距 + 阴影」的整段占位，
/// 与系统手势安全区取并集（max），页面只消费这一份，不重复叠加。
void main() {
  const MediaQueryData outerWindow = MediaQueryData(
    size: Size(369, 905),
    padding: EdgeInsets.only(top: 33.5, bottom: 14.9),
    systemGestureInsets: EdgeInsets.only(bottom: 32),
  );
  const MediaQueryData innerWindow = MediaQueryData(
    size: Size(707, 823),
    padding: EdgeInsets.only(top: 32.4, bottom: 14.9),
    systemGestureInsets: EdgeInsets.only(bottom: 32),
  );

  Future<Map<String, double>> readInsets(
    WidgetTester tester,
    MediaQueryData data,
  ) async {
    late Map<String, double> result;
    await tester.pumpWidget(
      MediaQuery(
        data: data,
        child: Builder(
          builder: (BuildContext context) {
            result = <String, double>{
              'system': shellBottomInset(context),
              'pageFloating': shellPageBottomInset(
                context,
                floatingDock: true,
              ),
              'pageHorizontal': shellPageBottomInset(
                context,
                floatingDock: false,
              ),
              'dockReserved': NavigationDock.bottomReservedHeightOf(context),
            };
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return result;
  }

  testWidgets('内屏：竖向悬浮 Dock 不占任何页面底部空间，只留系统安全区', (tester) async {
    final Map<String, double> insets = await readInsets(tester, innerWindow);

    expect(insets['system'], 14.9);
    expect(insets['pageFloating'], 14.9);
    // 普通页面不因 Dock 高度而变高，也不因 Dock 需要额外底部留白。
    expect(insets['pageFloating'], isNot(closeTo(insets['dockReserved']!, 1)));
  });

  testWidgets('外屏：Shell 统一给出 Dock 整段占位（8 阴影 + 62 本体 + 21 边距）', (tester) async {
    final Map<String, double> insets = await readInsets(tester, outerWindow);

    // MediaQuery.padding.bottom=14.9 < 21，Dock 底边距取 21；阴影 8；本体 62。
    expect(insets['dockReserved'], 91);
    expect(insets['pageHorizontal'], 91);
    // 手势安全区 32 < 91，取并集后仍是 91，不是 91+32。
    expect(insets['pageHorizontal'], isNot(123));
    // 外屏占位必须大于内屏，两种屏幕策略不统一。
    final Map<String, double> inner = await readInsets(tester, innerWindow);
    expect(insets['pageHorizontal'], greaterThan(inner['pageFloating']!));
  });

  testWidgets('外屏：系统手势区高于 Dock 时取更高的一截，不相加', (tester) async {
    const MediaQueryData tallGesture = MediaQueryData(
      size: Size(369, 905),
      padding: EdgeInsets.only(bottom: 14.9),
      systemGestureInsets: EdgeInsets.only(bottom: 120),
    );
    final Map<String, double> insets = await readInsets(tester, tallGesture);

    expect(insets['dockReserved'], 91);
    expect(insets['pageHorizontal'], 120);
    expect(insets['pageHorizontal'], isNot(91 + 120));
  });

  testWidgets('外屏：大字号时 Dock 本体变高，占位随单一来源一起变化', (tester) async {
    final Map<String, double> insets = await readInsets(
      tester,
      outerWindow.copyWith(textScaler: const TextScaler.linear(1.5)),
    );
    // heightOf = 62 + textScaler.scale(10) - 10 = 67；8 + 67 + 21 = 96。
    expect(insets['dockReserved'], 96);
  });

  testWidgets('shellTailGap 在 Shell 内只读 BottomInsetScope：外屏不重复叠系统 padding', (tester) async {
    late double outer;
    late double inner;
    late double outside;
    await tester.pumpWidget(
      MediaQuery(
        data: outerWindow,
        child: Builder(
          builder: (BuildContext context) {
            outside = shellTailGap(context, contentGap: 24);
            return Column(
              children: <Widget>[
                BottomInsetScope(
                  inset: 91,
                  child: Builder(
                    builder: (BuildContext innerContext) {
                      outer = shellTailGap(innerContext, contentGap: 24);
                      return const SizedBox.shrink();
                    },
                  ),
                ),
                BottomInsetScope(
                  inset: 14.9,
                  child: Builder(
                    builder: (BuildContext innerContext) {
                      inner = shellTailGap(innerContext, contentGap: 24);
                      return const SizedBox.shrink();
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );

    // 无 Shell scope：回退系统底部安全区，14.9 + 24。
    expect(outside, closeTo(38.9, 0.001));
    // 外屏 scope=91：91 + 24（不再加 14.9）。
    expect(outer, 115);
    // 内屏 scope=14.9：系统安全区 + 24。
    expect(inner, closeTo(38.9, 0.001));
  });

  test('VerticalDock 只在展开内屏且宽度足够时启用，外屏走底部横栏', () {
    expect(
      verticalDockFor(innerDisplay: true, width: 707, navMode: 'vertical'),
      isTrue,
    );
    expect(
      verticalDockFor(innerDisplay: false, width: 369, navMode: 'vertical'),
      isFalse,
    );
    expect(
      verticalDockFor(innerDisplay: true, width: 707, navMode: 'horizontal'),
      isFalse,
    );
  });

  test('R3：DockGutterScope / DockTrailingInset 已从产品代码移除', () {
    expect(
      File('lib/ui/widgets/dock_trailing_inset.dart').existsSync(),
      isFalse,
    );
    final List<String> hits = <String>[];
    for (final FileSystemEntity entity in Directory(
      'lib',
    ).listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String src = entity.readAsStringSync();
      if (src.contains('DockGutterScope') ||
          src.contains('DockTrailingInset')) {
        hits.add(entity.path);
      }
    }
    expect(hits, isEmpty);
  });
}
