import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/features/player/presentation/models/anime_player_args.dart';
import 'package:iris/features/player/presentation/models/anime_player_source_args.dart';

void main() {
  WatchProgress progress({required Duration position}) => WatchProgress(
    torrentKey: 'hash',
    fileIndex: 3,
    fileName: 'Episode 04.mkv',
    magnet: 'magnet:?xt=urn:btih:hash',
    sourceTitle: '[Group] Frieren',
    position: position,
    duration: const Duration(minutes: 24),
    updatedAt: DateTime(2026),
    animeId: '52991',
    animeTitle: 'Sousou no Frieren',
    animeRussian: 'Фрирен',
    animeEnglish: 'Frieren Beyond Journey’s End',
  );

  test(
    'direct resume targets the player with local-first release playback',
    () {
      final args = AnimePlayerArgs.resume(
        progress(position: const Duration(minutes: 5)),
        listedEpisodes: 10,
      );

      expect(args.playFromRelease, isTrue);
      expect(args.preferLocalRelease, isTrue);
      expect(args.source.animeId, '52991');
      expect(args.source.animeTitles.name, 'Sousou no Frieren');
      expect(args.source.animeTitles.russian, 'Фрирен');
      expect(args.source.animeTitles.english, 'Frieren Beyond Journey’s End');
      expect(args.source.sourceTitle, '[Group] Frieren');
      expect(args.source.magnet, 'magnet:?xt=urn:btih:hash');
      expect(args.source.sessionId, 'release');
      expect(args.source.fileIndex, 3);
      expect(args.source.fileName, 'Episode 04.mkv');
      expect(args.source.files, isEmpty);
      expect(args.source.listedEpisodes, 10);
    },
  );

  test('fromProgress preserves release identity for the episode picker', () {
    final args = AnimePlayerSourceArgs.fromProgress(
      progress(position: const Duration(minutes: 23)),
    );

    expect(args.animeId, '52991');
    expect(args.animeTitles.name, 'Sousou no Frieren');
    expect(args.animeTitles.russian, 'Фрирен');
    expect(args.animeTitles.english, 'Frieren Beyond Journey’s End');
    expect(args.sourceTitle, '[Group] Frieren');
    expect(args.magnet, 'magnet:?xt=urn:btih:hash');
  });
}
