import 'package:flutter/material.dart';

import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/focusable_list_row.dart';

/// A square toggle row matching the app's monochrome editorial geometry.
///
/// Uses an inverse filled track when on (like [SegmentedChoice]) and a hollow
/// hairline track when off, keeping [ColorScheme.tertiary] reserved for live
/// playback and download states.
class PlayerSwitchTile extends StatelessWidget {
  const PlayerSwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    super.key,
  });

  static const _trackWidth = 42.0;
  static const _trackHeight = 22.0;
  static const _thumbSize = 14.0;
  static const _trackPadding = 3.0;
  static const _animation = Duration(milliseconds: 160);

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  void _toggle() {
    AppHaptics.selection();
    onChanged(!value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final anim = motionDuration(context, _animation);
    return Semantics(
      toggled: value,
      enabled: true,
      label: title,
      hint: subtitle,
      child: FocusableListRow(
        onTap: _toggle,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  AnimatedContainer(
                    duration: anim,
                    curve: Curves.easeOutCubic,
                    width: _trackWidth,
                    height: _trackHeight,
                    padding: const EdgeInsets.all(_trackPadding),
                    decoration: BoxDecoration(
                      color: value ? scheme.onSurface : Colors.transparent,
                      borderRadius: AppRadius.fullBorder,
                      border: Border.all(
                        color: value ? scheme.onSurface : scheme.outline,
                      ),
                    ),
                    child: AnimatedAlign(
                      duration: anim,
                      curve: Curves.easeOutCubic,
                      alignment: value
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: AnimatedContainer(
                        duration: anim,
                        curve: Curves.easeOutCubic,
                        width: _thumbSize,
                        height: _thumbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: value
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
