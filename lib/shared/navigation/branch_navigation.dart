import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Route name prefixes for shell branches that host their own nested stacks.
const downloadsBranchRoutePrefix = 'downloads-';
const profileBranchRoutePrefix = 'profile-';

/// Exposes the active shell branch's route-name prefix so nested pages and
/// rail actions can push branch-scoped routes without parsing URL prefixes.
class ShellBranchScope extends InheritedWidget {
  const ShellBranchScope({
    required this.routePrefix,
    required super.child,
    super.key,
  });

  final String routePrefix;

  /// Reads the enclosing branch route prefix without subscribing to rebuilds.
  static String? maybeRoutePrefixOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellBranchScope>()?.routePrefix;

  @override
  bool updateShouldNotify(ShellBranchScope oldWidget) =>
      oldWidget.routePrefix != routePrefix;
}

extension BranchNavigationContext on BuildContext {
  /// Pushes a detail route inside the currently active shell branch so each
  /// tab keeps its own live stack across tab switches.
  ///
  /// Falls back to the unprefixed [name] when the active router does not
  /// declare branch-scoped routes (for example in isolated widget tests).
  Future<T?> pushInCurrentBranch<T extends Object?>(
    String name, {
    Map<String, String> pathParameters = const {},
    Object? extra,
  }) {
    final router = GoRouter.of(this);
    final prefix =
        ShellBranchScope.maybeRoutePrefixOf(this) ??
        _branchPrefixForPath(router.state.uri.path);
    if (prefix.isNotEmpty) {
      final scoped = '$prefix$name';
      if (_hasNamedRoute(router, scoped, pathParameters)) {
        return router.pushNamed<T>(
          scoped,
          pathParameters: pathParameters,
          extra: extra,
        );
      }
    }
    return router.pushNamed<T>(
      name,
      pathParameters: pathParameters,
      extra: extra,
    );
  }
}

/// Pushes a detail route inside the active shell branch using [router]'s
/// current location, for callers outside a [ShellBranchScope] (for example
/// after popping a root-level overlay like `/player`).
Future<T?> pushInActiveBranch<T extends Object?>(
  GoRouter router,
  String name, {
  Map<String, String> pathParameters = const {},
  Object? extra,
}) {
  final config = router.routerDelegate.currentConfiguration;
  final location = config.isNotEmpty
      ? config.last.matchedLocation
      : config.uri.path;
  final prefix = _branchPrefixForPath(location);
  if (prefix.isNotEmpty) {
    final scoped = '$prefix$name';
    if (_hasNamedRoute(router, scoped, pathParameters)) {
      return router.pushNamed<T>(
        scoped,
        pathParameters: pathParameters,
        extra: extra,
      );
    }
  }
  return router.pushNamed<T>(
    name,
    pathParameters: pathParameters,
    extra: extra,
  );
}

String _branchPrefixForPath(String path) {
  if (path == '/downloads' || path.startsWith('/downloads/')) {
    return downloadsBranchRoutePrefix;
  }
  if (path == '/profile' ||
      path.startsWith('/profile/') ||
      path == '/settings') {
    return profileBranchRoutePrefix;
  }
  return '';
}

bool _hasNamedRoute(
  GoRouter router,
  String name,
  Map<String, String> pathParameters,
) {
  try {
    router.namedLocation(name, pathParameters: pathParameters);
    return true;
  } on Object {
    return false;
  }
}
