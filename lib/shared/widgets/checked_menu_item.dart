import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:iris/shared/widgets/pixel_icon.dart';

/// A [MenuAnchor] that reliably owns focus while open (even when opened with a
/// mouse click or secondary tap) and closes on plain Escape before any
/// enclosing page shortcut can intercept the key.
class AppMenuAnchor extends StatefulWidget {
  const AppMenuAnchor({
    required this.menuChildren,
    required this.builder,
    this.controller,
    this.childFocusNode,
    this.style,
    this.alignmentOffset,
    this.crossAxisUnconstrained = true,
    this.onOpen,
    this.onClose,
    this.child,
    super.key,
  });

  final MenuController? controller;
  final FocusNode? childFocusNode;
  final MenuStyle? style;
  final Offset? alignmentOffset;
  final bool crossAxisUnconstrained;
  final VoidCallback? onOpen;
  final VoidCallback? onClose;
  final List<Widget> menuChildren;
  final MenuAnchorChildBuilder builder;
  final Widget? child;

  @override
  State<AppMenuAnchor> createState() => _AppMenuAnchorState();
}

class _AppMenuAnchorState extends State<AppMenuAnchor> {
  MenuController? _ownedController;
  FocusNode? _ownedFocusNode;

  MenuController get _controller =>
      widget.controller ?? (_ownedController ??= MenuController());

  FocusNode get _focusNode =>
      widget.childFocusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void dispose() {
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!_controller.isOpen ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    _controller.close();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final ownsFocus = widget.childFocusNode == null;
    return MenuAnchor(
      controller: _controller,
      childFocusNode: _focusNode,
      style: widget.style,
      alignmentOffset: widget.alignmentOffset,
      crossAxisUnconstrained: widget.crossAxisUnconstrained,
      onOpen: widget.onOpen,
      onClose: widget.onClose,
      menuChildren: widget.menuChildren,
      builder: (context, controller, child) {
        final built = widget.builder(context, controller, child);
        return Focus(
          focusNode: ownsFocus ? _focusNode : null,
          skipTraversal: true,
          canRequestFocus: ownsFocus,
          onKeyEvent: _handleKeyEvent,
          child: built,
        );
      },
      child: widget.child,
    );
  }
}

/// A menu item with a check before it when [checked]; unchecked items keep
/// the check's room, so the labels line up.
class CheckedMenuItem extends StatelessWidget {
  const CheckedMenuItem({
    required this.checked,
    required this.onPressed,
    required this.child,
    super.key,
  });

  final bool checked;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MenuItemButton(
      onPressed: onPressed,
      leadingIcon: SizedBox.square(
        dimension: 14,
        child: checked ? const PixelIcon(PixelGlyph.check, size: 14) : null,
      ),
      child: child,
    );
  }
}

extension MenuControllerToggle on MenuController {
  void toggle() => isOpen ? close() : open();
}
