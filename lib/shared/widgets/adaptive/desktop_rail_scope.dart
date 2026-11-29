import 'package:flutter/widgets.dart';

/// Marks that an ancestor hosts the desktop side rail so nested pages avoid
/// duplicating navigation chrome or the Continue Watching trigger.
class DesktopRailScope extends InheritedWidget {
  const DesktopRailScope({
    required this.hostsContinueWatching,
    required super.child,
    super.key,
  });

  final bool hostsContinueWatching;

  static DesktopRailScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopRailScope>();

  static bool hasContinueWatching(BuildContext context) =>
      maybeOf(context)?.hostsContinueWatching ?? false;

  @override
  bool updateShouldNotify(DesktopRailScope oldWidget) =>
      oldWidget.hostsContinueWatching != hostsContinueWatching;
}
