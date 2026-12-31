import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import 'package:iris/shared/logging/app_log.dart';

// Keep the player, WebSocket and signed media requests on the same browser profile.
const allohaUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:138.0) '
    'Gecko/20100101 Firefox/138.0';

const allohaAcceptLanguage = 'ru-RU,ru;q=0.8,en-US;q=0.5,en;q=0.3';

typedef AllohaSocketConnect =
    Future<WebSocket> Function(Uri uri, Map<String, dynamic> headers);

Future<WebSocket> connectAllohaSocket(
  AllohaSocketConnect? connect,
  Uri uri,
  Map<String, dynamic> headers,
) async {
  final client = connect == null ? (HttpClient()..userAgent = null) : null;
  try {
    final pending = connect != null
        ? connect(uri, headers)
        : WebSocket.connect(
            uri.toString(),
            headers: headers,
            customClient: client,
          );
    try {
      return await pending.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      unawaited(
        pending.then<void>((socket) async {
          try {
            await socket.close().timeout(
              const Duration(seconds: 2),
              onTimeout: () {},
            );
          } on Object {
            // The late socket may already be closed.
          }
        }, onError: (Object _, StackTrace _) {}),
      );
      rethrow;
    }
  } finally {
    client?.close();
  }
}

/// A loopback bridge for Alloha, whose HLS requests require a session header.
class AllohaStreamProxy {
  AllohaStreamProxy({required Dio dio, AllohaSocketConnect? connect})
    : _dio = dio,
      _connect = connect;

  final Dio _dio;
  final AllohaSocketConnect? _connect;
  final _sessions = <String, _Session>{};
  final _opening = <_Session>{};
  Future<HttpServer>? _server;

  Future<({Map<int, String> qualities, String subtitle})> open({
    required Uri player,
    required Uri socket,
    required String socketId,
    required String guard,
    required String audioId,
    required Map<int, List<Uri>> qualities,
    required Uri subtitle,
    List<String> playlistTokens = const [],
    int tokenWindowSeconds = 0,
    String? fingerprint,
  }) async {
    if (socket.scheme != 'wss' ||
        socket.host != player.host ||
        socket.userInfo.isNotEmpty ||
        (socket.hasPort && socket.port != 443) ||
        qualities.isEmpty ||
        socketId.isEmpty ||
        guard.isEmpty) {
      throw const FormatException('Invalid Alloha session.');
    }
    final media = [
      for (final mirrors in qualities.values) ...mirrors,
      subtitle,
    ];
    final allowed = {for (final uri in media) uri.host};
    if (media.any((uri) => !_allowed(uri, allowed))) {
      throw const FormatException('Invalid Alloha media URL.');
    }
    final server = await (_server ??=
        HttpServer.bind(InternetAddress.loopbackIPv4, 0)..then((server) {
          server.listen(_serve);
        }));
    final id = randomAllohaHex(24);
    final session = _Session(
      dio: _dio,
      connect: _connect,
      player: player,
      socketUri: socket,
      socketId: socketId,
      guard: guard,
      audioId: audioId,
      initialResolution: '${qualities.keys.first}',
      playlistTokens: playlistTokens
          .where((token) => token.isNotEmpty)
          .toList(growable: false),
      tokenWindowSeconds: tokenWindowSeconds,
      fingerprint: fingerprint,
      allowed: allowed,
      localBase: Uri.parse('http://127.0.0.1:${server.port}/$id/'),
    );
    _opening.add(session);
    try {
      await session.ensureConnected();
      final subtitleLink = session.add(subtitle).toString();
      // A live session is useful only if its playlist is actually accessible.
      await session.checkSubtitle(subtitle);
      Object? failure;
      Uri? playable;
      final unavailable = <int>{};
      for (final entry in qualities.entries) {
        await session.selectResolution('${entry.key}');
        for (final uri in entry.value) {
          try {
            await session.check(uri);
            playable = uri;
            break;
          } on Object catch (error) {
            if (session._edge == null || session._terminated) rethrow;
            failure = error;
          }
        }
        if (playable != null) break;
        unavailable.add(entry.key);
      }
      if (playable == null) {
        throw failure ?? const FormatException('Alloha playlist unavailable.');
      }
      final links = <int, String>{};
      for (final entry in qualities.entries) {
        if (unavailable.contains(entry.key)) continue;
        final mirror =
            entry.value
                .where((uri) => uri.host == playable!.host)
                .firstOrNull ??
            entry.value.firstOrNull;
        if (mirror != null) {
          links[entry.key] = session
              .add(mirror, mirrors: entry.value, quality: entry.key)
              .toString();
        }
      }
      if (session._closed) throw StateError('Alloha session closed.');
      _sessions[id] = session;
      if (_sessions.length > 32) {
        final oldest = _sessions.entries.reduce(
          (a, b) => a.value.lastUsed.isBefore(b.value.lastUsed) ? a : b,
        );
        _sessions.remove(oldest.key);
        await oldest.value.close();
      }
      return (qualities: links, subtitle: subtitleLink);
    } catch (_) {
      await session.close();
      rethrow;
    } finally {
      _opening.remove(session);
    }
  }

