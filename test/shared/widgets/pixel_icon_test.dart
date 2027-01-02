import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/shared/widgets/pixel_icon.dart';

const _allGlyphs = <String, PixelGlyph>{
  'eye': PixelGlyph.eye,
  'eyeOff': PixelGlyph.eyeOff,
  'shikimori': PixelGlyph.shikimori,
  'catalog': PixelGlyph.catalog,
  'profile': PixelGlyph.profile,
  'arrowLeft': PixelGlyph.arrowLeft,
  'arrowRight': PixelGlyph.arrowRight,
  'expand': PixelGlyph.expand,
  'close': PixelGlyph.close,
  'more': PixelGlyph.more,
  'delete': PixelGlyph.delete,
  'search': PixelGlyph.search,
  'tune': PixelGlyph.tune,
  'sort': PixelGlyph.sort,
  'check': PixelGlyph.check,
  'markEmpty': PixelGlyph.markEmpty,
  'markWarning': PixelGlyph.markWarning,
  'play': PixelGlyph.play,
  'pause': PixelGlyph.pause,
  'download': PixelGlyph.download,
  'refresh': PixelGlyph.refresh,
  'paste': PixelGlyph.paste,
  'skipNext': PixelGlyph.skipNext,
  'episodes': PixelGlyph.episodes,
  'subtitles': PixelGlyph.subtitles,
  'settings': PixelGlyph.settings,
  'file': PixelGlyph.file,
  'pictureInPicture': PixelGlyph.pictureInPicture,
  'fullscreen': PixelGlyph.fullscreen,
  'fullscreenExit': PixelGlyph.fullscreenExit,
  'volumeUp': PixelGlyph.volumeUp,
  'volumeDown': PixelGlyph.volumeDown,
  'volumeOff': PixelGlyph.volumeOff,
  'plus': PixelGlyph.plus,
  'minus': PixelGlyph.minus,
  'brightness': PixelGlyph.brightness,
  'lock': PixelGlyph.lock,
  'lockOpen': PixelGlyph.lockOpen,
  'star': PixelGlyph.star,
};

void main() {
  test('every pixel glyph is a valid rectangular non-empty bitmap', () {
    for (final entry in _allGlyphs.entries) {
      final glyph = entry.value;
      expect(glyph.rows, isNotEmpty, reason: entry.key);
      final width = glyph.width;
      expect(width, greaterThan(0), reason: entry.key);
      var litCount = 0;
      for (final row in glyph.rows) {
        expect(row.length, width, reason: '${entry.key}: "$row"');
        for (var i = 0; i < row.length; i++) {
          final char = row[i];
          expect(
            char == '#' || char == '.',
            isTrue,
            reason: '${entry.key}: invalid char "$char"',
          );
          if (char == '#') litCount++;
        }
      }
      expect(litCount, greaterThan(0), reason: entry.key);
    }
  });

  testWidgets(
    'dense and small pixel icons paint cleanly at 1x, 1.5x and 3x DPR',
    (tester) async {
      for (final dpr in const [1.0, 1.5, 3.0]) {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(devicePixelRatio: dpr),
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PixelIcon(PixelGlyph.settings, size: 16),
                  PixelIcon(PixelGlyph.catalog, size: 16),
                  PixelIcon(PixelGlyph.expand, size: 8),
                  PixelIcon(PixelGlyph.download, size: 16, fill: 0.5),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: 'DPR $dpr');
        expect(
          tester.getSize(find.byType(PixelIcon).first),
          const Size.square(16),
          reason: 'settings keeps its 16×16 layout box at DPR $dpr',
        );
      }
    },
  );
}
