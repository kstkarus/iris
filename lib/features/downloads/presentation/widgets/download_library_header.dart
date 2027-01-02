import 'package:flutter/material.dart';

import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/pixel_separated_text.dart';

class DownloadLibraryHeader extends StatelessWidget {
  const DownloadLibraryHeader({
    required this.queueCount,
    required this.showQueue,
    required this.onFiles,
    this.hasActive = false,
    this.hasFailed = false,
    this.onQueue,
    super.key,
  });

  final int queueCount;
  final bool showQueue;
  final bool hasActive;
  final bool hasFailed;
  final VoidCallback? onQueue;
  final VoidCallback onFiles;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final indicatorColor = hasFailed
        ? scheme.error
        : hasActive
        ? scheme.tertiary
        : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < 328 ||
            MediaQuery.textScalerOf(context).scale(16) > 22;
        final queueLabel = queueCount > 0
            ? l10n.downloadQueueCount(queueCount)
            : l10n.downloadQueueButton;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.navigationDownloads,
                    key: const Key('download_library_heading'),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
              if (showQueue)
                TextButton(
                  key: const Key('download_queue_open'),
                  onPressed: onQueue,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: compact
                      ? Tooltip(
                          message: queueLabel,
                          child: Semantics(
                            label: queueLabel,
                            excludeSemantics: true,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PixelIcon(
                                  PixelGlyph.download,
                                  size: 14,
                                  color: indicatorColor,
                                ),
                                if (queueCount > 0) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '$queueCount',
                                    style: const TextStyle(
                                      fontFamily: DetailLayout.monoFont,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (hasFailed) ...[
                              PixelIcon(
                                PixelGlyph.close,
                                size: 10,
                                color: scheme.error,
                              ),
                              const SizedBox(width: 8),
                            ] else if (hasActive) ...[
                              SizedBox.square(
                                dimension: 6,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: scheme.tertiary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            PixelSeparatedText(queueLabel),
                          ],
                        ),
                ),
              if (compact)
                IconButton(
                  key: const Key('download_files_open'),
                  tooltip: l10n.downloadFilesTitle,
                  onPressed: onFiles,
                  icon: const PixelIcon(PixelGlyph.file, size: 18),
                )
              else
                Padding(
                  padding: EdgeInsets.only(left: showQueue ? 12 : 0),
                  child: TextButton(
                    key: const Key('download_files_open'),
                    onPressed: onFiles,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(l10n.downloadFilesButton),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
