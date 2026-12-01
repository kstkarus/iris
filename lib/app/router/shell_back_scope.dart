import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:iris/shared/utils/desktop_platform.dart';
import 'package:iris/shared/widgets/modal_escape_guard.dart';

bool _isEditableTextContext(BuildContext? context) {
  if (context == null) return false;
  if (context.widget is EditableText) return true;
  return context.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Handles shell-level back navigation (`Alt+Left`, `Escape`, and `Mouse4`)
/// without intercepting key repeats, active IME/text editing, or overlays above
/// the shell route.
class ShellBackScope extends StatelessWidget {
  const ShellBackScope({
    required this.child,
    this.onBack,
    this.isRouteCurrent,
    super.key,
  });

  final Widget child;
  final VoidCallback? onBack;
  final bool Function()? isRouteCurrent;

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final back = onBack;
    if (back == null || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (isRouteCurrent != null && !isRouteCurrent!()) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft &&
        keyboard.isAltPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isShiftPressed &&
        !_isEditableTextContext(FocusManager.instance.primaryFocus?.context)) {
      back();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape &&
        !keyboard.isAltPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isShiftPressed) {
      final editable = focusedEditableTextState();
      if (editable != null) {
        if (editable.currentTextEditingValue.composing.isValid) {
          return KeyEventResult.skipRemainingHandlers;
        }
        FocusManager.instance.primaryFocus?.unfocus();
        return KeyEventResult.handled;
      }
      back();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final back = onBack;
    return FocusScope(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: back == null
            ? null
            : (event) {
                if (event.kind == PointerDeviceKind.mouse &&
                    (event.buttons & kBackMouseButton) != 0 &&
                    (isRouteCurrent == null || isRouteCurrent!())) {
                  back();
                }
              },
        child: child,
      ),
    );
  }
}

/// Keeps each shell branch mounted in an [IndexedStack] while isolating
/// offstage branches from focus/shortcuts and restoring the active branch's
/// focus scope when switching tabs.
class BranchFocusStack extends StatefulWidget {
  const BranchFocusStack({
    required this.currentIndex,
    required this.children,
    super.key,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<BranchFocusStack> createState() => _BranchFocusStackState();
}

class _BranchFocusStackState extends State<BranchFocusStack> {
  late final List<FocusScopeNode> _scopes = [
    for (var i = 0; i < widget.children.length; i++)
      FocusScopeNode(debugLabel: 'shellBranch_$i'),
  ];
  bool _focusRestoreScheduled = false;

  @override
  void didUpdateWidget(covariant BranchFocusStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    while (_scopes.length < widget.children.length) {
      _scopes.add(FocusScopeNode(debugLabel: 'shellBranch_${_scopes.length}'));
    }
    while (_scopes.length > widget.children.length) {
      _scopes.removeLast().dispose();
    }
    if (oldWidget.currentIndex != widget.currentIndex) {
      _scheduleFocusRestore();
    }
  }

  void _scheduleFocusRestore() {
    if (_focusRestoreScheduled) return;
    _focusRestoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreActiveBranchFocus();
    });
  }

  void _restoreActiveBranchFocus() {
    _focusRestoreScheduled = false;
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final index = widget.currentIndex;
    if (index < 0 || index >= _scopes.length) return;
    final scope = _scopes[index];
    if (!scope.canRequestFocus) return;
    if (!isDesktopPlatformFor(Theme.of(context).platform)) {
      FocusNode leaf = scope;
      while (leaf is FocusScopeNode && leaf.focusedChild != null) {
        leaf = leaf.focusedChild!;
      }
      if (_isEditableTextContext(leaf.context)) {
        (leaf.enclosingScope ?? scope).requestScopeFocus();
        return;
      }
    }
    scope.requestFocus();
  }

  @override
  void dispose() {
    for (final scope in _scopes) {
      scope.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.currentIndex,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _BranchScopeSlot(
            isActive: i == widget.currentIndex,
            scope: _scopes[i],
            child: widget.children[i],
          ),
      ],
    );
  }
}

class _BranchScopeSlot extends StatelessWidget {
  const _BranchScopeSlot({
    required this.isActive,
    required this.scope,
    required this.child,
  });

  final bool isActive;
  final FocusScopeNode scope;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: !isActive,
      child: TickerMode(
        enabled: isActive,
        child: FocusScope(
          node: scope,
          canRequestFocus: isActive,
          skipTraversal: !isActive,
          descendantsAreFocusable: isActive,
          descendantsAreTraversable: isActive,
          child: child,
        ),
      ),
    );
  }
}
