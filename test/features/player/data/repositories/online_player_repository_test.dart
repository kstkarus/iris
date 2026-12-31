import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:iris/features/online_sources/domain/entities/online_episode.dart';
import 'package:iris/features/online_sources/domain/entities/online_provider.dart';
import 'package:iris/features/online_sources/domain/entities/online_release.dart';
import 'package:iris/features/online_sources/domain/entities/online_stream.dart';
import 'package:iris/features/online_sources/domain/repositories/online_sources_repository.dart';
import 'package:iris/features/player/data/repositories/online_player_repository.dart';
import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/player_video_file.dart';
import 'package:iris/features/player/domain/repositories/player_repository.dart';
import 'package:iris/shared/network/network_exceptions.dart';
import 'package:iris/shared/torrent/preparation_cancelled_exception.dart';

import '../../../../helpers/memory_online_quality_preferences.dart';

const _link = 'online:anilibria/9542';

const _release = OnlineRelease(
  provider: OnlineProvider.anilibria,
  id: '9542',
  dub: 'AniLibria',
  episodes: [
    OnlineEpisode(
      id: 'e1',
      number: 1,
      title: '«Конец приключений»',
      duration: Duration(minutes: 26),
    ),
    OnlineEpisode(id: 'e2', number: 1.5),
  ],
);

