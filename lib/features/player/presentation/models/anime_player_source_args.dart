import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';

class AnimePlayerSourceArgs {
  const AnimePlayerSourceArgs({
    required this.animeId,
    required this.animeTitles,
    required this.sourceTitle,
    required this.magnet,
    this.posterUrl = '',
    this.initialDownloadMode = false,
  });

  /// Opens the release of [progress] in the episode picker (for example,
  /// "Play next" after a finished episode).
  AnimePlayerSourceArgs.fromProgress(WatchProgress progress)
    : this(
        animeId: progress.animeId,
        animeTitles: progress.displayTitles,
        sourceTitle: progress.sourceTitle,
        magnet: progress.magnet,
      );

  final String animeId;
  final AnimeTitles animeTitles;
  final String sourceTitle;
  final String magnet;
  final String posterUrl;

  final bool initialDownloadMode;
}
