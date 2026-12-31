import 'dart:async';

import 'package:iris/features/online_sources/domain/entities/online_provider.dart';
import 'package:iris/features/online_sources/domain/entities/online_release.dart';
import 'package:iris/features/online_sources/domain/entities/online_stream.dart';
import 'package:iris/features/online_sources/domain/repositories/online_releases_search.dart';
import 'package:iris/features/online_sources/domain/repositories/online_sources_repository.dart';

/// In-memory TTL cache for resolved [OnlineRelease] metadata shared across the
/// anime details page, episode picker, and player startup.
///
/// Stream links are never cached here because video servers issue short-lived
/// URLs; only release/episode lists are reused.
class CachedOnlineSourcesRepository
    implements OnlineSourcesRepository, OnlineReleasesSearch {
  CachedOnlineSourcesRepository({
    required OnlineSourcesRepository repository,
    OnlineReleasesSearch? search,
    int? Function(OnlineProvider provider)? sessionGeneration,
    Duration releaseTtl = const Duration(minutes: 5),
    int maxEntries = 64,
    DateTime Function() now = DateTime.now,
  }) : _repository = repository,
       _search = search,
       _sessionGeneration = sessionGeneration,
       _releaseTtl = releaseTtl,
       _maxEntries = maxEntries,
       _now = now;

  final OnlineSourcesRepository _repository;
  final OnlineReleasesSearch? _search;
  final int? Function(OnlineProvider provider)? _sessionGeneration;
  final Duration _releaseTtl;
  final int _maxEntries;
  final DateTime Function() _now;

  final _releases = <_ReleaseKey, _CachedRelease>{};
  final _inFlight = <_InFlightKey, Future<OnlineRelease>>{};

  @override
  Future<List<OnlineRelease>> findReleases({
    required String shikimoriId,
    required List<String> titles,
  }) async {
    final generations = _snapshotGenerations();
    final releases = await _repository.findReleases(
      shikimoriId: shikimoriId,
      titles: titles,
    );
    _storeAll(releases, generations);
    return releases;
  }

  @override
  Stream<List<OnlineRelease>> watchReleases({
    required String shikimoriId,
    required List<String> titles,
  }) {
    final generations = _snapshotGenerations();
    final source =
        _search?.watchReleases(shikimoriId: shikimoriId, titles: titles) ??
        Stream.fromFuture(
          _repository.findReleases(shikimoriId: shikimoriId, titles: titles),
        );
    return source.map((releases) {
      _storeAll(releases, generations);
      return releases;
    });
  }

  @override
  Future<OnlineRelease> fetchRelease({
    required OnlineProvider provider,
    required String id,
  }) {
    final generation = _generationFor(provider);
    final key = (provider: provider, id: id);
    final cached = _readFresh(key, generation);
    if (cached != null) return Future.value(cached);

    final flightKey = (provider: provider, id: id, generation: generation);
    final existing = _inFlight[flightKey];
    if (existing != null) return existing;

    final request = _fetchAndCache(
      key: key,
      generation: generation,
      flightKey: flightKey,
    );
    _inFlight[flightKey] = request;
    return request;
  }

  @override
  Future<List<OnlineStream>> resolveStreams({
    required OnlineProvider provider,
    required String episodeId,
  }) {
    return _repository.resolveStreams(provider: provider, episodeId: episodeId);
  }

  /// Drops one release from the cache so the next [fetchRelease] reloads it.
  void invalidateRelease({
    required OnlineProvider provider,
    required String id,
  }) {
    _releases.remove((provider: provider, id: id));
  }

  /// Clears every cached release.
  void clear() {
    _releases.clear();
  }

  Future<OnlineRelease> _fetchAndCache({
    required _ReleaseKey key,
    required int? generation,
    required _InFlightKey flightKey,
  }) async {
    try {
      final release = await _repository.fetchRelease(
        provider: key.provider,
        id: key.id,
      );
      if (_generationFor(key.provider) == generation) {
        _store(key, release, generation);
        final canonicalKey = (provider: release.provider, id: release.id);
        if (canonicalKey != key) {
          _store(canonicalKey, release, generation);
        }
      }
      return release;
    } finally {
      _inFlight.remove(flightKey);
    }
  }

  OnlineRelease? _readFresh(_ReleaseKey key, int? generation) {
    final entry = _releases[key];
    if (entry == null) return null;
    if (entry.generation != generation ||
        _now().difference(entry.storedAt) >= _releaseTtl) {
      _releases.remove(key);
      return null;
    }
    // Refresh LRU position.
    _releases.remove(key);
    _releases[key] = entry;
    return entry.release;
  }

  void _storeAll(
    List<OnlineRelease> releases,
    Map<OnlineProvider, int?> generations,
  ) {
    for (final release in releases) {
      final generation = generations[release.provider];
      if (_generationFor(release.provider) != generation) continue;
      _store((provider: release.provider, id: release.id), release, generation);
    }
  }

  void _store(_ReleaseKey key, OnlineRelease release, int? generation) {
    if (_maxEntries <= 0) return;
    _releases.remove(key);
    _releases[key] = _CachedRelease(
      release: release,
      storedAt: _now(),
      generation: generation,
    );
    while (_releases.length > _maxEntries) {
      _releases.remove(_releases.keys.first);
    }
  }

  Map<OnlineProvider, int?> _snapshotGenerations() => {
    for (final provider in OnlineProvider.values)
      provider: _generationFor(provider),
  };

  int? _generationFor(OnlineProvider provider) =>
      _sessionGeneration?.call(provider);
}

typedef _ReleaseKey = ({OnlineProvider provider, String id});
typedef _InFlightKey = ({OnlineProvider provider, String id, int? generation});

final class _CachedRelease {
  const _CachedRelease({
    required this.release,
    required this.storedAt,
    required this.generation,
  });

  final OnlineRelease release;
  final DateTime storedAt;
  final int? generation;
}
