import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/inherited.dart';

/// 让开右侧浮动竖 dock 的尾部避让（R1.1）。
///
/// 只包「内容贴到屏幕最右边」的组件（我的页卡片尾部的值、第三张快捷卡等），
/// 不包整个页面：页面整体加右留白会在宽窗口画出一条空带，也会撞上 R4.3 的
/// 页面守卫。gutter 为 0（手机 / 横屏无竖 dock）时原样返回。
class DockTrailingInset extends StatelessWidget {
  const DockTrailingInset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double gutter = DockGutterScope.of(context);
    if (gutter <= 0) return child;
    return Padding(
      padding: EdgeInsets.only(right: gutter),
      child: child,
    );
  }
}