void main() {
  late _FakeOnlineSources sources;
  late OnlinePlayerRepository repository;

  setUp(() {
    sources = _FakeOnlineSources();
    repository = OnlinePlayerRepository(repository: sources);
  });

  test('offers the episodes as the files of the release', () async {
    final source = await repository.prepareSource(magnet: _link);

    expect(sources.fetched, [(OnlineProvider.anilibria, '9542')]);
    expect(OnlinePlayerRepository.isOnlineSessionId(source.sessionId), isTrue);
    expect(source.sessionId, isNot(_link));
    expect(source.files, const [
      PlayerVideoFile(
        index: 1,
        name: '01 «Конец приключений»',
        size: 0,
        extension: '',
        episodeNumber: 1,
        title: '«Конец приключений»',
        duration: Duration(minutes: 26),
      ),
      // A special is filed under its number too, past every whole one.
      PlayerVideoFile(
        index: 100150,
        name: '1.5',
        size: 0,
        extension: '',
        episodeNumber: 1.5,
      ),
    ]);
  });

  test('plays an episode from its freshly issued best stream', () async {
    final source = await repository.prepareSource(magnet: _link);

    final updates = await repository
        .startPlayback(sessionId: source.sessionId, fileIndex: 1)
        .toList();

    expect(sources.resolved, ['e1']);
    // The release is not asked for again.
    expect(sources.fetched, hasLength(1));
    expect(updates, [
      PlayerLaunchReadyUpdate(
        PlayerSession(
          sessionId: source.sessionId,
          streamUrl: 'https://cdn.example.test/e1/1080.m3u8',
          qualities: const [1080, 720],
          quality: 1080,
        ),
      ),
    ]);
  });

  test(
    'disposing an earlier player for the same release does not break the next one',
    () async {
      final first = await repository.prepareSource(magnet: _link);
      final firstReady =
          await repository
                  .startPlayback(sessionId: first.sessionId, fileIndex: 1)
                  .first
              as PlayerLaunchReadyUpdate;

      final second = await repository.prepareSource(magnet: _link);
      expect(second.sessionId, isNot(first.sessionId));
      final secondReady =
          await repository
                  .startPlayback(sessionId: second.sessionId, fileIndex: 1)
                  .first
              as PlayerLaunchReadyUpdate;

      // The first player finishes closing after the replacement has started.
      await repository.disposePlayback(sessionId: first.sessionId);

      expect(await repository.renewSession(firstReady.session), isNull);
      final renewed = await repository.renewSession(secondReady.session);
      expect(renewed?.sessionId, second.sessionId);
      expect(renewed?.streamUrl, 'https://cdn.example.test/e1/1080.m3u8');
    },
  );

  test('plays the quality chosen for watching, read as each episode '
      'starts', () async {
    final preferences = MemoryOnlineQualityPreferences(watching: 720);
    repository = OnlinePlayerRepository(
      repository: sources,
      qualityPreferences: preferences,
    );

    final updates = await repository
        .startPlayback(sessionId: _link, fileIndex: 1)
        .toList();
    expect(
      (updates.single as PlayerLaunchReadyUpdate).session.streamUrl,
      'https://cdn.example.test/e1/720.m3u8',
    );

    preferences.watching = null;
    final renewed = await repository.renewSession(
      (updates.single as PlayerLaunchReadyUpdate).session,
    );
    expect(renewed?.quality, 1080);
  });

  test('fetches the release when playback starts from history', () async {
    await repository
        .startPlayback(sessionId: _link, fileIndex: 1)
        .drain<void>();

    expect(sources.fetched, hasLength(1));
    expect(sources.resolved, ['e1']);
  });

  test('files every episode under its number, as every dub does', () async {
    sources.release = const OnlineRelease(
      provider: OnlineProvider.yummyAnime,
      id: '10661:AniDUB',
      dub: 'AniDUB',
      episodes: [
        OnlineEpisode(id: 'e5', number: 5),
        OnlineEpisode(id: 'e6', number: 6),
        // A number given twice keeps the first.
        OnlineEpisode(id: 'e6b', number: 6),
      ],
    );

    final source = await repository.prepareSource(magnet: _link);
    expect([for (final file in source.files) file.index], [5, 6, 300002]);

    await repository
        .startPlayback(sessionId: _link, fileIndex: 6)
        .drain<void>();
    expect(sources.resolved, ['e6']);
  });

  test('a special keeps its index in every dub', () async {
    final withEpisodeOne = await repository.prepareSource(magnet: _link);
    sources.release = const OnlineRelease(
      provider: OnlineProvider.yummyAnime,
      id: '10661:AniDUB',
      dub: 'AniDUB',
      episodes: [
        OnlineEpisode(id: 's', number: 1.5),
        OnlineEpisode(id: 'e2', number: 2),
      ],
    );
    final other = OnlinePlayerRepository(repository: sources);
    final withoutEpisodeOne = await other.prepareSource(magnet: _link);

    expect(
      withEpisodeOne.files.last.index,
      withoutEpisodeOne.files.first.index,
    );
  });

  test('stops waiting for a release when the picker goes', () async {
    sources.pendingRelease = Completer<OnlineRelease>();
    final cancelled = Completer<void>();

    final preparation = repository.prepareSource(
      magnet: _link,
      cancelled: cancelled.future,
    );
    cancelled.complete();

    await expectLater(
      preparation,
      throwsA(isA<PreparationCancelledException>()),
    );
  });

  test('cancelling a launch does not wait for the server', () async {
    final source = await repository.prepareSource(magnet: _link);
    sources.pendingStreams = Completer<List<OnlineStream>>();
    final updates = <PlayerLaunchUpdate>[];

    final subscription = repository
        .startPlayback(sessionId: source.sessionId, fileIndex: 1)
        .listen(updates.add);
    await pumpEventQueue();
    // Completes although the server has not answered.
    await subscription.cancel();
    await repository.stopPlayback(sessionId: source.sessionId);

    sources.pendingStreams!.complete(sources.streams);
    await pumpEventQueue();
    expect(updates, isEmpty, reason: 'a late answer is dropped');
    expect(
      await repository.renewSession(
        PlayerSession(
          sessionId: source.sessionId,
          streamUrl: 'https://old.test',
        ),
      ),
      isNull,
      reason: 'a cancelled launch cannot restart a stopped session',
    );
  });

  for (final cancel in [true, false]) {
    test(
      'a late release from a ${cancel ? 'cancelled' : 'disposed'} preparation '
      'cannot replace the new episode list',
      () async {
        final old = Completer<OnlineRelease>();
        sources.pendingRelease = old;
        final cancellation = Completer<void>();
        final preparation = repository.prepareSource(
          magnet: _link,
          cancelled: cancel ? cancellation.future : null,
        );
        if (cancel) {
          cancellation.complete();
          await expectLater(
            preparation,
            throwsA(isA<PreparationCancelledException>()),
          );
        }
        sources
          ..pendingRelease = null
          ..release = const OnlineRelease(
            provider: OnlineProvider.anilibria,
            id: '9542',
            dub: 'AniLibria',
            episodes: [OnlineEpisode(id: 'new2', number: 2)],
          );
        final current = await repository.prepareSource(magnet: _link);
        expect(current.files.single.index, 2);

        old.complete(_release);
        if (!cancel) {
          final stale = await preparation;
          await repository.disposePlayback(sessionId: stale.sessionId);
        }
        await pumpEventQueue();

        expect(
          await repository
              .startPlayback(sessionId: current.sessionId, fileIndex: 2)
              .first,
          isA<PlayerLaunchReadyUpdate>(),
        );
        expect(sources.resolved, ['new2']);
      },
    );
  }

  test('a cancelled history launch cannot cache its late release', () async {
    final old = Completer<OnlineRelease>();
    sources.pendingRelease = old;
    final subscription = repository
        .startPlayback(sessionId: _link, fileIndex: 1)
        .listen((_) {});
    await pumpEventQueue();
    await subscription.cancel();
    old.complete(_release);
    await pumpEventQueue();
    sources
      ..pendingRelease = null
      ..release = const OnlineRelease(
        provider: OnlineProvider.anilibria,
        id: '9542',
        dub: 'AniLibria',
        episodes: [OnlineEpisode(id: 'new2', number: 2)],
      );

    final current = await repository.prepareSource(magnet: _link);
    expect(current.files.single.index, 2);
    expect(sources.fetched, hasLength(2));
  });

  test('a cancelled launch cannot change the next episode renewal', () async {
    final source = await repository.prepareSource(magnet: _link);
    final pending = Completer<List<OnlineStream>>();
    sources.pendingStreams = pending;
    final subscription = repository
        .startPlayback(
          sessionId: source.sessionId,
          fileIndex: source.files.first.index,
        )
        .listen((_) {});
    await pumpEventQueue();
    await subscription.cancel();
    await repository.disposePlayback(sessionId: source.sessionId);

    sources.pendingStreams = null;
    final next = await repository.prepareSource(magnet: _link);
    final current =
        await repository
                .startPlayback(
                  sessionId: next.sessionId,
                  fileIndex: next.files.last.index,
                )
                .first
            as PlayerLaunchReadyUpdate;
    pending.complete(sources.streams);
    await pumpEventQueue();

    await repository.renewSession(current.session);
    expect(sources.resolved, ['e1', 'e2', 'e2']);
  });

  test('fails to start an episode without streams', () async {
    sources.streams = const [];

    final updates = await repository
        .startPlayback(sessionId: _link, fileIndex: 1)
        .toList();

    expect(updates, const [
      PlayerLaunchFailureUpdate(reason: PlayerLaunchFailureReason.noStreams),
    ]);
  });

  test('fails to start when the server does not answer', () async {
    sources.failResolve = true;

    final updates = await repository
        .startPlayback(sessionId: _link, fileIndex: 1)
        .toList();

    expect(updates, const [PlayerLaunchFailureUpdate()]);
  });

  test('fails to start an episode the release does not have', () async {
    final updates = await repository
        .startPlayback(sessionId: _link, fileIndex: 5)
        .toList();

    expect(updates, const [
      PlayerLaunchFailureUpdate(
        reason: PlayerLaunchFailureReason.episodeNotFound,
      ),
    ]);
    expect(sources.resolved, isEmpty);
  });

  test('classifies remote errors into typed launch failure reasons', () async {
    final cases = <(Object, PlayerLaunchFailureReason)>[
      (
        const NetworkRequestException('offline'),
        PlayerLaunchFailureReason.network,
      ),
      (
        const NetworkRequestException('slow', isTimeout: true),
        PlayerLaunchFailureReason.timeout,
      ),
      (
        const RemoteResponseException('denied', statusCode: 403),
        PlayerLaunchFailureReason.blocked,
      ),
      (
        const RemoteResponseException('bad gateway', statusCode: 502),
        PlayerLaunchFailureReason.serverError,
      ),
      (
        const ResourceNotFoundException('deleted'),
        PlayerLaunchFailureReason.noStreams,
      ),
    ];

    for (final (error, expected) in cases) {
      sources.resolveError = error;
      final updates = await repository
          .startPlayback(sessionId: _link, fileIndex: 1)
          .toList();
      expect(updates, [PlayerLaunchFailureUpdate(reason: expected)]);
    }
    sources.resolveError = null;
  });

  test('asks for the release again after the session ends', () async {
    final first = await repository.prepareSource(magnet: _link);
    await repository.disposePlayback(sessionId: first.sessionId);
    await repository.prepareSource(magnet: _link);

    expect(sources.fetched, hasLength(2));
  });

  test('renews the link of the episode that plays', () async {
    await repository
        .startPlayback(sessionId: _link, fileIndex: 1)
        .drain<void>();
    sources.streams = const [
      OnlineStream(
        url: 'https://cdn.example.test/e1/1080.m3u8?fresh',
        quality: 1080,
        format: OnlineStreamFormat.hls,
      ),
    ];

    final renewed = await repository.renewSession(
      const PlayerSession(
        sessionId: _link,
        streamUrl: 'https://cdn.example.test/e1/1080.m3u8',
      ),
    );

    expect(sources.resolved, ['e1', 'e1']);
    expect(
      renewed,
      const PlayerSession(
        sessionId: _link,
        streamUrl: 'https://cdn.example.test/e1/1080.m3u8?fresh',
        qualities: [1080],
        quality: 1080,
      ),
    );
  });

  test('renews nothing once the episode stopped', () async {
    await repository
        .startPlayback(sessionId: _link, fileIndex: 1)
        .drain<void>();
    await repository.stopPlayback(sessionId: _link);

    final renewed = await repository.renewSession(
      const PlayerSession(sessionId: _link, streamUrl: 'https://old.test'),
    );

    expect(renewed, isNull);
    expect(sources.resolved, ['e1']);
  });

  test(
    'switchStream reuses fresh cached streams for quality and server switches',
    () async {
      var now = DateTime.utc(2026, 1, 1, 12, 0);
      final preferences = MemoryOnlineQualityPreferences();
      sources.streams = const [
        OnlineStream(
          url: 'https://aksor.test/e1/1080.mpd',
          quality: 1080,
          format: OnlineStreamFormat.dash,
          source: 'Aksor',
        ),
        OnlineStream(
          url: 'https://aksor.test/e1/720.mpd',
          quality: 720,
          format: OnlineStreamFormat.dash,
          source: 'Aksor',
        ),
        OnlineStream(
          url: 'https://kodik.test/e1/720.m3u8',
          quality: 720,
          format: OnlineStreamFormat.hls,
          source: 'Kodik',
        ),
        OnlineStream(
          url: 'https://kodik.test/e1/480.m3u8',
          quality: 480,
          format: OnlineStreamFormat.hls,
          source: 'Kodik',
        ),
      ];
      repository = OnlinePlayerRepository(
        repository: sources,
        qualityPreferences: preferences,
        streamCacheTtl: const Duration(minutes: 5),
        now: () => now,
      );

      final ready =
          await repository.startPlayback(sessionId: _link, fileIndex: 1).first
              as PlayerLaunchReadyUpdate;
      expect(ready.session.server, 'Aksor');
      expect(ready.session.servers, ['Aksor', 'Kodik']);
      expect(ready.session.quality, 1080);
      expect(sources.resolved, ['e1']);

      // Quality switch reuses the fresh stream pool without calling resolveStreams.
      preferences.watching = 720;
      final switchedQuality = await repository.renewSession(
        ready.session,
        reason: PlayerSessionRenewalReason.switchStream,
      );
      expect(switchedQuality?.streamUrl, 'https://aksor.test/e1/720.mpd');
      expect(switchedQuality?.server, 'Aksor');
      expect(sources.resolved, ['e1']);

      // Server switch picks from the same cached pool and narrows qualities to Kodik.
      final switchedServer = await repository.renewSession(
        switchedQuality!,
        reason: PlayerSessionRenewalReason.switchStream,
        server: 'Kodik',
      );
      expect(switchedServer?.streamUrl, 'https://kodik.test/e1/720.m3u8');
      expect(switchedServer?.server, 'Kodik');
      expect(switchedServer?.servers, ['Aksor', 'Kodik']);
      expect(switchedServer?.qualities, [720, 480]);
      expect(sources.resolved, ['e1']);

      // Missing server returns null without overwriting the pinned server.
      expect(
        await repository.renewSession(
          switchedServer!,
          reason: PlayerSessionRenewalReason.switchStream,
          server: 'Missing',
        ),
        isNull,
      );

      // Once the stream cache expires, a switch fetches fresh streams from the server.
      now = now.add(const Duration(minutes: 6));
      preferences.watching = 480;
      final refreshed = await repository.renewSession(
        switchedServer,
        reason: PlayerSessionRenewalReason.switchStream,
      );
      expect(refreshed?.streamUrl, 'https://kodik.test/e1/480.m3u8');
      expect(refreshed?.server, 'Kodik');
      expect(sources.resolved, ['e1', 'e1']);
    },
  );

  test('streamFailed fails over to an untried server, keeps it across episodes, '
      'and refreshes once all servers fail', () async {
    var now = DateTime.utc(2026, 1, 1, 12, 0);
    sources.streams = const [
      OnlineStream(
        url: 'https://aksor.test/1080.mpd',
        quality: 1080,
        format: OnlineStreamFormat.dash,
        source: 'Aksor',
        httpHeaders: {'Referer': 'https://player.aksor.tv/'},
      ),
      OnlineStream(
        url: 'https://kodik.test/720.m3u8',
        quality: 720,
        format: OnlineStreamFormat.hls,
        source: 'Kodik',
      ),
    ];
    repository = OnlinePlayerRepository(repository: sources, now: () => now);

    final ready =
        await repository.startPlayback(sessionId: _link, fileIndex: 1).first
            as PlayerLaunchReadyUpdate;
    expect(ready.session.server, 'Aksor');
    expect(ready.session.httpHeaders, const {
      'Referer': 'https://player.aksor.tv/',
    });
    expect(sources.resolved, ['e1']);

    // First failure switches immediately to Kodik without a network round-trip.
    final failedOver = await repository.renewSession(
      ready.session,
      reason: PlayerSessionRenewalReason.streamFailed,
    );
    expect(failedOver?.streamUrl, 'https://kodik.test/720.m3u8');
    expect(failedOver?.server, 'Kodik');
    expect(failedOver?.httpHeaders, isEmpty);
    expect(failedOver?.servers, ['Aksor', 'Kodik']);
    expect(failedOver?.qualities, [720]);
    expect(sources.resolved, ['e1']);

    // Next episode starts directly on the working server.
    await repository.stopPlayback(sessionId: _link);
    final nextEpisode =
        await repository
                .startPlayback(sessionId: _link, fileIndex: 100150)
                .first
            as PlayerLaunchReadyUpdate;
    expect(nextEpisode.session.server, 'Kodik');
    expect(nextEpisode.session.streamUrl, 'https://kodik.test/720.m3u8');
    expect(sources.resolved, ['e1', 'e2']);

    // Failing Kodik switches to Aksor from the cached pool.
    final backToAksor = await repository.renewSession(
      nextEpisode.session,
      reason: PlayerSessionRenewalReason.streamFailed,
    );
    expect(backToAksor?.server, 'Aksor');
    expect(backToAksor?.httpHeaders, const {
      'Referer': 'https://player.aksor.tv/',
    });
    expect(sources.resolved, ['e1', 'e2']);

    // Once every server in the pool has failed, fresh streams are resolved.
    sources.streams = const [
      OnlineStream(
        url: 'https://aksor.test/1080.mpd?fresh=1',
        quality: 1080,
        format: OnlineStreamFormat.dash,
        source: 'Aksor',
      ),
    ];
    final refreshed = await repository.renewSession(
      backToAksor!,
      reason: PlayerSessionRenewalReason.streamFailed,
    );
    expect(refreshed?.streamUrl, 'https://aksor.test/1080.mpd?fresh=1');
    expect(sources.resolved, ['e1', 'e2', 'e2']);
  });
}

