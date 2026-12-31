enum PlayerEngineFailure {
  generic,
  firstFrameTimeout,
  network,
  timeout,
  blocked,
  serverError,
  streamUnavailable,
  unsupportedFormat,
}

final _blockedStatusPattern = RegExp(r'\b(403|429|451)\b');
final _unavailableStatusPattern = RegExp(r'\b(404|410)\b');
final _serverStatusPattern = RegExp(r'\b(50[0-4]|52\d)\b');

/// Maps an mpv/FFmpeg error line onto a user-meaningful [PlayerEngineFailure].
PlayerEngineFailure classifyMpvError(String error) {
  final lower = error.toLowerCase();
  if (_blockedStatusPattern.hasMatch(lower) ||
      lower.contains('forbidden') ||
      lower.contains('too many requests')) {
    return PlayerEngineFailure.blocked;
  }
  if (_unavailableStatusPattern.hasMatch(lower) ||
      lower.contains('not found')) {
    return PlayerEngineFailure.streamUnavailable;
  }
  if (_serverStatusPattern.hasMatch(lower) ||
      lower.contains('server error') ||
      lower.contains('bad gateway') ||
      lower.contains('service unavailable')) {
    return PlayerEngineFailure.serverError;
  }
  if (lower.contains('timed out') || lower.contains('timeout')) {
    return PlayerEngineFailure.timeout;
  }
  if (lower.contains('connection reset') ||
      lower.contains('connection refused') ||
      lower.contains('failed to resolve') ||
      lower.contains('name or service not known') ||
      lower.contains('network is unreachable') ||
      lower.contains('no route to host') ||
      lower.contains('broken pipe') ||
      lower.contains('tls') ||
      lower.contains('ssl') ||
      lower.contains('tcp:') ||
      lower.contains('http error')) {
    return PlayerEngineFailure.network;
  }
  if (lower.contains('recognize file format') ||
      lower.contains('unrecognized') ||
      lower.contains('unsupported') ||
      lower.contains('invalid data found') ||
      lower.contains('no video or audio')) {
    return PlayerEngineFailure.unsupportedFormat;
  }
  return PlayerEngineFailure.generic;
}
