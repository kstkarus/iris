import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:iris/features/player/domain/entities/player_playback_diagnostics.dart';
import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/features/player/presentation/playback/player_buffer_margin.dart';
import 'package:iris/features/player/presentation/widgets/player_colors.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/utils/byte_size_formatter.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/segmented_bar.dart';

class PlayerPlaybackStatsListenable extends StatelessWidget {
  const PlayerPlaybackStatsListenable({
    required this.listenable,
    this.videoCodec,
    this.audioCodec,
    this.diagnosticsListenable,
    this.isBuffering = false,
    this.bufferMarginState,
    this.detailed = true,
    this.immersive = false,
    super.key,
  });

  final ValueListenable<PlayerPlaybackStats?> listenable;
  final bool detailed;

  /// Drawn like the immersive player's other controls over the video.
  final bool immersive;
  final String? videoCodec;
  final String? audioCodec;
  final ValueListenable<PlayerPlaybackDiagnostics?>? diagnosticsListenable;
  final bool isBuffering;
  final PlayerBufferMarginState? bufferMarginState;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: diagnosticsListenable == null
          ? listenable
          : Listenable.merge([listenable, diagnosticsListenable!]),
      builder: (context, child) {
        // An online stream has no transport stats; its decoder still has
        // something to show.
        final stats = listenable.value;
        final diagnostics = diagnosticsListenable?.value;
        if (stats == null && diagnostics == null && !isBuffering) {
          return const SizedBox.shrink();
        }
        return PlayerPlaybackStatsIndicator(
          stats: stats,
          videoCodec: videoCodec,
          audioCodec: audioCodec,
          diagnostics: diagnostics,
          isBuffering: isBuffering,
          bufferMarginState: bufferMarginState,
          detailed: detailed,
          immersive: immersive,
        );
      },
    );
  }
}

class PlayerPlaybackStatsIndicator extends StatelessWidget {
  const PlayerPlaybackStatsIndicator({
    this.stats,
    this.videoCodec,
    this.audioCodec,
    this.diagnostics,
    this.isBuffering = false,
    this.bufferMarginState,
    this.detailed = true,
    this.immersive = false,
    super.key,
  });

  /// Transport metrics (speed, peers, read-ahead, memory); null for a
  /// stream that has none, which shows the rest.
  final PlayerPlaybackStats? stats;
  final String? videoCodec;
  final String? audioCodec;
  final PlayerPlaybackDiagnostics? diagnostics;
  final bool isBuffering;
  final PlayerBufferMarginState? bufferMarginState;

  /// Also show peers, decoder, output, codecs and memory.
  final bool detailed;

  /// One caption-like readout over the video, with the buffer state in its
  /// bar's colour, instead of chips.
  final bool immersive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textStyle =
        Theme.of(context).textTheme.labelSmall?.copyWith(
          fontFamily: DetailLayout.monoFont,
          color: Colors.white,
          fontWeight: FontWeight.w500,
          height: 1.1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ) ??
        const TextStyle(
          fontFamily: DetailLayout.monoFont,
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          height: 1.1,
          fontFeatures: [FontFeature.tabularFigures()],
        );