  Future<void> _serve(HttpRequest request) async {
    try {
      final parts = request.uri.pathSegments;
      final session = parts.length == 3 ? _sessions[parts[0]] : null;
      final uri = session?.resources[parts[1]];
      if (request.method != 'GET' || session == null || uri == null) {
        request.response.statusCode = HttpStatus.notFound;
      } else {
        await session.serve(uri, request);
      }
    } on _AllohaSessionTerminated {
      try {
        request.response.statusCode = HttpStatus.gone;
      } on Object {
        // The client can disconnect after a response has started.
      }
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.badGateway;
      } on Object {
        // The client can disconnect after a response has started.
      }
    } finally {
      try {
        await request.response.close();
      } on Object {
        // A disconnected player no longer needs the response.
      }
    }
  }

  Future<void> close() async {
    final sessions = [..._opening, ..._sessions.values];
    _opening.clear();
    _sessions.clear();
    for (final session in sessions) {
      await session.close();
    }
    final server = _server;
    _server = null;
    if (server != null) await (await server).close(force: true);
  }
}

class _Session {
  _Session({
    required this.dio,
    required this.connect,
    required this.player,
    required this.socketUri,
    required this.socketId,
    required this.guard,
    required this.audioId,
    required String initialResolution,
    required this.playlistTokens,
    required int tokenWindowSeconds,
    required this.fingerprint,
    required this.allowed,
    required this.localBase,
  }) : _resolution = initialResolution,
       _windowMs = tokenWindowSeconds > 0 ? tokenWindowSeconds * 1000 : 0;

  static const _heartbeatInterval = Duration(seconds: 30);
  static const _resolutionSwitchTimeout = Duration(milliseconds: 500);
  static const _minRefreshMs = 30000;
  static const _refreshMarginMs = 30000;
  static const _windowRefreshRatio = 0.9;

  final Dio dio;
  final AllohaSocketConnect? connect;
  final Uri player;
  final Uri socketUri;
  final String socketId;
  final String guard;
  final String audioId;
  final List<String> playlistTokens;
  final String? fingerprint;
  final int _windowMs;
  final Set<String> allowed;
  final Uri localBase;
  final resources = <String, Uri>{};
  final _resourceIds = <Uri, String>{};
  final _resourceQualities = <Uri, int>{};
  final _alternatives = <Uri, Set<Uri>>{};
  final _preferredMirrors = <Uri, Uri>{};
  final _playlistParents =
      <Uri, Set<({Uri playlist, Uri source, String key})>>{};
  DateTime lastUsed = DateTime.now();
  WebSocket? _socket;
  String _resolution;
  String? _activeResolution;
  String? _edge;
  String? _playlistHash;
  int _playlistTokenCursor = 0;
  int _configUpdates = 0;
  int _ttlMs = 0;
  DateTime? _lastTokenAt;
  DateTime? _sessionStartedAt;
  Future<void>? _connecting;
  Completer<void>? _pendingResolutionUpdate;
  Timer? _idle;
  Timer? _heartbeat;
  bool _closed = false;
  bool _terminated = false;

