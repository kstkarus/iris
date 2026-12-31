import 'dart:async';
import 'dart:developer' as developer;

import 'package:iris/features/downloads/domain/entities/download_item.dart';
import 'package:iris/features/downloads/domain/entities/download_status.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';
import 'package:iris/features/player/domain/downloaded_player_source.dart';
import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/prepared_player_source.dart';
import 'package:iris/features/player/domain/repositories/player_repository.dart';
import 'package:iris/shared/torrent/preparation_cancelled_exception.dart';

/// One player's release. Opens a streaming session only when a file needs it.
class ReleasePlayerRepository implements PlayerRepository {
  ReleasePlayerRepository({
    required String magnet,
    required PlayerRepository player,
    required DownloadsRepository downloads,
    String animeId = '',
    bool preferLocalRelease = false,
  }) : _magnet = magnet,
       _player = player,
       _downloads = downloads,
       _animeId = animeId,
       _preferLocalRelease = preferLocalRelease;

  final String _magnet;
  final PlayerRepository _player;
  final DownloadsRepository _downloads;
  final String _animeId;
  bool _preferLocalRelease;
  String? _localSessionId;
  int? _sharedLocalFileIndex;
  String? _streamingSessionId;

  @override
  Stream<PlayerLaunchUpdate> startPlayback({
    required String sessionId,
    required int fileIndex,
  }) {
    final cancelled = Completer<void>();
    StreamSubscription<PlayerLaunchUpdate>? stream;
    late final StreamController<PlayerLaunchUpdate> updates;

    Future<void> launch() async {
      try {
        if (_localSessionId != null) {
          final local = await _completedLocalSessionFile(
            fileIndex,
            cancelled.future,
          );
          if (cancelled.isCompleted) return;
          if (local == null) {
            updates.add(const PlayerLaunchFailureUpdate());
            unawaited(updates.close());
            return;
          }
          updates.add(
            PlayerLaunchReadyUpdate(
              PlayerSession(
                sessionId: _localSessionId!,
                streamUrl: local.localPath,
              ),
            ),
          );
          unawaited(updates.close());
          return;
        }

        if (_preferLocalRelease) {
          final resumed = await _resumeLocalSource(fileIndex, cancelled.future);
          if (cancelled.isCompleted) return;
          if (resumed != null) {
            _preferLocalRelease = false;
            _localSessionId = resumed.source.sessionId;
            _sharedLocalFileIndex = resumed.sharedFileIndex;
            updates.add(PlayerLaunchSourcePreparedUpdate(resumed.source.files));
            updates.add(
              PlayerLaunchReadyUpdate(
                PlayerSession(
                  sessionId: resumed.source.sessionId,
                  streamUrl: resumed.file.localPath,
                ),
              ),
            );
            unawaited(updates.close());
            return;
          }
        } else {
          final local = await _completedFile(fileIndex, cancelled.future);
          if (cancelled.isCompleted) return;
          if (local != null) {
            // A local episode frees the torrent so its other downloads can run.
            await disposePlayback(sessionId: sessionId);
            if (cancelled.isCompleted) return;
            updates.add(
              PlayerLaunchReadyUpdate(
                PlayerSession(sessionId: local.id, streamUrl: local.localPath),
              ),
            );
            unawaited(updates.close());
            return;
          }
        }

        var streamingId = _streamingSessionId;
        if (streamingId == null) {
          final prepared = await _player.prepareSource(
            magnet: _magnet,
            cancelled: cancelled.future,
          );
          if (cancelled.isCompleted) {
            await _player.disposePlayback(sessionId: prepared.sessionId);
            return;
          }
          if (!prepared.files.any((file) => file.index == fileIndex)) {
            await _player.disposePlayback(sessionId: prepared.sessionId);
            if (cancelled.isCompleted) return;
            updates.add(
              const PlayerLaunchFailureUpdate(
                reason: PlayerLaunchFailureReason.episodeNotFound,
              ),
            );
            unawaited(updates.close());
            return;
          }
          _preferLocalRelease = false;
          _streamingSessionId = streamingId = prepared.sessionId;
          updates.add(PlayerLaunchSourcePreparedUpdate(prepared.files));
        }
        stream = _player
            .startPlayback(sessionId: streamingId, fileIndex: fileIndex)
            .listen(
              updates.add,
              onError: updates.addError,
              onDone: () => unawaited(updates.close()),
            );
      } on Object catch (error, stackTrace) {
        if (cancelled.isCompleted) return;
        updates.addError(error, stackTrace);
        unawaited(updates.close());
      }
    }

    updates = StreamController<PlayerLaunchUpdate>(
      onListen: () => unawaited(launch()),
      onCancel: () async {
        if (!cancelled.isCompleted) cancelled.complete();
        await stream?.cancel();
      },
    );
    return updates.stream;
  }

