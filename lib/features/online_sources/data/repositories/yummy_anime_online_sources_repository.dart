import 'package:iris/features/online_sources/data/datasources/aksor_data_source.dart';
import 'package:iris/features/online_sources/data/datasources/kodik_data_source.dart';
import 'package:iris/features/online_sources/data/datasources/yummy_anime_data_source.dart';
import 'package:iris/features/online_sources/data/mappers/yummy_anime_mapper.dart';
import 'package:iris/features/online_sources/data/mappers/video_link_mapper.dart';
import 'package:iris/features/online_sources/data/models/video_link_dto.dart';
import 'package:iris/features/online_sources/domain/entities/online_provider.dart';
import 'package:iris/features/online_sources/domain/entities/online_release.dart';
import 'package:iris/features/online_sources/domain/entities/online_stream.dart';
import 'package:iris/features/online_sources/domain/repositories/online_sources_repository.dart';
import 'package:iris/shared/logging/app_log.dart';
import 'package:iris/shared/network/network_exceptions.dart';
import 'package:iris/shared/network/search_all.dart';

/// Follows anicli-api 0.12.0, `anicli_api/source/yummy_anime.py`, with its
/// Kodik and Aksor players. Each dub is a release of its own.
class YummyAnimeOnlineSourcesRepository implements OnlineSourcesRepository {
  const YummyAnimeOnlineSourcesRepository({
    required this.dataSource,
    required this.kodik,
    required this.aksor,
  });

  final YummyAnimeDataSource dataSource;
  final KodikDataSource kodik;
  final AksorDataSource aksor;

  /// One search per title, together; only anime yummy_anime links to the
  /// Shikimori id are kept. A failure is thrown only when nothing matched.
  @override
  Future<List<OnlineRelease>> findReleases({
    required String shikimoriId,
    required List<String> titles,
  }) async {
    final id = int.tryParse(shikimoriId);
    if (id == null) return const [];
    final queries = {
      for (final title in titles)
        if (title.trim().isNotEmpty) title.trim(),
    };
    final found = await searchAll(
      queries,
      dataSource.search,
      keep: (item) => item.shikimoriId == id && item.animeId != 0,
    );
    if (found.isEmpty) return const [];
    final matching = {for (final item in found) item.animeId: item};
    // Likewise an anime whose videos fail to load does not hide the others.
    return searchAll(
      matching.values,
      (anime) async => mapYummyReleases(
        animeId: anime.animeId,
        videos: await dataSource.videos(anime.animeId),
      ),
      keep: (_) => true,
    );
  }

  @override
  Future<OnlineRelease> fetchRelease({
    required OnlineProvider provider,
    required String id,
  }) async {
    final parts = parseYummyReleaseId(id);
    if (parts == null) {
      throw ResourceNotFoundException('No yummy_anime release $id.');
    }
    final release = findYummyRelease(
      releaseId: id,
      videos: await dataSource.videos(parts.animeId),
    );
    if (release == null) {
      throw ResourceNotFoundException('No yummy_anime release $id.');
    }
    return release;
  }

  /// Every player of the episode is asked in parallel, keeping the better
  /// player's streams first; one that fails leaves the others. The failure is
  /// thrown only when none answered.
  @override
  Future<List<OnlineStream>> resolveStreams({
    required OnlineProvider provider,
    required String episodeId,
  }) async {
    final targets = [
      for (final url in decodeYummyEpisodeId(episodeId))
        if (YummyPlayer.of(url) case final player?) (player: player, url: url),
    ];
    if (targets.isEmpty) return const [];
    final answers = await Future.wait(
      targets.map((target) async {
        try {
          final links = await _links(target.player, target.url);
          final source = _playerLabel(target.player);
          return (
            streams: [
              for (final link in links) mapVideoLink(link, source: source),
            ],
            error: null,
          );
        } on Object catch (error) {
          appLog.log(
            '${target.player.name} gave no links for ${target.url}',
            name: 'iris.online.yummy_anime',
            level: 'WARN',
            error: error,
          );
          return (streams: const <OnlineStream>[], error: error);
        }
      }),
    );
    final streams = <OnlineStream>[];
    Object? firstError;
    for (final answer in answers) {
      streams.addAll(answer.streams);
      if (answer.error != null) firstError ??= answer.error;
    }
    if (streams.isEmpty && firstError != null) throw firstError;
    return streams;
  }

  Future<List<VideoLinkDto>> _links(YummyPlayer player, String url) {
    return switch (player) {
      YummyPlayer.aksor => aksor.links(url),
      YummyPlayer.kodik => kodik.links(url),
    };
  }

  String _playerLabel(YummyPlayer player) {
    return switch (player) {
      YummyPlayer.aksor => 'Aksor',
      YummyPlayer.kodik => 'Kodik',
    };
  }
}
