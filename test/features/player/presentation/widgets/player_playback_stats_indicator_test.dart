import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/features/player/domain/entities/player_playback_diagnostics.dart';
import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/features/player/presentation/playback/player_buffer_margin.dart';
import 'package:iris/features/player/presentation/widgets/player_playback_stats_indicator.dart';

import '../../../../helpers/test_app.dart';

void main() {
  testWidgets(
    'local files show no transport metrics and retain technical details',
    (tester) async {
      for (final detailed in [false, true]) {
        await tester.pumpWidget(
          _wrap(
            child: PlayerPlaybackStatsIndicator(
              stats: const PlayerPlaybackStats(
                downloadRateBytesPerSecond: 0,
                appMemoryBytes: 268435456,
                activePeers: 0,
                bufferSeconds: 0,
                bufferPieces: 0,
                readaheadWindow: 0,
              ),
              diagnostics: const PlayerPlaybackDiagnostics(
                hwdecCurrent: 'd3d11va',
              ),
              detailed: detailed,
              immersive: true,
            ),
          ),
        );

        expect(find.textContaining('/s'), findsNothing);
        expect(
          find.text('0'),
          findsNothing,
          reason: 'a local file has no peers',
        );
        expect(find.byKey(const Key('player_stats_buffer_bar')), findsNothing);
        expect(find.text('256 MB'), detailed ? findsOneWidget : findsNothing);
        expect(find.text('d3d11va'), detailed ? findsOneWidget : findsNothing);
        expect(
          find.byKey(const Key('player_stats_readout')),
          detailed ? findsOneWidget : findsNothing,
        );
      }
    },
  );

  testWidgets('renders speed and memory when both are available', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        child: const PlayerPlaybackStatsIndicator(
          stats: PlayerPlaybackStats(
            downloadRateBytesPerSecond: 1572864,
            appMemoryBytes: 268435456,
            activePeers: 42,
            bufferSeconds: 18,
            bufferPieces: 24,
            readaheadWindow: 32,
            isTorrent: true,
          ),
        ),
      ),
    );

    expect(find.text('1.5 MB/s'), findsOneWidget);
    expect(find.text('256 MB'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
  });

  testWidgets('draws one readout over the immersive player, with the '
      'buffer state in its bar', (tester) async {
    const stats = PlayerPlaybackStats(
      downloadRateBytesPerSecond: 524288,
      appMemoryBytes: null,
      activePeers: 11,
      bufferSeconds: 4,
      bufferPieces: 6,
      readaheadWindow: 20,
      isTorrent: true,
    );
    await tester.pumpWidget(
      _wrap(
        child: const PlayerPlaybackStatsIndicator(
          stats: stats,
          detailed: false,
          immersive: true,
          bufferMarginState: PlayerBufferMarginState.insufficient,
        ),
      ),
    );

    expect(find.byKey(const Key('player_stats_readout')), findsOneWidget);
    expect(find.text('512 KB/s'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget);
    expect(find.text('11'), findsNothing, reason: 'peers are a detail');
  });

  testWidgets('keeps torrent stats visible when memory is unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        child: const PlayerPlaybackStatsIndicator(
          stats: PlayerPlaybackStats(
            downloadRateBytesPerSecond: 524288,
            appMemoryBytes: null,
            activePeers: 11,
            bufferSeconds: 4,
            bufferPieces: 6,
            readaheadWindow: 20,
            isTorrent: true,
          ),
        ),
      ),
    );

    expect(find.text('512 KB/s'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget);
  });

  testWidgets('renders stats when they appear after the first build', (
    tester,
  ) async {
    final notifier = ValueNotifier<PlayerPlaybackStats?>(null);
    addTearDown(notifier.dispose);

    await tester.pumpWidget(
      _wrap(child: PlayerPlaybackStatsListenable(listenable: notifier)),
    );

    expect(find.textContaining('Speed'), findsNothing);

    notifier.value = const PlayerPlaybackStats(
      downloadRateBytesPerSecond: 1048576,
      appMemoryBytes: 134217728,
      activePeers: 24,
      bufferSeconds: 12,
      bufferPieces: 18,
      readaheadWindow: 30,
      isTorrent: true,
    );
    await tester.pump();

    expect(find.text('1.0 MB/s'), findsOneWidget);
    expect(find.text('128 MB'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
  });

  testWidgets('renders codecs and buffering state when they are available', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        child: const SizedBox(
          width: 900,
          child: PlayerPlaybackStatsIndicator(
            stats: PlayerPlaybackStats(
              downloadRateBytesPerSecond: 1048576,
              appMemoryBytes: 134217728,
              activePeers: 24,
              bufferSeconds: 12,
              bufferPieces: 18,
              readaheadWindow: 30,
              isTorrent: true,
            ),
            videoCodec: 'AV1',
            audioCodec: 'Opus',
            diagnostics: PlayerPlaybackDiagnostics(
              hwdecCurrent: 'mediacodec-copy',
              currentVo: 'gpu',
              videoCodec: 'av1',
              videoDecoder: 'av1_mediacodec',
              videoDecoderDescription: 'Android AV1 hardware decoder',
            ),
            isBuffering: true,
          ),
        ),
      ),
    );

    expect(find.text('AV1'), findsOneWidget);
    expect(find.text('Opus'), findsOneWidget);
    expect(find.text('mediacodec-copy'), findsOneWidget);
    expect(find.text('gpu'), findsOneWidget);
    expect(find.text('av1_mediacodec'), findsOneWidget);
    expect(find.text('Buffering'), findsOneWidget);
  });

  testWidgets('does not overflow on narrow widths', (tester) async {
    await tester.binding.setSurfaceSize(const Size(220, 300));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await tester.pumpWidget(
      _wrap(
        child: const SizedBox(
          width: 160,
          child: PlayerPlaybackStatsIndicator(
            stats: PlayerPlaybackStats(
              downloadRateBytesPerSecond: 1572864,
              appMemoryBytes: 268435456,
              activePeers: 42,
              bufferSeconds: 18,
              bufferPieces: 24,
              readaheadWindow: 32,
              isTorrent: true,
            ),
            videoCodec: 'H.265 / HEVC Main 10',
            audioCodec: 'Opus 5.1 Surround',
            isBuffering: true,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the decoder of a stream without transport stats', (
    tester,
  ) async {
    final diagnostics = ValueNotifier<PlayerPlaybackDiagnostics?>(null);
    addTearDown(diagnostics.dispose);
    final stats = ValueNotifier<PlayerPlaybackStats?>(null);
    addTearDown(stats.dispose);

    await tester.pumpWidget(
      _wrap(
        child: PlayerPlaybackStatsListenable(
          listenable: stats,
          diagnosticsListenable: diagnostics,
        ),
      ),
    );
    expect(find.byType(PlayerPlaybackStatsIndicator), findsNothing);

    diagnostics.value = const PlayerPlaybackDiagnostics(
      hwdecCurrent: 'mediacodec',
      currentVo: 'gpu',
    );
    await tester.pump();

    expect(find.text('mediacodec'), findsOneWidget);
    expect(find.text('gpu'), findsOneWidget);
    // No made-up speed or peers.
    expect(find.textContaining('/s'), findsNothing);
  });

  testWidgets('renders zero-valued live runtime metrics once stats exist', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        child: const PlayerPlaybackStatsIndicator(
          stats: PlayerPlaybackStats(
            downloadRateBytesPerSecond: 0,
            appMemoryBytes: null,
            activePeers: 0,
            bufferSeconds: 0,
            bufferPieces: 0,
            readaheadWindow: 32,
            isTorrent: true,
          ),
        ),
      ),
    );

    expect(find.text('0 B/s'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('shows deband in detailed diagnostics only when mpv enables it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        child: const PlayerPlaybackStatsIndicator(
          diagnostics: PlayerPlaybackDiagnostics(
            hwdecCurrent: 'mediacodec-copy',
            currentVo: 'gpu',
            deband: 'yes',
          ),
          detailed: true,
          immersive: true,
        ),
      ),
    );
    expect(find.text('deband'), findsOneWidget);
    expect(find.text('on'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        child: const PlayerPlaybackStatsIndicator(
          diagnostics: PlayerPlaybackDiagnostics(
            hwdecCurrent: 'mediacodec-copy',
            currentVo: 'gpu',
          ),
          detailed: true,
          immersive: true,
        ),
      ),
    );
    expect(find.text('deband'), findsNothing);
  });
}

Widget _wrap({required Widget child}) {
  return testApp(Scaffold(body: Center(child: child)));
}
