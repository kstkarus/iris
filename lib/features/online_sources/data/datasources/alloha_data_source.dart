import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/parser.dart' show parse;

import 'package:iris/features/online_sources/data/datasources/alloha_stream_proxy.dart';
import 'package:iris/features/online_sources/data/models/video_link_dto.dart';
import 'package:iris/shared/logging/app_log.dart';
import 'package:iris/shared/network/dio_exception_mapper.dart';
import 'package:iris/shared/network/network_exceptions.dart';
import 'package:iris/shared/utils/json_read.dart';

/// The subtitle translation selected by the site and its available episodes.
typedef AllohaEpisodes = ({
  String translationId,
  String translation,
  Map<int, int> videoIds,
});

class AllohaDataSource {
  AllohaDataSource({
    required Dio dio,
    AllohaSocketConnect? connect,
    String Function()? generateFingerprint,
  }) : _dio = dio,
       _proxy = AllohaStreamProxy(dio: dio, connect: connect),
       _generateFingerprint = generateFingerprint ?? _defaultAllohaFingerprint;

  final Dio _dio;
  final AllohaStreamProxy _proxy;
  final String Function() _generateFingerprint;
  final _guards = <String, String>{};
  static const _maxCachedGuards = 16;

  static String _defaultAllohaFingerprint() => randomAllohaHex(32);

  Future<AllohaEpisodes?> episodes(String playerUrl) async {
    final uri = Uri.tryParse(playerUrl);
    if (uri == null || !isAllohaPlayer(uri)) {
      throw const ResourceNotFoundException('Unsupported Alloha player URL.');
    }
    final html = await _getText(uri, referer: 'https://otakujoy.fun/');
    final parsed = _episodesFromHtml(html);
    if (parsed == null) {
      final hasFileList = html.contains('fileList');
      final title = RegExp(
        r'<title[^>]*>([^<]*)</title>',
        caseSensitive: false,
      ).firstMatch(html)?.group(1)?.trim();
      appLog.log(
        'Alloha returned no subtitle episodes for ${uri.host} '
        '(htmlLen=${html.length}, hasFileList=$hasFileList, title=${title ?? ''})',
        name: 'iris.online.alloha',
        level: 'WARN',
      );
    }
    return parsed;
  }

  AllohaEpisodes? _episodesFromHtml(String html) {
    final match = RegExp(
      r"""const\s+fileList\s*=\s*JSON\.parse\(\s*(['"])((?:\\.|(?!\1)[^\\])*)\1\s*\)""",
      dotAll: true,
    ).firstMatch(html);
    if (match == null) return null;
    final quote = match.group(1)!;
    final raw = match.group(2)!;
    final literal = quote == "'"
        ? raw.replaceAll(r"\'", "'")
        : raw.replaceAllMapped(RegExp(r'''\\(["'\\])'''), (m) => m.group(1)!);
    final Object? decoded;
    try {
      decoded = jsonDecode(literal);
    } on FormatException {
      throw const RemoteResponseException('Alloha episode list is invalid.');
    }
    final fileList = jsonMap(decoded);
    final active = jsonMap(fileList['active']);
    final translation = jsonString(active['translation']).trim();
    final translationId = jsonIntOrNull(active['id_translation']);
    if (translationId == null ||
        translationId <= 0 ||
        !RegExp(
          r'субтитр|subtitle',
          caseSensitive: false,
        ).hasMatch(translation)) {
      return null;
    }
    final videoIds = <int, int>{};
    if (fileList['type'] == 'movie') {
      final id = jsonIntOrNull(active['id']);
      if (id != null && id > 0) videoIds[1] = id;
    } else if (fileList['type'] == 'serial') {
      final season = jsonIntOrNull(active['seasons']);
      if (season == null || season <= 0) return null;
      final all = jsonMap(fileList['all']);
      final selected = jsonMap(all['t$translationId']);
      final seasons = jsonMap(selected['file']);
      final episodes = jsonMap(seasons['$season']);
      for (final MapEntry(:key, :value) in episodes.entries) {
        final number = int.tryParse('$key');
        final episode = jsonMap(value);
        final id = jsonIntOrNull(episode['id']);
        final actualNumber = jsonIntOrNull(episode['episode']);
        final actualSeason = jsonIntOrNull(episode['seasons']);
        final actualTranslation = jsonIntOrNull(episode['id_translation']);
        if (number == null ||
            number <= 0 ||
            id == null ||
            id <= 0 ||
            actualNumber != number ||
            actualSeason != season ||
            actualTranslation != translationId) {
          continue;
        }
        videoIds[number] = id;
      }
    }
    if (videoIds.isEmpty) return null;
    return (
      translationId: '$translationId',
      translation: translation,
      videoIds: videoIds,
    );
  }

