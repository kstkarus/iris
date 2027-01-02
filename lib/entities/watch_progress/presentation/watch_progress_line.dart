import 'package:flutter/material.dart';

import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/utils/duration_formatter.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/segmented_bar.dart';

/// "Stopped at 12:34 of 24:00" under a block bar in the signal colour, or
/// a quiet "Watched" mark once the file is done: a list of watched files
/// should not read as a wall of full bars.
class WatchProgressLine extends StatelessWidget {
  const WatchProgressLine({
    required this.progress,
    this.showBar = true,
    this.timesOnly = false,
    this.style,
    super.key,
  });

  /// Bars stop growing here, so a wide row keeps a readable bar.
  static const maxWidth = 360.0;

  final WatchProgress progress;

  /// False where the same file's bar is already on screen, so the text is
  /// all that is left to say.
  final bool showBar;

  /// "12:34 / 24:00" without "Stopped at", where the list's heading already
  /// says what the times are.
  final bool timesOnly;

  /// Optional override for the progress text style.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final style = (this.style ?? theme.textTheme.bodySmall);

    if (progress.isFinished) {
      return Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PixelIcon(
            PixelGlyph.check,
            size: 14,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          Text(l10n.watchProgressWatched, style: style),
        ],
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showBar) ...[
            ExcludeSemantics(
              child: SegmentedBar(
                value: progress.fraction,
                height: 4,
                segment: 6,
                trackColor: DetailLayout.progressTrackColor(theme.colorScheme),
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (timesOnly)
            Text(
              '${formatPlaybackPosition(progress.position)} / '
              '${formatPlaybackPosition(progress.duration)}',
              style: style?.copyWith(
                fontFamily: DetailLayout.monoFont,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            )
          else
            MixedDataText(
              l10n.watchProgressStoppedAt(
                formatPlaybackPosition(progress.position),
                formatPlaybackPosition(progress.duration),
              ),
              sansStyle: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }
}