  Future<
    ({DownloadItem file, PreparedPlayerSource source, int? sharedFileIndex})?
  >
  _resumeLocalSource(int index, Future<void> cancelled) async {
    try {
      final items = await unlessCancelled(
        _downloads.watchSourceDownloads(magnet: _magnet).first,
        cancelled,
      );
      final item = items[index];
      if (item?.status != DownloadStatus.completed) return null;
      final verified = await unlessCancelled(
        _downloads.findCompletedById(id: item!.id),
        cancelled,
      );
      if (verified == null) return null;
      final source = downloadedPlayerSource(
        items.values.toList(),
        _magnet,
        animeId: _animeId,
        preferredFileIndex: index,
      );
      if (source == null) return null;
      return (
        file: verified,
        source: source,
        sharedFileIndex: item.animeId == _animeId ? null : index,
      );
    } on PreparationCancelledException {
      return null;
    } on Object catch (error, stackTrace) {
      developer.log(
        'Unable to resume the completed download.',
        name: 'iris.player.release',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<DownloadItem?> _completedLocalSessionFile(
    int index,
    Future<void> cancelled,
  ) async {
    try {
      final items = await unlessCancelled(
        _downloads.watchSourceDownloads(magnet: _magnet).first,
        cancelled,
      );
      final item = items[index];
      if (item == null || item.status != DownloadStatus.completed) return null;
      final allowed =
          item.animeId == _animeId ||
          (_sharedLocalFileIndex == index && !item.isOnline);
      if (!allowed) return null;
      final verified = await unlessCancelled(
        _downloads.findCompletedById(id: item.id),
        cancelled,
      );
      if (verified == null ||
          verified.status != DownloadStatus.completed ||
          verified.fileIndex != index ||
          !(verified.animeId == _animeId ||
              (_sharedLocalFileIndex == index && !verified.isOnline))) {
        return null;
      }
      return verified;
    } on PreparationCancelledException {
      return null;
    } on Object catch (error, stackTrace) {
      developer.log(
        'Unable to verify the local episode copy.',
        name: 'iris.player.release',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<DownloadItem?> _completedFile(
    int index,
    Future<void> cancelled,
  ) async {
    try {
      final items = await unlessCancelled(
        _downloads.watchSourceDownloads(magnet: _magnet).first,
        cancelled,
      );
      final item = items[index];
      if (item?.status != DownloadStatus.completed) return null;
      return await unlessCancelled(
        _downloads.findCompletedById(id: item!.id),
        cancelled,
      );
    } on PreparationCancelledException {
      return null;
    } on Object catch (error, stackTrace) {
      developer.log(
        'Unable to check for a completed local copy.',
        name: 'iris.player.release',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  @override
  Future<void> stopPlayback({required String sessionId}) async {
    final streamingId = _streamingSessionId;
    if (streamingId != null) {
      await _player.stopPlayback(sessionId: streamingId);
    }
  }

  @override
  Future<void> disposePlayback({required String sessionId}) async {
    final streamingId = _streamingSessionId;
    _streamingSessionId = null;
    if (streamingId != null) {
      await _player.disposePlayback(sessionId: streamingId);
    }
  }

  @override
  Future<PreparedPlayerSource> prepareSource({
    required String magnet,
    Future<void>? cancelled,
  }) => _player.prepareSource(magnet: magnet, cancelled: cancelled);

  @override
  Future<PlayerSession?> renewSession(
    PlayerSession session, {
    PlayerSessionRenewalReason reason = PlayerSessionRenewalReason.refreshLink,
    String? server,
  }) => _player.renewSession(session, reason: reason, server: server);

  @override
  Stream<PlayerPlaybackStats> watchPlaybackStats({required String sessionId}) =>
      _player.watchPlaybackStats(sessionId: sessionId);
}