class _FakeOnlineSources implements OnlineSourcesRepository {
  final fetched = <(OnlineProvider, String)>[];
  final resolved = <String>[];
  bool failResolve = false;
  Object? resolveError;
  List<OnlineStream> streams = const [
    OnlineStream(
      url: 'https://cdn.example.test/e1/1080.m3u8',
      quality: 1080,
      format: OnlineStreamFormat.hls,
    ),
    OnlineStream(
      url: 'https://cdn.example.test/e1/720.m3u8',
      quality: 720,
      format: OnlineStreamFormat.hls,
    ),
  ];

  OnlineRelease release = _release;
  Completer<OnlineRelease>? pendingRelease;
  Completer<List<OnlineStream>>? pendingStreams;

  @override
  Future<OnlineRelease> fetchRelease({
    required OnlineProvider provider,
    required String id,
  }) async {
    fetched.add((provider, id));
    return pendingRelease?.future ?? release;
  }

  @override
  Future<List<OnlineStream>> resolveStreams({
    required OnlineProvider provider,
    required String episodeId,
  }) async {
    resolved.add(episodeId);
    if (resolveError != null) throw resolveError!;
    if (failResolve) throw StateError('offline');
    return pendingStreams?.future ?? streams;
  }

  @override
  Future<List<OnlineRelease>> findReleases({
    required String shikimoriId,
    required List<String> titles,
  }) => throw UnimplementedError();
}
