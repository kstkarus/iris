import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Route name prefixes for shell branches that host their own nested stacks.
const downloadsBranchRoutePrefix = 'downloads-';
const profileBranchRoutePrefix = 'profile-';

extension BranchNavigationContext on BuildContext {
  /// Pushes a detail route inside the currently active shell branch so each
  /// desktop tab keeps its own live stack across tab switches.
  ///
  /// Falls back to the unprefixed [name] when the active router does not
  /// declare branch-scoped routes (for example in isolated widget tests).
  Future<T?> pushInCurrentBranch<T extends Object?>(
    String name, {
    Map<String, String> pathParameters = const {},
    Object? extra,
  }) {
    final router = GoRouter.of(this);
    final path = router.state.uri.path;
    final prefix = _branchPrefixForPath(path);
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

String _branchPrefixForPath(String path) {
  if (path == '/downloads' || path.startsWith('/downloads/')) {
    return downloadsBranchRoutePrefix;
  }
  if (path == '/profile' || path.startsWith('/profile/')) {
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
