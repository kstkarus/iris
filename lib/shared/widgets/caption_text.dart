import 'package:flutter/material.dart';

import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/pixel_separated_text.dart';

/// A small upper-case caption: `labelSmall`, muted unless given a [color].
class CaptionText extends StatelessWidget {
  const CaptionText(this.text, {this.color, this.tabular = false, super.key});

  final String text;
  final Color? color;

  /// Figures of one width, so numbers line up from row to row.
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PixelSeparatedText(
      text.toUpperCase(),
      style: theme.textTheme.labelSmall?.copyWith(
        fontFamily: tabular ? DetailLayout.monoFont : null,
        color: color ?? theme.colorScheme.onSurfaceVariant,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      ),
    );
  }
}
