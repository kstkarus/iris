import 'package:flutter/material.dart';

import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/widgets/detail_layout.dart';

/// One option of a [SegmentedChoice].
class SegmentedOption<T> {
  const SegmentedOption({
    required this.value,
    required this.label,
    this.text,
    this.textStyle,
    this.leading,
  });

  final T value;

  /// What the option is called; screen readers read it, and it is shown
  /// unless [text] stands in for it.
  final String label;

  /// Shown instead of [label], such as a sample of a text size.
  final String? text;
  final TextStyle? textStyle;

  /// Drawn before the text, such as a colour swatch.
  final Widget? leading;
}

/// A row of square cells for a choice of one, such as a size or a colour:
/// the chosen cell is filled, and the fill slides to a new choice.
///
/// It reads as one control, unlike a list of check boxes, so a choice of one
/// and a choice of several do not look alike.
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({
    required this.options,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  static const _height = 44.0;
  static const _inset = 2.0;
  static const _slide = Duration(milliseconds: 220);
  static const horizontalCellPadding = 4.0;

  static TextStyle labelStyle(ThemeData theme) =>
      (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
        fontSize: 13,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  final List<SegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final textStyle = labelStyle(Theme.of(context));
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _slide;
    final index = options.indexWhere((option) => option.value == selected);
    final onSelected = this.onSelected;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? scheme.onSurface.withValues(alpha: 0.04)
            : scheme.surfaceContainer,
        borderRadius: AppRadius.smBorder,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cellWidth = constraints.maxWidth / options.length;
            return IntrinsicHeight(
              child: Stack(
                children: [
                  for (var divider = 1; divider < options.length; divider++)
                    if (divider != index && divider != index + 1)
                      Positioned(
                        left: divider * cellWidth - 0.5,
                        top: 8,
                        bottom: 8,
                        width: 1,
                        child: ColoredBox(
                          color: DetailLayout.subtleRuleColor(scheme),
                        ),
                      ),
                  if (index >= 0)
                    AnimatedPositioned(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      left: index * cellWidth,
                      top: 0,
                      bottom: 0,
                      width: cellWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: AppRadius.xsBorder,
                          color: onSelected == null
                              ? scheme.onSurface.withValues(alpha: 0.12)
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                  Material(
                    type: MaterialType.transparency,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final option in options)
                          Expanded(
                            child: _Cell(
                              option: option,
                              selected: option.value == selected,
                              height: _height - _inset * 2,
                              duration: duration,
                              textStyle: textStyle,
                              onTap: onSelected == null
                                  ? null
                                  : () {
                                      if (option.value != selected) {
                                        AppHaptics.selection();
                                      }
                                      onSelected(option.value);
                                    },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Cell<T> extends StatelessWidget {
  const _Cell({
    required this.option,
    required this.selected,
    required this.height,
    required this.duration,
    required this.textStyle,
    required this.onTap,
  });

  final SegmentedOption<T> option;
  final bool selected;
  final double height;
  final Duration duration;
  final TextStyle? textStyle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final leading = option.leading;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: option.label,
      child: InkWell(
        borderRadius: AppRadius.xsBorder,
        mouseCursor: onTap != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: SegmentedChoice.horizontalCellPadding,
              vertical: 6,
            ),
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: duration,
                curve: Curves.easeOutCubic,
                style: (textStyle ?? const TextStyle())
                    .merge(option.textStyle)
                    .copyWith(
                      color: onTap == null
                          ? scheme.onSurface.withValues(alpha: 0.38)
                          : selected
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                    ),
                // The label above names it; a sample like "Aa" would not.
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (leading != null) ...[
                        leading,
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          option.text ?? option.label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
