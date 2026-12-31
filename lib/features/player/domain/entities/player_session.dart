import 'package:iris/shared/utils/equality.dart';

class PlayerSession {
  const PlayerSession({
    required this.sessionId,
    required this.streamUrl,
    this.qualities = const [],
    this.quality,
    this.servers = const [],
    this.server,
    this.subtitleUrl,
    this.httpHeaders = const {},
  });

  final String sessionId;
  final String streamUrl;

  /// The picture heights the file is offered in, tallest first; empty when
  /// there is no choice (a torrent, a download).
  final List<int> qualities;

  /// The height [streamUrl] plays in, when it is one of [qualities].
  final int? quality;

  /// The video servers/mirrors the episode is offered on, preferred first;
  /// empty when the source has no named servers (torrents, downloads).
  final List<String> servers;

  /// The server [streamUrl] plays from, when [servers] names them.
  final String? server;
  final String? subtitleUrl;

  /// Extra HTTP headers required by the media host when opening [streamUrl].
  final Map<String, String> httpHeaders;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is PlayerSession &&
        other.sessionId == sessionId &&
        other.streamUrl == streamUrl &&
        other.subtitleUrl == subtitleUrl &&
        other.quality == quality &&
        other.server == server &&
        sameList(other.qualities, qualities) &&
        sameList(other.servers, servers) &&
        sameMap(other.httpHeaders, httpHeaders);
  }

  @override
  int get hashCode => Object.hash(
    sessionId,
    streamUrl,
    quality,
    server,
    subtitleUrl,
    Object.hashAll(qualities),
    Object.hashAll(servers),
    Object.hashAllUnordered(
      httpHeaders.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}
