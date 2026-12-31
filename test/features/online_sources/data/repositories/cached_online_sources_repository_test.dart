import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:iris/features/online_sources/data/repositories/cached_online_sources_repository.dart';
import 'package:iris/features/online_sources/domain/entities/online_episode.dart';
import 'package:iris/features/online_sources/domain/entities/online_provider.dart';
import 'package:iris/features/online_sources/domain/entities/online_release.dart';
import 'package:iris/features/online_sources/domain/entities/online_stream.dart';
import 'package:iris/features/online_sources/domain/repositories/online_releases_search.dart';
import 'package:iris/features/online_sources/domain/repositories/online_sources_repository.dart';
import 'package:iris/shared/network/network_exceptions.dart';

const _anilibria = OnlineRelease(
  provider: OnlineProvider.anilibria,
  id: '9542',
  dub: 'AniLibria',
  episodes: [OnlineEpisode(id: 'e1', number: 1)],
);

const _animejoy = OnlineRelease(
  provider: OnlineProvider.animejoy,
  id: '5682',
  dub: 'AnimeJoy',
  episodes: [OnlineEpisode(id: '5682:1', number: 1)],
);

void main() {
  test(
    'watchReleases fills the cache so fetchRelease avoids a second round-trip',
    () async {
      final inner = _FakeOnlineSources(releases: [_anilibria, _animejoy]);
      var clock = DateTime.utc(2026, 10, 12, 12);
      final cached = CachedOnlineSourcesRepository(
        repository: inner,
        search: inner,
        now: () => clock,
      );

      final snapshots = await cached
          .watchReleases(shikimoriId: '52991', titles: const ['Frieren'])
          .toList();
      expect(snapshots.last, [_anilibria, _animejoy]);

      expect(
        await cached.fetchRelease(
          provider: OnlineProvider.anilibria,
          id: '9542',
        ),
        _anilibria,
      );
      expect(
        await cached.fetchRelease(
          provider: OnlineProvider.animejoy,
          id: '5682',
        ),
        _animejoy,
      );
      expect(inner.fetchCalls, isEmpty);

      // Expired entries reload from the underlying repository.
      clock = clock.add(const Duration(minutes: 6));
      await cached.fetchRelease(provider: OnlineProvider.anilibria, id: '9542');
      expect(inner.fetchCalls, [(OnlineProvider.anilibria, '9542')]);
    },
  );

  test(
    'invalidates only the provider whose session generation changed',
    () async {
      final inner = _FakeOnlineSources(releases: [_anilibria, _animejoy]);
      var animejoyGeneration = 1;
      final cached = CachedOnlineSourcesRepository(
        repository: inner,
        search: inner,
        sessionGeneration: (provider) =>
            provider == OnlineProvider.animejoy ? animejoyGeneration : null,
      );

      await cached.findReleases(
        shikimoriId: '52991',
        titles: const ['Frieren'],
      );
      expect(inner.fetchCalls, isEmpty);

      animejoyGeneration = 2;
      await cached.fetchRelease(provider: OnlineProvider.anilibria, id: '9542');
      await cached.fetchRelease(provider: OnlineProvider.animejoy, id: '5682');
      expect(inner.fetchCalls, [(OnlineProvider.animejoy, '5682')]);
    },
  );

  test(
    'coalesces concurrent fetchRelease calls and never caches failures',
    () async {
      final gate = Completer<void>();
      final inner = _FakeOnlineSources(releases: [_anilibria], fetchGate: gate);
      final cached = CachedOnlineSourcesRepository(repository: inner);

      final first = cached.fetchRelease(
        provider: OnlineProvider.anilibria,
        id: '9542',
      );
      final second = cached.fetchRelease(
        provider: OnlineProvider.anilibria,
        id: '9542',
      );
      gate.complete();
      expect(await Future.wait([first, second]), [_anilibria, _anilibria]);
      expect(inner.fetchCalls, [(OnlineProvider.anilibria, '9542')]);

      inner.failNextFetch = true;
      await expectLater(
        cached.fetchRelease(provider: OnlineProvider.animejoy, id: '5682'),
        throwsA(isA<NetworkRequestException>()),
      );
      inner.failNextFetch = false;
      inner.releases.add(_animejoy);
      expect(
        await cached.fetchRelease(
          provider: OnlineProvider.animejoy,
          id: '5682',
        ),
        _animejoy,
      );
    },
  );

  test('evicts the least recently used entry beyond maxEntries', () async {
    const third = OnlineRelease(
      provider: OnlineProvider.yummyAnime,
      id: '10661:dub',
      dub: 'AniDUB',
      episodes: [OnlineEpisode(id: 'u1', number: 1)],
    );
    final inner = _FakeOnlineSources(releases: [_anilibria, _animejoy, third]);
    final cached = CachedOnlineSourcesRepository(
      repository: inner,
      maxEntries: 2,
    );

    await cached.fetchRelease(provider: OnlineProvider.anilibria, id: '9542');
    await cached.fetchRelease(provider: OnlineProvider.animejoy, id: '5682');
    // Touch AniLibria so AnimeJoy becomes least recently used.
    await cached.fetchRelease(provider: OnlineProvider.anilibria, id: '9542');
    await cached.fetchRelease(
      provider: OnlineProvider.yummyAnime,
      id: '10661:dub',
    );
    inner.fetchCalls.clear();

    await cached.fetchRelease(provider: OnlineProvider.anilibria, id: '9542');
    await cached.fetchRelease(provider: OnlineProvider.animejoy, id: '5682');
    expect(inner.fetchCalls, [(OnlineProvider.animejoy, '5682')]);
  });

  test(
    'always delegates resolveStreams without caching stream links',
    () async {
      final inner = _FakeOnlineSources(releases: [_anilibria]);
      final cached = CachedOnlineSourcesRepository(repository: inner);

      final first = await cached.resolveStreams(
        provider: OnlineProvider.anilibria,
        episodeId: 'e1',
      );
      final second = await cached.resolveStreams(
        provider: OnlineProvider.anilibria,
        episodeId: 'e1',
      );
      expect(first.single.url, isNot(second.single.url));
      expect(inner.resolveCount, 2);
    },
  );
}

