import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:iris/features/downloads/domain/entities/download_status.dart';
import 'package:iris/features/player/data/repositories/release_player_repository.dart';
import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/player_video_file.dart';
import 'package:iris/features/player/domain/entities/prepared_player_source.dart';

import '../../../../helpers/fake_player_repository.dart';
import '../../player_source_test_fixtures.dart';

void main() {
  test(
    'Next can move between local files and one shared streaming session',
    () async {
      final downloads = ReleaseDownloadsFixture(
        files: testReleaseFiles(4),
        downloads: [
          testReleaseDownload(1, DownloadStatus.completed),
          testReleaseDownload(4, DownloadStatus.completed),
        ],
      );
      addTearDown(downloads.closeFixture);
      final player = _StreamingRepository();
      final release = ReleasePlayerRepository(
        magnet: testReleaseLink,
        player: player,
        downloads: downloads,
      );

      Future<PlayerSession> play(int index) async {
        final updates = await release
            .startPlayback(sessionId: 'release', fileIndex: index)
            .toList();
        return (updates.last as PlayerLaunchReadyUpdate).session;
      }

      expect((await play(1)).streamUrl, 'local/episode-1.mkv');
      expect(player.preparations, 0);
      expect(player.startedFileIndices, isEmpty);

      expect((await play(2)).streamUrl, 'http://example.test/2');
      await release.stopPlayback(sessionId: 'release');
      expect((await play(3)).streamUrl, 'http://example.test/3');
      await release.stopPlayback(sessionId: 'release');
      expect(player.preparations, 1);
      expect(player.stopped, ['remote', 'remote']);

      expect((await play(4)).streamUrl, 'local/episode-4.mkv');
      expect(player.startedFileIndices, [2, 3]);
      expect(player.disposedSessionIds, ['remote']);
      await release.disposePlayback(sessionId: 'download-4');
      expect(player.disposedSessionIds, ['remote']);
    },
  );

  test('a completed item whose file is gone falls back to streaming', () async {
    final downloads = ReleaseDownloadsFixture(
      files: testReleaseFiles(2),
      downloads: [testReleaseDownload(1, DownloadStatus.completed)],
    )..filesMissingOnDisk.add(1);
    addTearDown(downloads.closeFixture);
    final player = _StreamingRepository();
    final release = ReleasePlayerRepository(
      magnet: testReleaseLink,
      player: player,
      downloads: downloads,
    );
    final updates = await release
        .startPlayback(sessionId: 'release', fileIndex: 1)
        .toList();
    final ready = updates.last as PlayerLaunchReadyUpdate;
    expect(ready.session.streamUrl, 'http://example.test/1');
    await release.disposePlayback(sessionId: ready.session.sessionId);
    expect(player.disposedSessionIds, ['remote']);
  });

  test('cancelling a launch disposes a late streaming session once', () async {
    final downloads = ReleaseDownloadsFixture(files: testReleaseFiles(2));
    addTearDown(downloads.closeFixture);
    final player = _StreamingRepository()
      ..deferred = Completer<PreparedPlayerSource>();
    final release = ReleasePlayerRepository(
      magnet: testReleaseLink,
      player: player,
      downloads: downloads,
    );
    final updates = <PlayerLaunchUpdate>[];
    final launch = release
        .startPlayback(sessionId: 'release', fileIndex: 2)
        .listen(updates.add);
    final cancellation = await player.preparing.future;
    await launch.cancel();
    await cancellation.future;
    await release.disposePlayback(sessionId: 'release');
    player.deferred!.complete(
      const PreparedPlayerSource(sessionId: 'late', files: []),
    );
    await player.disposed.future;
    expect(updates, isEmpty);
    expect(player.startedFileIndices, isEmpty);
    expect(player.disposedSessionIds, ['late']);
  });

  test(
    'direct resume plays a shared local copy and keeps Next local to the active title',
    () async {
      final downloads = ReleaseDownloadsFixture(
        files: testReleaseFiles(4),
        downloads: [
          for (final (index, animeId) in [
            (1, 'other'),
            (2, 'other'),
            (3, '52991'),
          ])
            testReleaseDownload(
              index,
              DownloadStatus.completed,
              animeId: animeId,
              magnet: testReleaseMagnet,
            ),
        ],
      );
      addTearDown(downloads.closeFixture);
      final player = _StreamingRepository();
      final release = ReleasePlayerRepository(
        magnet: testReleaseMagnet,
        animeId: '52991',
        preferLocalRelease: true,
        player: player,
        downloads: downloads,
      );

      final firstUpdates = await release
          .startPlayback(sessionId: 'release', fileIndex: 1)
          .toList();
      expect(firstUpdates, hasLength(2));
      final prepared = firstUpdates[0] as PlayerLaunchSourcePreparedUpdate;
      expect(prepared.files.map((file) => file.index), [1, 3]);
      final ready = firstUpdates[1] as PlayerLaunchReadyUpdate;
      expect(ready.session.streamUrl, 'local/episode-1.mkv');
      expect(player.preparations, 0);

      // Next plays the active title's local file without touching streaming.
      final next = await release
          .startPlayback(sessionId: 'release', fileIndex: 3)
          .single;
      expect(
        (next as PlayerLaunchReadyUpdate).session.streamUrl,
        'local/episode-3.mkv',
      );
      expect(player.preparations, 0);

      // Other title's file or a deleted file fails instead of streaming.
      final disallowed = await release
          .startPlayback(sessionId: 'release', fileIndex: 2)
          .single;
      expect(disallowed, const PlayerLaunchFailureUpdate());
      downloads.filesMissingOnDisk.add(3);
      final deleted = await release
          .startPlayback(sessionId: 'release', fileIndex: 3)
          .single;
      expect(deleted, const PlayerLaunchFailureUpdate());
      expect(player.preparations, 0);
    },
  );

  test(
    'direct resume with a missing local file prepares the full release once and emits its files',
    () async {
      final downloads = ReleaseDownloadsFixture(
        files: testReleaseFiles(3),
        downloads: [testReleaseDownload(1, DownloadStatus.completed)],
      )..filesMissingOnDisk.add(1);
      addTearDown(downloads.closeFixture);
      final remoteFiles = [
        for (var i = 1; i <= 3; i++)
          PlayerVideoFile(index: i, name: 'ep-$i.mkv', size: 0, extension: ''),
      ];
      final player = _StreamingRepository(preparedFiles: remoteFiles);
      final release = ReleasePlayerRepository(
        magnet: testReleaseLink,
        animeId: '52991',
        preferLocalRelease: true,
        player: player,
        downloads: downloads,
      );

      final updates = await release
          .startPlayback(sessionId: 'release', fileIndex: 1)
          .toList();
      expect(updates, [
        PlayerLaunchSourcePreparedUpdate(remoteFiles),
        const PlayerLaunchReadyUpdate(
          PlayerSession(
            sessionId: 'remote',
            streamUrl: 'http://example.test/1',
          ),
        ),
      ]);
      expect(player.preparations, 1);

      final next = await release
          .startPlayback(sessionId: 'release', fileIndex: 2)
          .single;
      expect(
        (next as PlayerLaunchReadyUpdate).session.streamUrl,
        'http://example.test/2',
      );
      expect(player.preparations, 1);
    },
  );

  test(
    'direct resume fails with episodeNotFound and disposes the session when the episode is missing',
    () async {
      final downloads = ReleaseDownloadsFixture(files: testReleaseFiles(2));
      addTearDown(downloads.closeFixture);
      final remoteFiles = [
        const PlayerVideoFile(
          index: 1,
          name: 'ep-1.mkv',
          size: 0,
          extension: '',
        ),
        const PlayerVideoFile(
          index: 2,
          name: 'ep-2.mkv',
          size: 0,
          extension: '',
        ),
      ];
      final player = _StreamingRepository(preparedFiles: remoteFiles);
      final release = ReleasePlayerRepository(
        magnet: testReleaseLink,
        animeId: '52991',
        preferLocalRelease: true,
        player: player,
        downloads: downloads,
      );

      final update = await release
          .startPlayback(sessionId: 'release', fileIndex: 99)
          .single;
      expect(
        update,
        const PlayerLaunchFailureUpdate(
          reason: PlayerLaunchFailureReason.episodeNotFound,
        ),
      );
      expect(player.disposedSessionIds, ['remote']);
      expect(player.startedFileIndices, isEmpty);
    },
  );

  test(
    'empty prepared release disposes the session and emits episodeNotFound without caching',
    () async {
      final downloads = ReleaseDownloadsFixture(files: const []);
      addTearDown(downloads.closeFixture);
      final player = _StreamingRepository(preparedFiles: const []);
      final release = ReleasePlayerRepository(
        magnet: testReleaseLink,
        animeId: '52991',
        preferLocalRelease: true,
        player: player,
        downloads: downloads,
      );

      final first = await release
          .startPlayback(sessionId: 'release', fileIndex: 1)
          .single;
      expect(
        first,
        const PlayerLaunchFailureUpdate(
          reason: PlayerLaunchFailureReason.episodeNotFound,
        ),
      );
      expect(player.preparations, 1);
      expect(player.disposedSessionIds, ['remote']);
      expect(player.startedFileIndices, isEmpty);

      // Retrying prepares again instead of reusing a dead cached session.
      final second = await release
          .startPlayback(sessionId: 'release', fileIndex: 1)
          .single;
      expect(
        second,
        const PlayerLaunchFailureUpdate(
          reason: PlayerLaunchFailureReason.episodeNotFound,
        ),
      );
      expect(player.preparations, 2);
      expect(player.disposedSessionIds, ['remote', 'remote']);
    },
  );

  test(
    'retry after prepareSource failure re-checks local downloads, while retry after startPlayback failure reuses the session',
    () async {
      final downloads = ReleaseDownloadsFixture(files: testReleaseFiles(2));
      addTearDown(downloads.closeFixture);
      var failPrepare = true;
      var failStart = true;
      final player = _StreamingRepository(
        onPrepare: () {
          if (failPrepare) {
            failPrepare = false;
            throw StateError('offline');
          }
        },
        onStart: (index) {
          if (failStart) {
            failStart = false;
            return Stream.value(const PlayerLaunchFailureUpdate());
          }
          return Stream.value(
            PlayerLaunchReadyUpdate(
              PlayerSession(
                sessionId: 'remote',
                streamUrl: 'http://example.test/$index',
              ),
            ),
          );
        },
      );
      final release = ReleasePlayerRepository(
        magnet: testReleaseLink,
        animeId: '52991',
        preferLocalRelease: true,
        player: player,
        downloads: downloads,
      );

      // 1st attempt: prepareSource fails -> stream errors, nothing cached.
      await expectLater(
        release.startPlayback(sessionId: 'release', fileIndex: 1),
        emitsError(isA<StateError>()),
      );
      expect(player.preparations, 1);

      // 2nd attempt: prepareSource succeeds, startPlayback fails -> session kept.
      final second = await release
          .startPlayback(sessionId: 'release', fileIndex: 1)
          .toList();
      expect(second.first, isA<PlayerLaunchSourcePreparedUpdate>());
      expect(second.last, const PlayerLaunchFailureUpdate());
      expect(player.preparations, 2);

      // 3rd attempt: reuses cached streaming session without preparing again.
      final third = await release
          .startPlayback(sessionId: 'release', fileIndex: 1)
          .single;
      expect(
        (third as PlayerLaunchReadyUpdate).session.streamUrl,
        'http://example.test/1',
      );
      expect(player.preparations, 2);
    },
  );

  test(
    'direct resume ignores an online download owned by another anime and falls back to streaming',
    () async {
      final downloads = ReleaseDownloadsFixture(
        files: testReleaseFiles(2),
        downloads: [
          testReleaseDownload(
            1,
            DownloadStatus.completed,
            animeId: 'other',
            magnet: testReleaseLink,
          ),
        ],
      );
      addTearDown(downloads.closeFixture);
      final player = _StreamingRepository();
      final release = ReleasePlayerRepository(
        magnet: testReleaseLink,
        animeId: '52991',
        preferLocalRelease: true,
        player: player,
        downloads: downloads,
      );

      final updates = await release
          .startPlayback(sessionId: 'release', fileIndex: 1)
          .toList();
      expect(updates.first, isA<PlayerLaunchSourcePreparedUpdate>());
      expect(
        (updates.last as PlayerLaunchReadyUpdate).session.streamUrl,
        'http://example.test/1',
      );
      expect(player.preparations, 1);
    },
  );
}

