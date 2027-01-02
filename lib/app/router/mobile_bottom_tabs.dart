import 'package:flutter/material.dart';

import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/widgets/signal_badge.dart';

/// Bottom navigation bar used on compact phone widths.
class MobileBottomTabs extends StatelessWidget {
  const MobileBottomTabs({
    required this.labels,
    required this.selectedIndex,
    required this.signalIndex,
    required this.downloadsSignalLabel,
    required this.downloadsSignalKey,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selectedIndex;
  final int? signalIndex;
  final String downloadsSignalLabel;
  final Key downloadsSignalKey;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final markerDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);

    final dark = scheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? scheme.surfaceContainerLow
            : scheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 56,
            child: Stack(
              children: [
                Row(
                  children: [
                    for (var index = 0; index < labels.length; index++)
                      Expanded(
                        child: _BottomTab(
                          label: labels[index],
                          selected: index == selectedIndex,
                          signal: index == signalIndex,
                          signalLabel: index == signalIndex
                              ? downloadsSignalLabel
                              : null,
                          signalKey: index == signalIndex
                              ? downloadsSignalKey
                              : null,
                          onTap: () => onSelected(index),
                        ),
                      ),
                  ],
                ),
                // One indicator that travels to the chosen tab.
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: AnimatedAlign(
                      duration: markerDuration,
                      curve: Curves.easeOutCubic,
                      alignment: AlignmentDirectional(
                        labels.length < 2
                            ? 0
                            : -1 + 2 * selectedIndex / (labels.length - 1),
                        -1,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / labels.length,
                        child: Container(height: 2, color: scheme.onSurface),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomTab extends StatelessWidget {
  const _BottomTab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.signal = false,
    this.signalLabel,
    this.signalKey,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool signal;
  final String? signalLabel;
  final Key? signalKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semanticLabel = signal && signalLabel != null
        ? '$label, $signalLabel'
        : null;
    return Semantics(
      selected: selected,
      button: true,
      label: semanticLabel,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: () {
          if (!selected) AppHaptics.selection();
          onTap();
        },
        child: Column(
          children: [
            const SizedBox(height: 2),
            Expanded(
              child: Center(
                // Very large text shrinks a label that would not fit, a
                // little, rather than cutting the word off; at usual sizes
                // every label fits as it is.
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SignalBadge(
                      visible: signal,
                      size: 5,
                      top: -1,
                      end: -8,
                      dotKey: signalKey,
                      child: ExcludeSemantics(
                        excluding: semanticLabel != null,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: selected
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