class _FakeOnlineSources
    implements OnlineSourcesRepository, OnlineReleasesSearch {
  _FakeOnlineSources({required List<OnlineRelease> releases, this.fetchGate})
    : releases = List.of(releases);

  final List<OnlineRelease> releases;
  final Completer<void>? fetchGate;
  final fetchCalls = <(OnlineProvider, String)>[];
  bool failNextFetch = false;
  int resolveCount = 0;

  @override
  Future<List<OnlineRelease>> findReleases({
    required String shikimoriId,
    required List<String> titles,
  }) async => List.unmodifiable(releases);

  @override
  Stream<List<OnlineRelease>> watchReleases({
    required String shikimoriId,
    required List<String> titles,
  }) async* {
    if (releases.isNotEmpty) yield [releases.first];
    yield List.unmodifiable(releases);
  }

  @override
  Future<OnlineRelease> fetchRelease({
    required OnlineProvider provider,
    required String id,
  }) async {
    fetchCalls.add((provider, id));
    if (fetchGate != null && !fetchGate!.isCompleted) await fetchGate!.future;
    if (failNextFetch) throw const NetworkRequestException('temporary failure');
    return releases.firstWhere(
      (release) => release.provider == provider && release.id == id,
      orElse: () => throw ResourceNotFoundException('No release $id'),
    );
  }

  @override
  Future<List<OnlineStream>> resolveStreams({
    required OnlineProvider provider,
    required String episodeId,
  }) async {
    resolveCount++;
    return [
      OnlineStream(
        url: 'https://cdn.example/$episodeId/$resolveCount.m3u8',
        quality: 1080,
        format: OnlineStreamFormat.hls,
      ),
    ];
  }
}