  Future<List<VideoLinkDto>> links(
    String playerUrl, {
    required int videoId,
  }) async {
    final player = Uri.tryParse(playerUrl);
    if (player == null || !isAllohaPlayer(player)) {
      throw const ResourceNotFoundException('Unsupported Alloha player URL.');
    }
    final html = await _getText(player, referer: 'https://otakujoy.fun/');
    if (!(_episodesFromHtml(html)?.videoIds.values.contains(videoId) ??
        false)) {
      throw const ResourceNotFoundException('Alloha episode is unavailable.');
    }
    final document = parse(html);
    final viewport = document
        .querySelector('meta[name="viewporti"]')
        ?.attributes['content'];
    final app =
        (document.querySelector('script[src*="/build/app."]') ??
                document.querySelector('script[src*="/app."]'))
            ?.attributes['src'];
    final token = player.queryParameters['token'];
    if (viewport == null ||
        viewport.isEmpty ||
        viewport.length > 4096 ||
        app == null ||
        token == null ||
        token.isEmpty) {
      throw const RemoteResponseException('Alloha player session is invalid.');
    }
    final appUri = player.resolve(app);
    if (appUri.origin != player.origin) {
      throw const RemoteResponseException('Alloha player script is invalid.');
    }
    final guard = await _readGuard(appUri, referer: player.toString());
    final pageParams = _parseUserParams(html);
    final fingerprint = _generateFingerprint();
    final Response<String> response;
    try {
      response = await _dio.postUri<String>(
        player.resolve('/bnsi/movies/$videoId'),
        data: {
          'token': token,
          'av1': 'true',
          'autoplay': '0',
          'audio': '',
          'subtitle': '',
          if (pageParams.refToken != null && pageParams.refToken!.isNotEmpty)
            '_ref': pageParams.refToken,
          if (pageParams.loadId != null && pageParams.loadId!.isNotEmpty)
            'lid': pageParams.loadId,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: {
            'Origin': player.origin,
            'Referer': player.toString(),
            'User-Agent': allohaUserAgent,
            'Accept-Language': allohaAcceptLanguage,
            'X-Requested-With': 'XMLHttpRequest',
            'Sec-Fetch-Dest': 'empty',
            'Sec-Fetch-Mode': 'cors',
            'Sec-Fetch-Site': 'same-origin',
            'Borth': '$fingerprint|${_viewportSignature(viewport)}',
          },
        ),
      );
    } on DioException catch (error) {
      throw mapDioException(error);
    }
    if (response.statusCode != 200) {
      appLog.log(
        'Alloha /bnsi/movies/$videoId refused (HTTP ${response.statusCode}) on ${player.host}',
        name: 'iris.online.alloha',
        level: 'WARN',
      );
      throw RemoteResponseException(
        'Alloha video request was refused.',
        statusCode: response.statusCode,
      );
    }
    final Map<Object?, Object?> data;
    try {
      data = jsonMap(jsonDecode(response.data ?? ''));
    } on FormatException {
      throw const RemoteResponseException('Alloha video response is invalid.');
    }
    final sources = data['hlsSource'];
    final tracks = data['tracks'];
    if (sources is! List || tracks is! List) {
      throw const RemoteResponseException('Alloha video has no tracks.');
    }
    final source = sources
        .map(jsonMap)
        .where(
          (source) =>
              jsonString(source['label']).toLowerCase().contains('japanese'),
        )
        .firstOrNull;
    final subtitles = tracks
        .map(jsonMap)
        .where(
          (track) =>
              track['kind'] == 'captions' &&
              {
                'ru',
                'rus',
              }.contains(jsonString(track['language']).toLowerCase()),
        )
        .toList();
    final fullSubtitles = subtitles.where((track) {
      final label = jsonString(track['label']).toLowerCase();
      return !label.contains('надписи') && !label.contains('forced');
    }).toList();
    final subtitle =
        fullSubtitles.where((track) => track['default'] == true).firstOrNull ??
        fullSubtitles.firstOrNull;
    final qualities = <int, List<Uri>>{};
    final reserve = jsonMap(source?['reserve']);
    for (final entry in jsonMap(source?['quality']).entries) {
      final quality = int.tryParse('${entry.key}');
      final backup = jsonString(reserve[entry.key]);
      final primaryMirrors = jsonString(
        entry.value,
      ).split(' or ').map(_parseAllohaUri).whereType<Uri>();
      final backupMirrors = backup
          .split(' or ')
          .map(_parseAllohaUri)
          .whereType<Uri>()
          .where(isAllowedAllohaMediaUri);
      final mirrors = {...primaryMirrors, ...backupMirrors}.toList();
      if (quality != null && quality > 0 && mirrors.isNotEmpty) {
        qualities[quality] = mirrors;
      }
    }
    final subtitleUri = _parseAllohaUri(jsonString(subtitle?['src']));
    final rawSocket = jsonString(data['pnr']).trim();
    final socket = rawSocket.isEmpty ? null : Uri.tryParse(rawSocket);
    final socketId = jsonString(data['pnk']).trim();
    final audioId = source?['audioId']?.toString() ?? '';
    final playlistTokens = <String>[
      if (data['pnc'] is List)
        for (final item in data['pnc'] as List)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final tokenWindowSeconds = jsonIntOrNull(data['pnw']) ?? 0;
    if (qualities.isEmpty || subtitleUri == null || audioId.isEmpty) {
      throw const RemoteResponseException(
        'Alloha Japanese audio or Russian subtitles are unavailable.',
      );
    }
    if (socket == null || socketId.isEmpty) {
      appLog.log(
        'Alloha /bnsi/movies/$videoId omitted WS session (pnr=${rawSocket.isNotEmpty}, pnk=${socketId.isNotEmpty})',
        name: 'iris.online.alloha',
        level: 'WARN',
      );
      throw const RemoteResponseException(
        'Alloha video session was not issued.',
        statusCode: 429,
      );
    }
    final ({Map<int, String> qualities, String subtitle}) result;
    try {
      result = await _proxy.open(
        player: player,
        socket: socket,
        socketId: socketId,
        guard: guard,
        audioId: audioId,
        playlistTokens: playlistTokens,
        tokenWindowSeconds: tokenWindowSeconds,
        fingerprint: fingerprint,
        qualities: qualities,
        subtitle: subtitleUri.replace(
          query: [
            if (subtitleUri.hasQuery && subtitleUri.query.isNotEmpty)
              subtitleUri.query,
            't=${Uri.encodeQueryComponent(guard)}',
            'b=$fingerprint',
          ].join('&'),
        ),
      );
    } on DioException catch (error) {
      throw mapDioException(error);
    } on FormatException catch (error) {
      appLog.log(
        'Alloha proxy open failed on ${player.host}: ${error.message}',
        name: 'iris.online.alloha',
        level: 'WARN',
      );
      throw RemoteResponseException(
        'Alloha video session is unavailable: ${error.message}',
        statusCode: _extractHttpStatus(error.message),
      );
    } on TimeoutException {
      appLog.log(
        'Alloha proxy open timed out on ${player.host}',
        name: 'iris.online.alloha',
        level: 'WARN',
      );
      throw const NetworkRequestException(
        'Alloha video session timed out.',
        isTimeout: true,
      );
    } on Object catch (error) {
      appLog.log(
        'Alloha proxy open failed on ${player.host}',
        name: 'iris.online.alloha',
        level: 'WARN',
        error: error,
      );
      throw const RemoteResponseException(
        'Alloha video session is unavailable.',
      );
    }
    final links = [
      for (final entry in result.qualities.entries)
        VideoLinkDto(
          url: entry.value,
          quality: entry.key,
          kind: VideoLinkKind.hls,
          subtitleUrl: result.subtitle,
        ),
    ];
    links.sort((a, b) => b.quality.compareTo(a.quality));
    return links;
  }

  Future<void> close() => _proxy.close();

  Future<String> _readGuard(Uri appUri, {required String referer}) async {
    final key = appUri.toString();
    final cached = _guards[key];
    if (cached != null) return cached;
    final script = (await _getText(appUri, referer: referer)).replaceAllMapped(
      RegExp(r'\\x([0-9a-fA-F]{2})'),
      (match) => String.fromCharCode(int.parse(match.group(1)!, radix: 16)),
    );
    // Prefer a single long guard literal; fall back to the 340-420 char alphanumeric API key.
    final guards = RegExp(
      r'''['"]([A-Za-z0-9+/=_-]{200,})['"]''',
    ).allMatches(script).map((match) => match.group(1)!).toList();
    final guard = guards.length == 1
        ? guards.single
        : guards.where(RegExp(r'^[A-Za-z0-9]{340,420}$').hasMatch).firstOrNull;
    if (guard == null) {
      throw const RemoteResponseException(
        'Alloha player guard is unavailable.',
      );
    }
    if (_guards.length >= _maxCachedGuards) {
      _guards.remove(_guards.keys.first);
    }
    _guards[key] = guard;
    return guard;
  }

  Future<String> _getText(Uri uri, {required String referer}) async {
    final Response<String> response;
    try {
      response = await _dio.getUri<String>(
        uri,
        options: Options(
          headers: {
            'Referer': referer,
            'User-Agent': allohaUserAgent,
            'Accept-Language': allohaAcceptLanguage,
          },
        ),
      );
    } on DioException catch (error) {
      throw mapDioException(error);
    }
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw RemoteResponseException(
        'Alloha answered $status.',
        statusCode: status,
      );
    }
    return response.data ?? '';
  }
}

