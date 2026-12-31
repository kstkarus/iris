import 'package:flutter_test/flutter_test.dart';

import 'package:iris/shared/logging/app_log.dart';

void main() {
  group('AppDiagnosticLog', () {
    test('evicts oldest entries once capacity is exceeded', () {
      var tick = 0;
      final log = AppDiagnosticLog(
        maxEntries: 3,
        now: () => DateTime.utc(2026, 1, 1, 12, 0, ++tick),
      );

      for (var i = 1; i <= 5; i++) {
        log.record('event $i', name: 'iris.test');
      }

      expect(log.length, 3);
      expect(log.entries.map((e) => e.message).toList(), [
        'event 3',
        'event 4',
        'event 5',
      ]);
    });

    test('collapses consecutive identical entries when requested', () {
      final log = AppDiagnosticLog(
        now: () => DateTime.utc(2026, 1, 1, 12, 0, 1),
      );

      log.record(
        'HTTP error 503',
        name: 'mpv.ffmpeg',
        level: 'warn',
        collapseRepeats: true,
      );
      log.record(
        'HTTP error 503',
        name: 'mpv.ffmpeg',
        level: 'WARN',
        collapseRepeats: true,
      );
      log.record(
        'HTTP error 503',
        name: 'mpv.ffmpeg',
        level: 'ERROR',
        collapseRepeats: true,
      );

      expect(log.length, 2);
      expect(log.entries.first.repeatCount, 2);
      expect(log.entries.first.format(), endsWith('HTTP error 503 (x2)'));
      expect(log.entries.last.repeatCount, 1);
    });

    test('formats report metadata and empty placeholder', () {
      final log = AppDiagnosticLog(
        now: () => DateTime.utc(2026, 1, 1, 12, 34, 56, 78),
      )..appVersion = '1.6.7+42';

      final empty = log.formatReport(platform: 'iOS');
      expect(empty, contains('Iris diagnostic log'));
      expect(empty, contains('App: 1.6.7+42 | Platform: iOS'));
      expect(empty, contains('Entries: 0'));
      expect(empty, contains('(no entries yet)'));

      log.record('opened stream', name: 'iris.player', error: 'timeout');
      final populated = log.formatReport(
        appVersion: '1.6.8',
        platform: 'windows',
      );
      expect(populated, contains('App: 1.6.8 | Platform: windows'));
      expect(populated, contains('Entries: 1'));
      expect(
        populated,
        contains('12:34:56.078 [INFO] [iris.player] opened stream | timeout'),
      );
    });
  });

  group('sanitizeLogText', () {
    test('redacts auth headers, cookies, and sensitive query parameters', () {
      final cleaned = sanitizeLogText(
        'GET https://cdn.example.com/video/1080.m3u8'
        '?episode=3&token=secret123&sid=abc&pnk=xyz&_ref=ref99&lid=77 '
        'Authorization: Bearer eyJhbGciOi.payload.sig '
        'Borth: borthToken123 '
        'Accepts-Controls: guardValue '
        'Cookie: PHPSESSID=deadbeef',
      );

      expect(cleaned, contains('https://cdn.example.com/video/1080.m3u8'));
      expect(cleaned, contains('episode=3'));
      expect(cleaned, contains('token=<redacted>'));
      expect(cleaned, contains('sid=<redacted>'));
      expect(cleaned, contains('pnk=<redacted>'));
      expect(cleaned, contains('_ref=<redacted>'));
      expect(cleaned, contains('lid=<redacted>'));
      expect(cleaned, isNot(contains('secret123')));
      expect(cleaned, isNot(contains('eyJhbGciOi')));
      expect(cleaned, isNot(contains('borthToken123')));
      expect(cleaned, isNot(contains('guardValue')));
      expect(cleaned, isNot(contains('deadbeef')));
    });

    test(
      'collapses long opaque CDN path segments while keeping host and file',
      () {
        final blob = List.filled(120, 'a').join();
        final cleaned = sanitizeLogText(
          'Opening https://edge.cdn.example/$blob/hls/index.m3u8',
        );

        expect(
          cleaned,
          'Opening https://edge.cdn.example/<redacted>/hls/index.m3u8',
        );
      },
    );

    test('flattens newlines and redacts standalone long token blobs', () {
      final longBlob = List.filled(96, 'Z').join();
      final cleaned = sanitizeLogText('line1\npassword=hunter2 $longBlob\r\n');

      expect(cleaned, isNot(contains('\n')));
      expect(cleaned, isNot(contains('hunter2')));
      expect(cleaned, isNot(contains(longBlob)));
      expect(cleaned, contains('password=<redacted>'));
      expect(cleaned, contains('<redacted>'));
    });
  });
}
