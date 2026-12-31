import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/utils/byte_size_formatter.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/dither_switcher.dart';
import 'package:iris/shared/widgets/pixel_separated_text.dart';

export 'package:iris/shared/widgets/block_runner.dart';

/// What the wait is, and after a few seconds of it, whether anything is
/// arriving: download speed and peers (for torrents) or a slow-server hint
/// (for online streams).
class PlayerWaitLabel extends StatefulWidget {
  const PlayerWaitLabel({
    required this.label,
    required this.style,
    this.stats,
    this.slowHint,
    super.key,
  });

  final String label;
  final TextStyle? style;

  /// The torrent's numbers; null where they would not explain the wait.
  final ValueListenable<PlayerPlaybackStats?>? stats;

  /// Calm note shown after [slowHintDelay] when there are no transport stats
  /// to display (for example, an online server taking unusually long).
  final String? slowHint;

  /// Short waits stay quiet; numbers matter once the wait feels long.
  static const statsDelay = Duration(seconds: 5);

  /// Online streams show a gentle note when startup drags past this mark.
  static const slowHintDelay = Duration(seconds: 10);

  @override
  State<PlayerWaitLabel> createState() => _PlayerWaitLabelState();
}

class _PlayerWaitLabelState extends State<PlayerWaitLabel> {
  Timer? _statsTimer;
  Timer? _slowHintTimer;
  bool _showStats = false;
  bool _showSlowHint = false;

  @override
  void initState() {
    super.initState();
    _statsTimer = Timer(PlayerWaitLabel.statsDelay, () {
      if (mounted) setState(() => _showStats = true);
    });
    _slowHintTimer = Timer(PlayerWaitLabel.slowHintDelay, () {
      if (mounted) setState(() => _showSlowHint = true);
    });
  }

  @override
  void dispose() {
    _statsTimer?.cancel();
    _slowHintTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stats = widget.stats;
    final slowHint = widget.slowHint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DitherSwitcher(
          key: const Key('player_startup_label'),
          duration: const Duration(milliseconds: 300),
          child: Text(
            widget.label,
            key: ValueKey(widget.label),
            style: widget.style?.copyWith(fontFamily: DetailLayout.sansFont),
          ),
        ),
        if (stats != null &&
            (_showStats || (_showSlowHint && slowHint != null)))
          ValueListenableBuilder<PlayerPlaybackStats?>(
            valueListenable: stats,
            builder: (context, value, _) {
              final line = _showStats
                  ? _statsLine(AppLocalizations.of(context), value)
                  : null;
              if (line != null) {
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PixelSeparatedText(
                    line,
                    key: const Key('player_wait_stats'),
                    style: DetailLayout.monoTelemetryStyle(
                      widget.style?.copyWith(
                        color: widget.style?.color?.withValues(alpha: 0.7),
                        fontSize: (widget.style?.fontSize ?? 14) * 0.85,
                      ),
                    ),
                  ),
                );
              }
              if (_showSlowHint && slowHint != null) {
                return _buildSlowHint(slowHint);
              }
              return const SizedBox.shrink();
            },
          )
        else if (_showSlowHint && slowHint != null)
          _buildSlowHint(slowHint),
      ],
    );
  }

  Widget _buildSlowHint(String hint) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Text(
          hint,
          key: const Key('player_wait_slow_hint'),
          textAlign: TextAlign.center,
          style: widget.style?.copyWith(
            fontFamily: DetailLayout.sansFont,
            color: widget.style?.color?.withValues(alpha: 0.72),
            fontSize: (widget.style?.fontSize ?? 14) * 0.82,
          ),
        ),
      ),
    );
  }
}

/// "2.4 MB/s · 12 peers". A torrent that moves nothing says it has no peers
/// yet, which is why it waits; a local file reports zeros too and says
/// nothing.
String? _statsLine(AppLocalizations l10n, PlayerPlaybackStats? stats) {
  if (stats == null) return null;
  final rate = stats.downloadRateBytesPerSecond;
  final peers = stats.activePeers;
  if (rate <= 0 && peers <= 0) {
    return stats.isTorrent ? l10n.playerWaitNoPeers : null;
  }
  return [
    formatTransferRate(l10n, rate),
    l10n.playerWaitPeers(peers),
  ].join(' · ');
}