({String? refToken, String? loadId}) _parseUserParams(String html) {
  final block = RegExp(
    r'userParam\s*=\s*\{[^}]*\}',
    dotAll: true,
  ).firstMatch(html)?.group(0);
  if (block == null) return (refToken: null, loadId: null);
  final refToken = RegExp(
    r'''refToken\s*:\s*(['"])([^'"]*)\1''',
  ).firstMatch(block)?.group(2);
  final loadId = RegExp(
    r'''loadId\s*:\s*(['"])([^'"]*)\1''',
  ).firstMatch(block)?.group(2);
  return (refToken: refToken, loadId: loadId);
}

Uri? _parseAllohaUri(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('//')) return Uri.tryParse('https:$trimmed');
  return Uri.tryParse(trimmed);
}

int? _extractHttpStatus(String message) {
  final match = RegExp(r'\bHTTP (\d{3})\b').firstMatch(message);
  return match == null ? null : int.tryParse(match.group(1)!);
}

String _viewportSignature(String value) {
  String inverse(
    String value,
    int Function(int, int) group, {
    required bool descending,
  }) {
    final groups = List.generate(value.length, (i) => group(i, value.length));
    final counts = <int, int>{};
    for (final group in groups) {
      counts[group] = (counts[group] ?? 0) + 1;
    }
    final keys = counts.keys.toList()
      ..sort((a, b) => descending ? b.compareTo(a) : a.compareTo(b));
    final starts = <int, int>{};
    var offset = 0;
    for (final key in keys) {
      starts[key] = offset;
      offset += counts[key]!;
    }
    return groups.map((group) {
      final index = starts[group]!;
      starts[group] = index + 1;
      return value[index];
    }).join();
  }

  int trailing(int index, int length) {
    if (index == 0) return (length - 1).bitLength;
    var count = 0;
    while (index.isEven) {
      count++;
      index >>= 1;
    }
    return count;
  }

  final reversed = inverse(
    inverse(value, (i, _) => i.bitLength, descending: true),
    trailing,
    descending: false,
  );
  bool prime(int n) {
    if (n < 2) return false;
    for (var i = 2; i * i <= n; i++) {
      if (n % i == 0) return false;
    }
    return true;
  }

  var modulus = reversed.length + 1;
  while (!prime(modulus)) {
    modulus++;
  }
  final result = List<String>.filled(reversed.length, '');
  var cursor = 0;
  for (var i = 0; i < reversed.length;) {
    cursor = (cursor + 2) % modulus;
    if (cursor < reversed.length && result[cursor].isEmpty) {
      result[cursor] = reversed[i++];
    }
  }
  return result.join();
}

bool isAllohaPlayer(Uri uri) {
  final host = uri.host.toLowerCase();
  return uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443) &&
      (host.endsWith('.stravers.live') ||
          host.endsWith('.stloadi.live') ||
          host.endsWith('.alloha.tv'));
}
