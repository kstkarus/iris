import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Returns the [EditableTextState] owning the current primary focus, if any.
EditableTextState? focusedEditableTextState() {
  final focusContext = FocusManager.instance.primaryFocus?.context;
  if (focusContext == null) return null;
  if (focusContext is StatefulElement &&
      focusContext.state is EditableTextState) {
    return focusContext.state as EditableTextState;
  }
  return focusContext.findAncestorStateOfType<EditableTextState>();
}

/// Returns true when the currently focused text input has an active IME
/// composition range.
bool hasActiveImeComposition() =>
    focusedEditableTextState()?.currentTextEditingValue.composing.isValid ??
    false;

/// Prevents Escape key repeats from cascading through modal layers and keeps
/// active IME composition from dismissing the enclosing dialog or sheet.
class ModalEscapeGuard extends StatelessWidget {
  const ModalEscapeGuard({required this.child, super.key});

  final Widget child;

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent && hasActiveImeComposition()) {
      return KeyEventResult.skipRemainingHandlers;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: child,
    );
  }
}