  Uri add(Uri uri, {List<Uri> mirrors = const [], int? quality}) {
    if (!_allowed(uri, allowed)) {
      throw const FormatException('Invalid media URL.');
    }
    if (resources.length >= 10000) {
      throw const FormatException('Playlist is too large.');
    }
    if (quality != null) {
      _resourceQualities[uri] = quality;
    }
    if (mirrors.isNotEmpty) {
      final alternatives = _alternatives.putIfAbsent(uri, () => <Uri>{});
      for (final mirror in mirrors) {
        if (!_allowed(mirror, allowed)) {
          throw const FormatException('Invalid media URL.');
        }
        if (quality != null) _resourceQualities[mirror] = quality;
        if (mirror != uri) alternatives.add(mirror);
      }
    }
    final id = _resourceIds.putIfAbsent(uri, () {
      final value = '${resources.length}';
      resources[value] = uri;
      return value;
    });
    final name = uri.pathSegments.lastOrNull;
    return localBase.resolve(
      '$id/${name == null || name.isEmpty ? 'resource' : Uri.encodeComponent(name)}',
    );
  }

  Future<void> ensureConnected() async {
    if (_closed) throw StateError('Alloha session closed.');
    if (_terminated) throw const _AllohaSessionTerminated();
    lastUsed = DateTime.now();
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 3), () {
      unawaited(_disconnect());
    });
    if (_edge != null) return;
    await (_connecting ??= _openSocket().whenComplete(
      () => _connecting = null,
    ));
  }

  Future<void> selectResolution(String resolution) async {
    if (_closed) throw StateError('Alloha session closed.');
    if (_terminated) throw const _AllohaSessionTerminated();
    if (_resolution == resolution &&
        _activeResolution == resolution &&
        _edge != null) {
      return;
    }
    _resolution = resolution;
    await ensureConnected();
    if (_activeResolution == resolution) return;
    final ws = _socket;
    if (ws == null) return;
    _playlistHash = null;
    if (_configUpdates > 0 && playlistTokens.isNotEmpty) {
      _playlistTokenCursor++;
    }
    final updated = Completer<void>();
    final previous = _pendingResolutionUpdate;
    if (previous != null && !previous.isCompleted) previous.complete();
    _pendingResolutionUpdate = updated;
    _activeResolution = resolution;
    _sendSocketEvent(ws, 'playback_start', currentTime: _elapsedSeconds());
    try {
      await updated.future.timeout(_resolutionSwitchTimeout);
    } on TimeoutException {
      // Match Alloha's 500ms quality-switch wait: continue if no reply arrives.
    } finally {
      if (identical(_pendingResolutionUpdate, updated)) {
        _pendingResolutionUpdate = null;
      }
    }
  }

  Future<void> _openSocket() async {
    await _disconnect();
    if (_terminated) throw const _AllohaSessionTerminated();
    final now = DateTime.now().millisecondsSinceEpoch;
    final uri = socketUri.replace(
      queryParameters: {
        ...socketUri.queryParameters,
        'sid': socketId,
        'v': '2.1',
        't': '$now',
      },
    );
    final ws = await connectAllohaSocket(connect, uri, {
      'Origin': player.origin,
      'User-Agent': allohaUserAgent,
      'Accept-Language': allohaAcceptLanguage,
    });
    if (_closed) {
      await ws.close();
      throw StateError('Alloha session closed.');
    }
    _socket = ws;
    _sessionStartedAt ??= DateTime.now();
    final ready = Completer<void>();
    ws.listen(
      (message) {
        if (!identical(_socket, ws)) return;
        try {
          final data = jsonDecode(message as String);
          if (data is Map &&
              data['type'] == 'config_update' &&
              data['edge_hash'] is String &&
              (data['edge_hash'] as String).isNotEmpty) {
            _edge = data['edge_hash'] as String;
            _configUpdates++;
            _lastTokenAt = DateTime.now();
            final playlistHash = data['playlist_hash'];
            if (playlistHash is String &&
                playlistHash.isNotEmpty &&
                playlistHash != 'null') {
              _playlistHash = playlistHash;
            } else {
              _playlistHash = null;
              if (_configUpdates > 1 && playlistTokens.isNotEmpty) {
                _playlistTokenCursor++;
              }
            }
            final rawTtl = data['ttl'];
            final ttlSec = rawTtl is num ? rawTtl.toInt() : 0;
            if (ttlSec > 0) _ttlMs = ttlSec * 1000;
            if (!ready.isCompleted) ready.complete();
            final pending = _pendingResolutionUpdate;
            if (pending != null && !pending.isCompleted) {
              _pendingResolutionUpdate = null;
              pending.complete();
            }
          }
        } on Object {
          /* Ignore unrelated socket messages. */
        }
      },
      onError: (Object error) {
        if (!ready.isCompleted) ready.completeError(error);
      },
      onDone: () {
        final code = ws.closeCode;
        // Server application close codes (e.g. 4005) reject this session
        // permanently; retrying the same sid only triggers rate limits.
        final fatal = code != null && code >= 4000 && code < 5000;
        if (fatal || !_closed) {
          appLog.log(
            'Alloha WS closed on ${player.host} (code=$code, fatal=$fatal, res=$_resolution)',
            name: 'iris.online.alloha',
            level: fatal ? 'WARN' : 'INFO',
          );
        }
        if (fatal) {
          _terminated = true;
          _idle?.cancel();
        }
        if (identical(_socket, ws)) _clearSocketState();
        if (!ready.isCompleted) {
          ready.completeError(
            fatal
                ? _AllohaSessionTerminated(
                    'Alloha session closed ($code ${ws.closeReason}).',
                  )
                : FormatException(
                    'Alloha session closed ($code ${ws.closeReason}).',
                  ),
          );
        }
      },
    );
    _activeResolution = _resolution;
    _sendSocketEvent(ws, 'playback_start', currentTime: _elapsedSeconds());
    try {
      await ready.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      if (identical(_socket, ws)) await _disconnect();
      rethrow;
    }
    if (_closed || !identical(_socket, ws)) {
      if (_closed) throw StateError('Alloha session closed.');
      return;
    }
    _sendSocketEvent(ws, 'resumed', currentTime: _elapsedSeconds());
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(_heartbeatInterval, (timer) {
      final active = _socket;
      if (_closed || _terminated || active == null || !identical(active, ws)) {
        timer.cancel();
        return;
      }
      final elapsed = _elapsedSeconds();
      _sendSocketEvent(active, 'playing', currentTime: elapsed);
      if (_needsTokenRefresh()) {
        _sendSocketEvent(active, 'playback_start', currentTime: elapsed);
      }
    });
  }

  int _elapsedSeconds() {
    final started = _sessionStartedAt;
    return started == null ? 0 : DateTime.now().difference(started).inSeconds;
  }

  void _sendSocketEvent(WebSocket ws, String type, {required int currentTime}) {
    try {
      ws.add(
        jsonEncode({
          'type': type,
          'current_time': currentTime,
          'resolution': _resolution,
          'track_id': audioId,
          'speed': 1,
          'subtitle': -1,
          'ts': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } on Object {
      // Socket may have closed concurrently.
    }
  }

  bool _needsTokenRefresh() {
    if (_windowMs <= 0) return false;
    if (_ttlMs > 0 && _ttlMs <= _windowMs) return false;
    final last = _lastTokenAt;
    if (last == null) return false;
    final refreshAfterMs = _ttlMs > 0
        ? max(_minRefreshMs, _windowMs - _refreshMarginMs)
        : max(_minRefreshMs, (_windowMs * _windowRefreshRatio).round());
    return DateTime.now().difference(last).inMilliseconds >= refreshAfterMs;
  }

  String? _controlsTokenFor(Uri uri) {
    if (_isPlaylist(uri)) {
      final hash = _playlistHash;
      if (hash != null && hash.isNotEmpty) return hash;
      if (playlistTokens.isNotEmpty) {
        final token =
            playlistTokens[_playlistTokenCursor % playlistTokens.length];
        _playlistTokenCursor++;
        return token;
      }
      return _edge ?? fingerprint;
    }
    return _edge ?? fingerprint;
  }

  void _clearSocketState() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _socket = null;
    _activeResolution = null;
    _edge = null;
    _playlistHash = null;
    _ttlMs = 0;
    _configUpdates = 0;
    _lastTokenAt = null;
    final pending = _pendingResolutionUpdate;
    _pendingResolutionUpdate = null;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  Future<void> _disconnect() async {
    final ws = _socket;
    _clearSocketState();
    if (ws != null) {
      try {
        await ws.close().timeout(const Duration(seconds: 2), onTimeout: () {});
      } on Object {
        // The peer may already have disconnected.
      }
    }
  }

  Future<Response<ResponseBody>> _fetch(Uri uri, {String? range}) async {
    if (!_allowed(uri, allowed)) {
      throw const FormatException('Invalid media URL.');
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      await ensureConnected();
      final socket = _socket;
      final controls = _controlsTokenFor(uri);
      final response = await dio.getUri<ResponseBody>(
        uri,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          validateStatus: (_) => true,
          headers: {
            'Origin': player.origin,
            'Referer': player.toString(),
            'User-Agent': allohaUserAgent,
            'Accept-Language': allohaAcceptLanguage,
            'Authorizations': 'Bearer $guard',
            'Accepts-Controls': ?controls,
            'Range': ?range,
          },
        ),
      );
      if ((response.statusCode == 401 ||
              response.statusCode == 403 ||
              response.statusCode == 410) &&
          attempt == 0) {
        appLog.log(
          'Alloha CDN HTTP ${response.statusCode} on ${uri.host} (res=$_resolution), reconnecting WS',
          name: 'iris.online.alloha',
          level: 'WARN',
        );
        await response.data?.stream.drain<void>();
        if (identical(_socket, socket)) await _disconnect();
        continue;
      }
      return response;
    }
    throw const FormatException('Alloha session refused.');
  }

  Future<void> check(Uri uri) async {
    final response = await _fetch(uri);
    if (response.statusCode != 200) {
      await response.data?.stream.drain<void>();
      throw FormatException(
        'Alloha playlist refused (HTTP ${response.statusCode}).',
      );
    }
    final text = await _readText(response);
    if (!text.startsWith('#EXTM3U')) {
      throw const FormatException('Invalid Alloha playlist.');
    }
  }

  Future<void> checkSubtitle(Uri uri) async {
    final response = await _fetch(uri);
    if (response.statusCode != 200) {
      await response.data?.stream.drain<void>();
      throw FormatException(
        'Alloha subtitle refused (HTTP ${response.statusCode}).',
      );
    }
    final text = await _readText(response);
    if (!text.trimLeft().startsWith('WEBVTT')) {
      throw const FormatException('Invalid Alloha subtitle.');
    }
  }

  Future<String> _readText(Response<ResponseBody> response) async {
    final bytes = <int>[];
    await for (final chunk in response.data!.stream) {
      bytes.addAll(chunk);
      if (bytes.length > 2 * 1024 * 1024) {
        throw const FormatException('Playlist is too large.');
      }
    }
    return utf8.decode(bytes);
  }

  Stream<Uri> _playlistCandidates(Uri uri, [Set<Uri>? ancestors]) async* {
    final visited = {...?ancestors};
    if (!visited.add(uri)) return;
    final emitted = <Uri>{};
    for (final candidate in <Uri>{
      ?_preferredMirrors[uri],
      uri,
      ...?_alternatives[uri],
    }) {
      if (emitted.add(candidate)) yield candidate;
    }
    for (final parent in _playlistParents[uri]?.toList() ?? []) {
      await for (final candidate in _playlistCandidates(
        parent.playlist,
        visited,
      )) {
        if (candidate == parent.source) continue;
        final child = await _matchingPlaylist(candidate, parent.key);
        if (child == null || !emitted.add(child)) continue;
        _alternatives.putIfAbsent(uri, () => <Uri>{}).add(child);
        yield child;
      }
    }
  }

  Future<Uri?> _matchingPlaylist(Uri parent, String key) async {
    var receivedResponse = false;
    try {
      final response = await _fetch(parent);
      receivedResponse = true;
      if (response.statusCode != HttpStatus.ok || response.data == null) {
        await response.data?.stream.drain<void>();
        return null;
      }
      final text = await _readText(response);
      if (!text.startsWith('#EXTM3U')) return null;
      final matches = <Uri>[];
      _mapPlaylist(text, (reference, candidateKey) {
        if (candidateKey == key) {
          final child = _resolve(parent, reference);
          if (_isPlaylist(child)) matches.add(child);
        }
        return reference;
      });
      if (matches.length == 1 && _allowed(matches.single, allowed)) {
        return matches.single;
      }
    } on _AllohaSessionTerminated {
      rethrow;
    } on Exception {
      if (!receivedResponse && _edge == null) rethrow;
    }
    return null;
  }

  Future<void> serve(Uri uri, HttpRequest request) async {
    final quality = _resourceQualities[uri];
    if (quality != null) {
      await selectResolution('$quality');
    }
    final isPlaylist = _isPlaylist(uri);
    final candidates = isPlaylist
        ? _playlistCandidates(uri)
        : Stream.value(uri);
    Response<ResponseBody>? response;
    var resolvedUri = uri;
    String? playlistText;
    int? firstFailureStatus;
    await for (final candidate in candidates) {
      resolvedUri = candidate;
      var receivedResponse = false;
      try {
        response = await _fetch(
          resolvedUri,
          range: isPlaylist ? null : request.headers.value('range'),
        );
        receivedResponse = true;
        if (!isPlaylist) break;
        if (response.statusCode == HttpStatus.ok && response.data != null) {
          final text = await _readText(response);
          if (text.startsWith('#EXTM3U')) {
            playlistText = text;
            if (resolvedUri == uri) {
              _preferredMirrors.remove(uri);
            } else {
              _preferredMirrors[uri] = resolvedUri;
            }
            break;
          }
          firstFailureStatus ??= HttpStatus.badGateway;
          continue;
        }
        final status = response.statusCode ?? HttpStatus.badGateway;
        firstFailureStatus ??= status >= 200 && status < 300
            ? HttpStatus.badGateway
            : status;
        await response.data?.stream.drain<void>();
      } on _AllohaSessionTerminated {
        rethrow;
      } on Exception {
        if (!receivedResponse && _edge == null) rethrow;
      }
    }
    request.response.headers.set('Cache-Control', 'no-store');
    if (response == null || (isPlaylist && playlistText == null)) {
      request.response.statusCode = firstFailureStatus ?? HttpStatus.badGateway;
      return;
    }
    final status = response.statusCode ?? 502;
    request.response.statusCode = status;
    if (status < 200 || status >= 300 || response.data == null) {
      await response.data?.stream.drain<void>();
      return;
    }
    for (final header in [
      'content-type',
      if (!isPlaylist) 'content-range',
      if (!isPlaylist) 'accept-ranges',
    ]) {
      final value = response.headers.value(header);
      if (value != null) request.response.headers.set(header, value);
    }
    if (isPlaylist) {
      final lines = _mapPlaylist(
        playlistText!,
        (reference, key) => _rewrite(uri, resolvedUri, reference, key),
      );
      request.response.headers.contentType = ContentType(
        'application',
        'vnd.apple.mpegurl',
        charset: 'utf-8',
      );
      request.response.write(lines);
    } else {
      await request.response.addStream(response.data!.stream);
    }
  }

  String _rewrite(Uri playlist, Uri base, String reference, String key) {
    final child = _resolve(base, reference);
    final local = add(child);
    if (_isPlaylist(child)) {
      final parents = _playlistParents.putIfAbsent(child, () => {});
      parents.add((playlist: playlist, source: base, key: key));
    }
    final digest = sha256.convert(utf8.encode(reference)).toString();
    return '../${local.pathSegments[1]}/$digest-${Uri.encodeComponent(local.pathSegments.last)}';
  }

  Future<void> close() async {
    _closed = true;
    _idle?.cancel();
    await _disconnect();
  }
}

bool _isPlaylist(Uri uri) => uri.path.toLowerCase().endsWith('.m3u8');

String _mapPlaylist(
  String text,
  String Function(String reference, String key) map,
) {
  final uriAttribute = RegExp(r'URI="([^"]+)"');
  String? streamInfo;
  return text
      .split('\n')
      .map((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return line;
        if (!trimmed.startsWith('#')) {
          final key = 'stream:${streamInfo ?? ''}';
          streamInfo = null;
          return map(trimmed, key);
        }
        if (trimmed.startsWith('#EXT-X-STREAM-INF:')) {
          streamInfo = _playlistTagKey(trimmed);
        }
        if (!uriAttribute.hasMatch(line)) return line;
        final key = 'tag:${_playlistTagKey(trimmed)}';
        return line.replaceAllMapped(
          uriAttribute,
          (match) => 'URI="${map(match.group(1)!, key)}"',
        );
      })
      .join('\n');
}

String _playlistTagKey(String tag) {
  final colon = tag.indexOf(':');
  if (colon < 0) return tag;
  final attributes = <String, String>{};
  final pattern = RegExp(r'([A-Z0-9-]+)=("[^"]*"|[^,]*)');
  for (final match in pattern.allMatches(tag.substring(colon + 1))) {
    attributes[match.group(1)!] = match.group(2)!;
  }
  attributes.remove('URI');
  // The same resolution can have different bitrates on different mirrors.
  if (tag.startsWith('#EXT-X-STREAM-INF:') &&
      attributes.containsKey('RESOLUTION')) {
    attributes.remove('BANDWIDTH');
    attributes.remove('AVERAGE-BANDWIDTH');
  }
  final names = attributes.keys.toList()..sort();
  return '${tag.substring(0, colon)}:${names.map((name) => '$name=${attributes[name]}').join(',')}';
}

Uri _resolve(Uri base, String reference) {
  final parsed = Uri.tryParse(reference);
  if (reference.startsWith('//')) return Uri.parse('${base.scheme}:$reference');
  if (parsed != null && (parsed.isScheme('http') || parsed.isScheme('https'))) {
    return parsed;
  }
  if (parsed != null && !parsed.hasScheme) return base.resolveUri(parsed);
  return base.resolve('./$reference');
}

bool isAllowedAllohaMediaUri(Uri uri) =>
    _allowed(uri, {uri.host.toLowerCase()});

bool _allowed(Uri uri, Set<String> hosts) {
  final host = uri.host.toLowerCase();
  return uri.scheme == 'https' &&
      hosts.contains(host) &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443) &&
      host.contains('.') &&
      InternetAddress.tryParse(host) == null &&
      !host.endsWith('.local') &&
      !host.endsWith('.localhost') &&
      !host.endsWith('.internal');
}

class _AllohaSessionTerminated extends FormatException {
  const _AllohaSessionTerminated([
    super.message = 'Alloha session terminated.',
  ]);
}

String randomAllohaHex(int bytes) {
  final random = Random.secure();
  return List.generate(
    bytes,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}
