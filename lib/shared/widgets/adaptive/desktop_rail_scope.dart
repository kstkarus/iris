import 'package:flutter/widgets.dart';

/// Marks that an ancestor hosts the desktop side rail so nested pages avoid
/// duplicating navigation chrome or the Continue Watching trigger.
class DesktopRailScope extends InheritedWidget {
  const DesktopRailScope({
    required this.hostsContinueWatching,
    required this.railWidth,
    required super.child,
    super.key,
  });

  final bool hostsContinueWatching;
  final double railWidth;

  static DesktopRailScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopRailScope>();

  static bool hasContinueWatching(BuildContext context) =>
      maybeOf(context)?.hostsContinueWatching ?? false;

  static double railWidthOf(BuildContext context) =>
      maybeOf(context)?.railWidth ?? 0;

  @override
  bool updateShouldNotify(DesktopRailScope oldWidget) =>
      oldWidget.hostsContinueWatching != hostsContinueWatching ||
      oldWidget.railWidth != railWidth;
}
