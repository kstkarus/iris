import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/features/player/domain/entities/player_video_file.dart';
import 'package:iris/shared/online/online_source_link.dart';
import 'package:iris/shared/utils/episode_number.dart';

class AnimePlayerSource {
  const AnimePlayerSource({
    required this.animeId,
    required this.animeTitle,
    required this.sourceTitle,
    required this.sessionId,
    required this.fileIndex,
    required this.fileName,
    this.animeRussian = '',
    this.animeEnglish = '',
    this.magnet = '',
    this.files = const [],
    this.listedEpisodes = 0,
  });

  /// Empty when playback was not started from an anime page.
  final String animeId;
  final String animeTitle;
  final String animeRussian;
  final String animeEnglish;
  final String sourceTitle;
  final String sessionId;
  final int fileIndex;
  final String fileName;

  /// The torrent being played; empty when unknown (no progress is kept).
  final String magnet;

  /// Episodes of the selected source in playback order, including completed
  /// local downloads. Empty for a legacy single-file download session.
  final List<PlayerVideoFile> files;

  /// Episodes of the anime the user's Shikimori list counted when playback
  /// started; 0 when unknown.
  final int listedEpisodes;

  AnimeTitles get animeTitles => AnimeTitles(
    name: animeTitle,
    russian: animeRussian,
    english: animeEnglish,
  );

  /// Identity of the source for watch progress: the torrent, or the anime
  /// for an online release; null without a magnet.
  String? get torrentKey =>
      magnet.trim().isEmpty ? null : sourceProgressKey(magnet);

  /// The playing episode's number, when the source or the name gives one.
  int? get episodeNumber {
    for (final file in files) {
      if (file.index == fileIndex) return file.number;
    }
    return episodeNumberFromFileName(fileName);
  }

  /// The file after the current one, if any.
  PlayerVideoFile? get nextFile {
    final position = files.indexWhere((file) => file.index == fileIndex);
    if (position < 0 || position + 1 >= files.length) return null;
    return files[position + 1];
  }

  AnimePlayerSource withFile(PlayerVideoFile file) {
    return AnimePlayerSource(
      animeId: animeId,
      animeTitle: animeTitle,
      animeRussian: animeRussian,
      animeEnglish: animeEnglish,
      sourceTitle: sourceTitle,
      sessionId: sessionId,
      fileIndex: file.index,
      fileName: file.name,
      magnet: magnet,
      files: files,
      listedEpisodes: listedEpisodes,
    );
  }

  AnimePlayerSource withResolvedFiles(List<PlayerVideoFile> resolvedFiles) {
    final current = resolvedFiles
        .where((file) => file.index == fileIndex)
        .firstOrNull;
    return AnimePlayerSource(
      animeId: animeId,
      animeTitle: animeTitle,
      animeRussian: animeRussian,
      animeEnglish: animeEnglish,
      sourceTitle: sourceTitle,
      sessionId: sessionId,
      fileIndex: fileIndex,
      fileName: current != null && current.name.isNotEmpty
          ? current.name
          : fileName,
      magnet: magnet,
      files: List<PlayerVideoFile>.unmodifiable(resolvedFiles),
      listedEpisodes: listedEpisodes,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is AnimePlayerSource &&
        other.animeId == animeId &&
        other.animeTitle == animeTitle &&
        other.animeRussian == animeRussian &&
        other.animeEnglish == animeEnglish &&
        other.sourceTitle == sourceTitle &&
        other.sessionId == sessionId &&
        other.fileIndex == fileIndex &&
        other.fileName == fileName &&
        other.magnet == magnet &&
        other.listedEpisodes == listedEpisodes &&
        _sameFiles(other.files, files);
  }

  @override
  int get hashCode => Object.hash(
    animeId,
    animeTitle,
    animeRussian,
    animeEnglish,
    sourceTitle,
    sessionId,
    fileIndex,
    fileName,
    magnet,
    Object.hashAll(files),
    listedEpisodes,
  );
}

bool _sameFiles(List<PlayerVideoFile> left, List<PlayerVideoFile> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
