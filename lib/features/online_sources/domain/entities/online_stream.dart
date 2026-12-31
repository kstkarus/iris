import 'package:iris/shared/utils/equality.dart';

enum OnlineStreamFormat { hls, dash, mp4 }

/// A playable link to one episode in one quality. It expires; resolve it
/// again rather than keep it.
class OnlineStream {
  const OnlineStream({
    required this.url,
    required this.quality,
    required this.format,
    this.subtitleUrl,
    this.source = '',
    this.httpHeaders = const {},
  });

  final String url;

  /// The picture's height, e.g. 720.
  final int quality;
  final OnlineStreamFormat format;
  final String? subtitleUrl;

  /// The video server/player that issued [url] (e.g. `AniLibria`, `Aksor`,
  /// `Kodik`, `AnimeJoy`, `AllVideo`, `Alloha`), or empty when unnamed.
  final String source;

  /// Extra HTTP headers required by the media host when opening [url].
  final Map<String, String> httpHeaders;

  @override
  bool operator ==(Object other) {
    return other is OnlineStream &&
        other.url == url &&
        other.quality == quality &&
        other.format == format &&
        other.subtitleUrl == subtitleUrl &&
        other.source == source &&
        sameMap(other.httpHeaders, httpHeaders);
  }

  @override
  int get hashCode => Object.hash(
    url,
    quality,
    format,
    subtitleUrl,
    source,
    Object.hashAllUnordered(
      httpHeaders.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}
