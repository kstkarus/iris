import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/prepared_player_source.dart';

/// Why the player asks a backend for another [PlayerSession] for the current
/// file.
enum PlayerSessionRenewalReason {
  /// Refresh the stream link from the server (for example, an expired URL).
  refreshLink,

  /// The active stream failed to start or dropped; prefer an untried mirror or
  /// server for this episode before refreshing links.
  streamFailed,

  /// The viewer changed quality or server; reuse the episode's fresh stream
  /// list when available without another network round-trip.
  switchStream,
}

abstract interface class PlayerRepository {
  /// [cancelled] completes when the caller no longer wants the source; the
  /// preparation then stops and releases what it holds.
  Future<PreparedPlayerSource> prepareSource({
    required String magnet,
    Future<void>? cancelled,
  });

  Stream<PlayerLaunchUpdate> startPlayback({
    required String sessionId,
    required int fileIndex,
  });

  /// Another or fresh link to the file [session] plays, when its backend can
  /// issue one: online video servers issue expiring links and multiple
  /// qualities or mirrors. Null when this backend's links never change (a
  /// torrent's local stream, a download).
  Future<PlayerSession?> renewSession(
    PlayerSession session, {
    PlayerSessionRenewalReason reason = PlayerSessionRenewalReason.refreshLink,
    String? server,
  });

  Stream<PlayerPlaybackStats> watchPlaybackStats({required String sessionId});

  /// Stops the current file's stream but keeps the torrent, so another
  /// file of it can be played next.
  Future<void> stopPlayback({required String sessionId});

  Future<void> disposePlayback({required String sessionId});
}