List<PlayerVideoFile> _defaultRemoteFiles() => [
  for (var i = 1; i <= 4; i++)
    PlayerVideoFile(index: i, name: 'ep-$i.mkv', size: 0, extension: ''),
];

class _StreamingRepository extends StubPlayerRepository {
  _StreamingRepository({
    List<PlayerVideoFile>? preparedFiles,
    this.onPrepare,
    Stream<PlayerLaunchUpdate> Function(int fileIndex)? onStart,
  }) : preparedFiles = preparedFiles ?? _defaultRemoteFiles(),
       super(
         launches:
             onStart ??
             (index) => Stream.value(
               PlayerLaunchReadyUpdate(
                 PlayerSession(
                   sessionId: 'remote',
                   streamUrl: 'http://example.test/$index',
                 ),
               ),
             ),
       );

  final List<PlayerVideoFile> preparedFiles;
  final void Function()? onPrepare;
  int preparations = 0;
  Completer<PreparedPlayerSource>? deferred;
  final preparing = Completer<({Future<void> future})>();
  final disposed = Completer<void>();
  final stopped = <String>[];

  @override
  Future<PreparedPlayerSource> prepareSource({
    required String magnet,
    Future<void>? cancelled,
  }) async {
    preparations++;
    onPrepare?.call();
    if (!preparing.isCompleted) preparing.complete((future: cancelled!));
    return deferred?.future ??
        PreparedPlayerSource(sessionId: 'remote', files: preparedFiles);
  }

  @override
  Future<void> stopPlayback({required String sessionId}) async =>
      stopped.add(sessionId);

  @override
  Future<void> disposePlayback({required String sessionId}) async {
    await super.disposePlayback(sessionId: sessionId);
    if (!disposed.isCompleted) disposed.complete();
  }
}
