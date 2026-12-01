import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/features/player/domain/entities/anime_player_source.dart';

/// The `player` route's argument.
class AnimePlayerArgs {
  const AnimePlayerArgs(
    this.source, {
    this.playFromRelease = false,
    this.preferLocalRelease = false,
  });

  /// Resumes an unfinished episode directly in the player without opening the
  /// release picker first.
  factory AnimePlayerArgs.resume(
    WatchProgress progress, {
    int listedEpisodes = 0,
  }) {
    final titles = progress.displayTitles;
    return AnimePlayerArgs(
      AnimePlayerSource(
        animeId: progress.animeId,
        animeTitle: titles.name,
        animeRussian: titles.russian,
        animeEnglish: titles.english,
        sourceTitle: progress.sourceTitle,
        sessionId: 'release',
        fileIndex: progress.fileIndex,
        fileName: progress.fileName,
        magnet: progress.magnet,
        listedEpisodes: listedEpisodes,
      ),
      playFromRelease: true,
      preferLocalRelease: true,
    );
  }

  final AnimePlayerSource source;
  final bool playFromRelease;

  /// Prefers a completed local download on initial launch without preparing
  /// the remote release first (explicit resume from watch history).
  final bool preferLocalRelease;
}