    final metrics = _buildMetrics(
      l10n,
    ).where((metric) => detailed || metric.kind.essential).toList();
    if (metrics.isEmpty) {
      return const SizedBox.shrink();
    }
    if (immersive) return _ImmersiveReadout(metrics: metrics);

    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: playerPlateBackground,
          borderRadius: AppRadius.smBorder,
          border: Border.all(color: playerPlateBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final visibleMetrics = _selectVisibleMetrics(
                metrics: metrics,
                constraints: constraints,
                textStyle: textStyle,
              );
              final maxChipWidth = _resolveMaxChipWidth(constraints.maxWidth);

              return Wrap(
                spacing: _chipSpacing,
                runSpacing: _chipRunSpacing,
                children: [
                  for (final metric in visibleMetrics)
                    _MetricChip(
                      metric: metric,
                      textStyle: textStyle,
                      maxWidth: maxChipWidth,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<_PlayerOverlayMetricItem> _buildMetrics(AppLocalizations l10n) {
    final stats = this.stats;
    final items = <_PlayerOverlayMetricItem>[
      if (stats != null && stats.isTorrent) ...[
        _PlayerOverlayMetricItem(
          value: formatTransferRate(l10n, stats.downloadRateBytesPerSecond),
          kind: _Metric.speed,
          tooltip: l10n.playerRuntimeStatsSpeed(
            formatTransferRate(l10n, stats.downloadRateBytesPerSecond),
          ),
        ),
        _PlayerOverlayMetricItem(
          value: stats.activePeers.toString(),
          label: _labelOf(l10n.playerRuntimeStatsPeers('')),
          kind: _Metric.peers,
          tooltip: l10n.playerRuntimeStatsPeers(stats.activePeers.toString()),
        ),
      ],
    ];

    final bufferedWindowProgress = stats == null || !stats.isTorrent
        ? 0.0
        : _resolveBufferedWindowProgress(stats);
    if (stats != null && bufferedWindowProgress > 0) {
      final bufferSufficient =
          (bufferMarginState ?? resolvePlayerBufferMargin(stats)) ==
          PlayerBufferMarginState.sufficient;
      items.add(
        _PlayerOverlayMetricItem(
          value: _formatBufferedWindowProgress(bufferedWindowProgress),
          kind: _Metric.buffer,
          buffer: bufferedWindowProgress,
          warning: !bufferSufficient,
        ),
      );
    }

    final hwdec = _nonBlank(diagnostics?.hwdecCurrent);
    if (hwdec != null) {
      items.add(
        _PlayerOverlayMetricItem(
          value: hwdec,
          label: 'hwdec',
          kind: _Metric.hwdec,
          tooltip: 'hwdec $hwdec',
        ),
      );
    }

    final currentVo = _nonBlank(diagnostics?.currentVo);
    if (currentVo != null) {
      items.add(
        _PlayerOverlayMetricItem(
          value: currentVo,
          label: 'vo',
          kind: _Metric.vo,
          tooltip: 'vo $currentVo',
        ),
      );
    }

    if (_nonBlank(diagnostics?.deband) == 'yes') {
      items.add(
        const _PlayerOverlayMetricItem(
          value: 'on',
          label: 'deband',
          kind: _Metric.deband,
          tooltip: 'deband on',
        ),
      );
    }

    final videoDecoder = _nonBlank(diagnostics?.videoDecoder);
    if (videoDecoder != null) {
      items.add(
        _PlayerOverlayMetricItem(
          value: videoDecoder,
          label: 'dec',
          kind: _Metric.decoder,
          tooltip: _decoderTooltip(diagnostics),
        ),
      );
    }

    final shortVideoCodec = _shortCodec(diagnostics?.videoCodec ?? videoCodec);
    if (shortVideoCodec != null) {
      items.add(
        _PlayerOverlayMetricItem(
          value: shortVideoCodec,
          label: _labelOf(l10n.playerRuntimeStatsVideoCodec('')),
          kind: _Metric.videoCodec,
          tooltip: l10n.playerRuntimeStatsVideoCodec(shortVideoCodec),
        ),
      );
    }

    final shortAudioCodec = _shortCodec(audioCodec);
    if (shortAudioCodec != null) {
      items.add(
        _PlayerOverlayMetricItem(
          value: shortAudioCodec,
          label: _labelOf(l10n.playerRuntimeStatsAudioCodec('')),
          kind: _Metric.audioCodec,
          tooltip: l10n.playerRuntimeStatsAudioCodec(shortAudioCodec),
        ),
      );
    }

    final memory = stats?.appMemoryBytes;
    if (memory != null) {
      final formattedMemory = formatByteSize(l10n, memory, compact: true);
      items.add(
        _PlayerOverlayMetricItem(
          value: formattedMemory,
          label: _labelOf(l10n.playerRuntimeStatsMemory('')),
          kind: _Metric.memory,
          tooltip: l10n.playerRuntimeStatsMemory(formattedMemory),
        ),
      );
    }

    if (isBuffering) {
      items.add(
        _PlayerOverlayMetricItem(
          value: l10n.playerBuffering,
          kind: _Metric.buffering,
          tooltip: l10n.playerBuffering,
        ),
      );
    }

    return items;
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.metric,
    required this.textStyle,
    required this.maxWidth,
  });

  final _PlayerOverlayMetricItem metric;
  final TextStyle textStyle;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final chip = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: metric.warning
              ? _warningColor.withAlpha(0x40)
              : Colors.white.withAlpha(31),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MetricKey(
                metric: metric,
                style: textStyle,
                muted: Colors.white60,
              ),
              Flexible(
                child: Text(
                  metric.value,
                  style: textStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (metric.tooltip == null) {
      return chip;
    }

    return Tooltip(message: metric.tooltip!, child: chip);
  }
}

/// The overlay's metrics, in the order they are shown.
enum _Metric {
  speed(essential: true),
  peers,
  buffer(essential: true),
  hwdec,
  vo,
  deband,
  decoder,
  videoCodec,
  audioCodec,
  memory,
  buffering(essential: true);

  const _Metric({this.essential = false});

  /// Shown also when technical details are off: what a viewer needs to
  /// understand stalls.
  final bool essential;
}

class _PlayerOverlayMetricItem {
  const _PlayerOverlayMetricItem({
    required this.value,
    required this.kind,
    this.label,
    this.buffer,
    this.warning = false,
    this.tooltip,
  });

  final String value;
  final _Metric kind;

  /// A short key before the value, for values that do not name
  /// themselves ("42" peers, "gpu" output). Speed carries its unit and
  /// needs none.
  final String? label;

  /// Fill of the read-ahead window, drawn as a small block bar before the
  /// percentage: it says "buffer" without a word.
  final double? buffer;

  /// The buffer is running short.
  final bool warning;
  final String? tooltip;
}

/// What a metric is: its [label] in muted type, or for the buffer a small
/// block bar, amber when it runs short.
class _MetricKey extends StatelessWidget {
  const _MetricKey({
    required this.metric,
    required this.style,
    required this.muted,
  });

  static const barWidth = 28.0;
  static const gap = 6.0;

  final _PlayerOverlayMetricItem metric;
  final TextStyle? style;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final buffer = metric.buffer;
    final label = metric.label;
    if (buffer != null) {
      return Padding(
        padding: const EdgeInsets.only(right: gap),
        child: SizedBox(
          width: barWidth,
          child: SegmentedBar(
            key: const Key('player_stats_buffer_bar'),
            value: buffer,
            height: 6,
            segment: 4,
            gap: 1,
            color: metric.warning ? _warningColor : Colors.white,
            trackColor: Colors.white24,
          ),
        ),
      );
    }
    if (label == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: gap),
      child: Text(label, style: style?.copyWith(color: muted)),
    );
  }
}

/// Amber for a buffer running short: a warning, not the signal colour.
const _warningColor = Color(0xFFF59E0B);

/// The key of a localised "Key {value}" string, read by formatting it with
/// an empty value, so the key and its tooltip share one translation.
String _labelOf(String formattedWithoutValue) => formattedWithoutValue.trim();

/// Metrics as a quiet caption over the video: no box, so it reads as
/// information next to the buttons rather than as one more button.
class _ImmersiveReadout extends StatelessWidget {
  const _ImmersiveReadout({required this.metrics});

  static const _maxValueWidth = 160.0;
  static const _shadows = [Shadow(color: Colors.black87, blurRadius: 6)];

  final List<_PlayerOverlayMetricItem> metrics;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
      fontFamily: DetailLayout.monoFont,
      color: Colors.white70,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
      shadows: _shadows,
    );
    return IgnorePointer(
      child: Padding(
        key: const Key('player_stats_readout'),
        // Centres the first line on the 48 px back button beside it.
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Wrap(
          spacing: 20,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final metric in metrics)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MetricKey(
                    metric: metric,
                    style: textStyle,
                    muted: Colors.white54,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _maxValueWidth),
                    child: Text(
                      metric.value,
                      style: textStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

List<_PlayerOverlayMetricItem> _selectVisibleMetrics({
  required List<_PlayerOverlayMetricItem> metrics,
  required BoxConstraints constraints,
  required TextStyle textStyle,
}) {
  final maxWidth = constraints.hasBoundedWidth && constraints.maxWidth.isFinite
      ? constraints.maxWidth
      : 280.0;
  if (maxWidth <= 0) {
    return metrics;
  }

  final maxChipWidth = _resolveMaxChipWidth(maxWidth);
  final visible = <_PlayerOverlayMetricItem>[];
  var rowWidth = 0.0;
  var rowCount = 1;

  for (final metric in metrics) {
    final chipWidth = _measureChipWidth(
      metric: metric,
      textStyle: textStyle,
      maxChipWidth: maxChipWidth,
    );
    final projectedWidth = rowWidth == 0
        ? chipWidth
        : rowWidth + _chipSpacing + chipWidth;

    if (projectedWidth <= maxWidth) {
      visible.add(metric);
      rowWidth = projectedWidth;
      continue;
    }

    if (rowCount >= 2) {
      continue;
    }

    visible.add(metric);
    rowCount++;
    rowWidth = chipWidth;
  }

  return visible;
}

double _measureChipWidth({
  required _PlayerOverlayMetricItem metric,
  required TextStyle textStyle,
  required double maxChipWidth,
}) {
  final painter = TextPainter(
    text: TextSpan(text: metric.value, style: textStyle),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout(maxWidth: maxChipWidth);
  final label = metric.label;
  final keyPainter = TextPainter(
    text: TextSpan(text: label ?? '', style: textStyle),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final keyWidth = metric.buffer != null
      ? _MetricKey.barWidth + _MetricKey.gap
      : label == null
      ? 0.0
      : keyPainter.width + _MetricKey.gap;

  final measuredWidth = painter.width + _chipHorizontalPadding + keyWidth;
  painter.dispose();
  keyPainter.dispose();
  return measuredWidth.clamp(_chipMinimumWidth, maxChipWidth);
}

double _resolveMaxChipWidth(double maxWidth) {
  final target = maxWidth * 0.58;
  return math.max(_chipMinimumWidth, math.min(target, _chipMaximumWidth));
}

double _resolveBufferedWindowProgress(PlayerPlaybackStats stats) {
  if (stats.readaheadWindow <= 0 || stats.bufferPieces <= 0) {
    return 0;
  }

  return (stats.bufferPieces / stats.readaheadWindow).clamp(0.0, 1.0);
}

String _formatBufferedWindowProgress(double progress) {
  return '${(progress * 100).round()}%';
}

String? _shortCodec(String? codec) {
  if (codec == null) {
    return null;
  }

  final trimmed = codec.trim();
  if (trimmed.isEmpty) {
    return null;
  }

  final normalized = trimmed.toLowerCase();
  if (normalized.contains('av1') || normalized.contains('av01')) {
    return 'AV1';
  }
  if (normalized.contains('hevc') ||
      normalized.contains('h265') ||
      normalized.contains('h.265') ||
      normalized.contains('x265')) {
    return 'HEVC';
  }
  if (normalized.contains('avc') ||
      normalized.contains('h264') ||
      normalized.contains('h.264') ||
      normalized.contains('x264')) {
    return 'H.264';
  }
  if (normalized.contains('opus')) {
    return 'Opus';
  }
  if (normalized.contains('flac')) {
    return 'FLAC';
  }
  if (normalized.contains('eac3')) {
    return 'E-AC-3';
  }
  if (normalized.contains('ac3')) {
    return 'AC3';
  }
  if (normalized.contains('aac')) {
    return 'AAC';
  }
  if (normalized.contains('dts')) {
    return 'DTS';
  }

  return trimmed;
}

String? _nonBlank(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}

String? _decoderTooltip(PlayerPlaybackDiagnostics? diagnostics) {
  if (diagnostics == null) {
    return null;
  }

  final description = _nonBlank(diagnostics.videoDecoderDescription);
  final decoder = _nonBlank(diagnostics.videoDecoder);
  if (description == null) {
    return decoder == null ? null : 'decoder $decoder';
  }
  if (decoder == null) {
    return description;
  }
  return '$decoder: $description';
}

const _chipSpacing = 6.0;
const _chipRunSpacing = 6.0;
const _chipHorizontalPadding = 14.0;
const _chipMinimumWidth = 58.0;
const _chipMaximumWidth = 132.0;
