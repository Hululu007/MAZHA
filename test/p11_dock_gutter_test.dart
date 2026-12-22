import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/providers/history_providers.dart';
import 'package:m3_catvod/ui/history/history_card.dart';

/// R3：内屏竖向悬浮 Dock 不参与布局避让。
///
/// 历史（P11）记录卡曾按 `DockGutterScope` 给百分比留出右侧 83/96dp；
/// R3 起该机制整体移除，卡片宽度与右边距不再因 Dock 改变。
void main() {
  WatchRecord record() => const WatchRecord(
    siteKey: 'demo',
    vodId: '1',
    vodName: '示例作品',
    vodPic: '',
    flag: '线路一',
    episodeName: '第1集',
    episodeUrl: 'http://video.local/1.m3u8',
    positionMs: 30000,
    durationMs: 100000,
    updatedAt: 0,
  );

  testWidgets('记录卡的大号百分比贴着卡片右边（没有 Dock 专属右让位）', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 420,
              height: 120,
              child: HistoryCard(
                record: record(),
                onTap: () {},
                onDelete: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final Finder percent = find.text('30%');
    expect(percent, findsOneWidget);
    final Rect rect = tester.getRect(percent);
    // 卡片宽 420 居中于 800 宽屏：右边线 = 610，内容右边距 10。
    expect(rect.right, greaterThan(600 - 12));
  });
}
