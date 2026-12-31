import 'dart:collection';
import 'dart:developer' as developer;

/// A single sanitized entry stored in [AppDiagnosticLog].
final class AppLogEntry {
  AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.name,
    required this.message,
    this.error,
    this.repeatCount = 1,
  });

  final DateTime timestamp;
  final String level;
  final String name;
  final String message;
  final String? error;
  int repeatCount;

  String format() {
    final time = _formatTime(timestamp);
    final suffix = repeatCount > 1 ? ' (x$repeatCount)' : '';
    final err = error == null || error!.isEmpty ? '' : ' | $error';
    return '$time [$level] [$name] $message$err$suffix';
  }
}

/// Lightweight in-memory ring buffer for recent diagnostic logs.
///
/// Nothing is written to disk and sensitive values (tokens, cookies, signed
/// query parameters, opaque CDN path blobs) are stripped before buffering so
/// users can safely copy and share reports from release builds.
class AppDiagnosticLog {
  AppDiagnosticLog({this.maxEntries = 400, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final int maxEntries;
  final DateTime Function() _now;
  final ListQueue<AppLogEntry> _entries = ListQueue<AppLogEntry>();

  /// Default app version included in [formatReport] when the caller does not
  /// pass an explicit override.
  String? appVersion;

  int get length => _entries.length;

  List<AppLogEntry> get entries => List<AppLogEntry>.unmodifiable(_entries);

  /// Records a diagnostic event to `dart:developer` and the in-memory buffer.
  void log(
    String message, {
    required String name,
    Object? error,
    StackTrace? stackTrace,
    String level = 'INFO',
    bool collapseRepeats = false,
  }) {
    developer.log(message, name: name, error: error, stackTrace: stackTrace);
    record(
      message,
      name: name,
      error: error,
      level: level,
      collapseRepeats: collapseRepeats,
    );
  }

  /// Appends a sanitized entry only to the in-memory ring buffer.
  void record(
    String message, {
    required String name,
    Object? error,
    String level = 'INFO',
    bool collapseRepeats = false,
  }) {
    if (maxEntries <= 0) return;
    final cleanMessage = sanitizeLogText(message);
    final cleanError = error == null ? null : sanitizeLogText('$error');
    if (cleanMessage.isEmpty && (cleanError == null || cleanError.isEmpty)) {
      return;
    }
    final normalizedLevel = level.trim().toUpperCase();
    if (collapseRepeats && _entries.isNotEmpty) {
      final last = _entries.last;
      if (last.name == name &&
          last.level == normalizedLevel &&
          last.message == cleanMessage &&
          last.error == cleanError) {
        last.repeatCount++;
        return;
      }
    }
    if (_entries.length >= maxEntries) {
      _entries.removeFirst();
    }
    _entries.addLast(
      AppLogEntry(
        timestamp: _now(),
        level: normalizedLevel,
        name: name,
        message: cleanMessage,
        error: cleanError,
      ),
    );
  }

  void clear() => _entries.clear();

  /// Renders a clipboard-ready diagnostic report with environment metadata.
  String formatReport({String? appVersion, String? platform}) {
    final now = _now();
    final version = (appVersion ?? this.appVersion)?.trim();
    final header = [
      'Iris diagnostic log',
      [
        if (version != null && version.isNotEmpty) 'App: $version',
        if (platform != null && platform.trim().isNotEmpty)
          'Platform: ${platform.trim()}',
        'Captured: ${now.toIso8601String()}',
        'Entries: ${_entries.length}',
      ].join(' | '),
      '---',
    ];
    if (_entries.isEmpty) {
      return [...header, '(no entries yet)'].join('\n');
    }
    return [...header, for (final entry in _entries) entry.format()].join('\n');
  }
}

/// Shared process-wide diagnostic log buffer.
final appLog = AppDiagnosticLog();

/// Strips credentials, tokens, cookies, and long opaque URL blobs from [raw].
String sanitizeLogText(String raw) {
  var text = raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  if (text.isEmpty) return '';

  // Redact sensitive HTTP header values (Bearer, Cookie, Authorization, Borth, etc.).
  text = text.replaceAllMapped(
    RegExp(r'\b(Bearer)\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false),
    (match) => '${match.group(1)} <redacted>',
  );
  text = text.replaceAllMapped(
    RegExp(
      r'\b(Authorization|Authorizations|Cookie|Set-Cookie|Borth|Accepts-Controls|X-Auth-Token)\s*[:=]\s*[^\s,;}\]]+',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}: <redacted>',
  );

  // Redact sensitive URL query parameters while preserving host and path.
  text = text.replaceAllMapped(
    RegExp(
      r'([?&])(token|token_movie|sid|pnk|t|b|cv\d*|hash|sign|d_sign|pd_sign|ref_sign|sig|key|secret|auth|password|login_password|code|access_token|refresh_token|cookie|_ref|lid)=([^&\s]+)',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}${match.group(2)}=<redacted>',
  );

  // Redact inline key=value secrets in plain error text (e.g. token=..., password=...).
  text = text.replaceAllMapped(
    RegExp(
      r'\b(password|access_token|refresh_token|client_secret|session_id|phpsessid)\s*[:=]\s*[^\s,;}\]]+',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}=<redacted>',
  );

  // Collapse huge opaque path tokens (e.g. Alloha's 1000+ char encrypted CDN path).
  text = text.replaceAllMapped(
    RegExp(r'(/[A-Za-z0-9._~-]{48,})(?=/|\?|\s|$)'),
    (_) => '/<redacted>',
  );

  // Collapse any remaining standalone 64+ char hex/token blobs.
  text = text.replaceAllMapped(
    RegExp(r'\b[A-Za-z0-9_-]{80,}\b'),
    (_) => '<redacted>',
  );

  const maxLineLength = 500;
  if (text.length > maxLineLength) {
    text = '${text.substring(0, maxLineLength)}…';
  }
  return text;
}

String _formatTime(DateTime dt) {
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  final s = dt.second.toString().padLeft(2, '0');
  final ms = dt.millisecond.toString().padLeft(3, '0');
  return '$h:$m:$s.$ms';
}
