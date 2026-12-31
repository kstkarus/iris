import 'package:flutter_test/flutter_test.dart';

import 'package:iris/features/player/presentation/playback/player_mpv_error_classifier.dart';

void main() {
  test('classifies common mpv and FFmpeg failure strings', () {
    expect(
      classifyMpvError('HTTP error 403 Forbidden'),
      PlayerEngineFailure.blocked,
    );
    expect(
      classifyMpvError('HTTP error 429 Too Many Requests'),
      PlayerEngineFailure.blocked,
    );
    expect(
      classifyMpvError('HTTP error 404 Not Found'),
      PlayerEngineFailure.streamUnavailable,
    );
    expect(
      classifyMpvError('HTTP error 502 Bad Gateway'),
      PlayerEngineFailure.serverError,
    );
    expect(
      classifyMpvError('tcp: Connection timed out'),
      PlayerEngineFailure.timeout,
    );
    expect(
      classifyMpvError('tcp: Connection reset by peer'),
      PlayerEngineFailure.network,
    );
    expect(
      classifyMpvError('Failed to resolve hostname video.example'),
      PlayerEngineFailure.network,
    );
    expect(
      classifyMpvError('Failed to recognize file format.'),
      PlayerEngineFailure.unsupportedFormat,
    );
    expect(
      classifyMpvError('Failed to open https://video.example/1.m3u8'),
      PlayerEngineFailure.generic,
    );
  });
}
