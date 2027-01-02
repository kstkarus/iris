import 'package:flutter/material.dart';

import 'package:iris/shared/widgets/modal_escape_guard.dart';

/// Shows an elevated app dialog in the active theme with Escape handling.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showDialog<T>(
    context: context,
    animationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (_) => ModalEscapeGuard(child: Builder(builder: builder)),
  );
}
