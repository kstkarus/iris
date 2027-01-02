import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A monochrome bitmap (`#` is a lit pixel), 11×11 for UI icons (with finer
/// grids for detailed marks such as [settings] and [shikimori]). Drawn cell
/// by cell snapped to whole pixels, so icons keep the hard pixel edge of the
/// rest of the interface at any size.
class PixelGlyph {
  const PixelGlyph._(this.rows);

  final List<String> rows;

  int get width => rows.first.length;

  int get height => rows.length;

  /// The app's mark, also its launcher icon: an eye.
  static const eye = PixelGlyph._([
    '...#####...',
    '.##.....##.',
    '#...###...#',
    '#...###...#',
    '#...###...#',
    '.##.....##.',
    '...#####...',
  ]);

  /// Struck-through eye for hidden-password toggles so [eye] stays Iris's
  /// brand mark.
  static const eyeOff = PixelGlyph._([
    '...........',
    '.#.........',
    '..#.####...',
    '.#.#....##.',
    '#...#.#...#',
    '#...##....#',
    '#...#.#...#',
    '.##....#.#.',
    '...####.#..',
    '.........#.',
    '...........',
  ]);

  /// Shikimori's mark; a finer grid preserves its curved strokes.
  static const shikimori = PixelGlyph._([
    '.......#######',
    '.....#########',
    '....##########',
    '...######....#',
    '...###........',
    '...###........',
    '...#######....',
    '....#######...',
    '.........###..',
    '.#........##..',
    '##......####..',
    '############..',
    '###########...',
    '.########.....',
  ]);

  /// A 2×2 grid of framed tiles: the anime catalog.
  static const catalog = PixelGlyph._([
    '#####.#####',
    '#...#.#...#',
    '#...#.#...#',
    '#...#.#...#',
    '#####.#####',
    '...........',
    '#####.#####',
    '#...#.#...#',
    '#...#.#...#',
    '#...#.#...#',
    '#####.#####',
  ]);

  /// A silhouette: the user's Shikimori profile and lists.
  static const profile = PixelGlyph._([
    '....###....',
    '...#...#...',
    '...#...#...',
    '...#...#...',
    '....###....',
    '...........',
    '..#######..',
    '.#.......#.',
    '#.........#',
    '#.........#',
    '###########',
  ]);

  static const arrowLeft = PixelGlyph._([
    '.....#.....',
    '....#......',
    '...#.......',
    '..#........',
    '.#.........',
    '###########',
    '.#.........',
    '..#........',
    '...#.......',
    '....#......',
    '.....#.....',
  ]);

  static const arrowRight = PixelGlyph._([
    '.....#.....',
    '......#....',
    '.......#...',
    '........#..',
    '.........#.',
    '###########',
    '.........#.',
    '........#..',
    '.......#...',
    '......#....',
    '.....#.....',
  ]);

  /// Opens a menu below; 2px chevron stays legible down to 8–12 px.
  static const expand = PixelGlyph._([
    '...........',
    '...........',
    '##.......##',
    '###.....###',
    '.###...###.',
    '..###.###..',
    '...#####...',
    '....###....',
    '.....#.....',
    '...........',
    '...........',
  ]);

  static const close = PixelGlyph._([
    '#.........#',
    '.#.......#.',
    '..#.....#..',
    '...#...#...',
    '....#.#....',
    '.....#.....',
    '....#.#....',
    '...#...#...',
    '..#.....#..',
    '.#.......#.',
    '#.........#',
  ]);

  /// Three square 2×2 dots on a 10×10 grid for symmetric centred spacing.
  static const more = PixelGlyph._([
    '..........',
    '..........',
    '..........',
    '..........',
    '##..##..##',
    '##..##..##',
    '..........',
    '..........',
    '..........',
    '..........',
  ]);

  static const delete = PixelGlyph._([
    '...#####...',
    '...#...#...',
    '.#########.',
    '..#.....#..',
    '..#.#.#.#..',
    '..#.#.#.#..',
    '..#.#.#.#..',
    '..#.#.#.#..',
    '..#.#.#.#..',
    '..#.....#..',
    '..#######..',
  ]);

  static const search = PixelGlyph._([
    '..####.....',
    '.#....#....',
    '#......#...',
    '#......#...',
    '#......#...',
    '#......#...',
    '.#....#....',
    '..####.#...',
    '........#..',
    '.........#.',
    '..........#',
  ]);

  static const tune = PixelGlyph._([
    '...........',
    '..###......',
    '###.#######',
    '..###......',
    '...........',
    '...........',
    '...........',
    '......###..',
    '#######.###',
    '......###..',
    '...........',
  ]);

  static const sort = PixelGlyph._([
    '...........',
    '###########',
    '...........',
    '...........',
    '########...',
    '...........',
    '...........',
    '#####......',
    '...........',
    '...........',
    '##.........',
  ]);

  static const check = PixelGlyph._([
    '...........',
    '..........#',
    '.........#.',
    '........#..',
    '.......#...',
    '#.....#....',
    '.#...#.....',
    '..#.#......',
    '...#.......',
    '...........',
    '...........',
  ]);

  static const markEmpty = PixelGlyph._([
    '...#####...',
    '..#.....#..',
    '.#.......#.',
    '#.........#',
    '#.........#',
    '#.........#',
    '#.........#',
    '#.........#',
    '.#.......#.',
    '..#.....#..',
    '...#####...',
  ]);

  static const markWarning = PixelGlyph._([
    '...#####...',
    '..#######..',
    '.####.####.',
    '#####.#####',
    '#####.#####',
    '#####.#####',
    '###########',
    '#####.#####',
    '.#########.',
    '..#######..',
    '...#####...',
  ]);

  /// Centred by its optical mass: 3 empty columns on the left and 2 on the
  /// right balance the heavier flat side of the triangle.
  static const play = PixelGlyph._([
    '...#.......',
    '...##......',
    '...###.....',
    '...####....',
    '...#####...',
    '...######..',
    '...#####...',
    '...####....',
    '...###.....',
    '...##......',
    '...#.......',
  ]);

  /// A framed screen with a play triangle and a partial progress bar below:
  /// Continue Watching.
  static const continueWatching = PixelGlyph._([
    '###########',
    '#.........#',
    '#...#.....#',
    '#...###...#',
    '#...####..#',
    '#...###...#',
    '#...#.....#',
    '#.........#',
    '###########',
    '...........',
    '######.....',
  ]);

  static const pause = PixelGlyph._([
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
    '.###...###.',
  ]);

  static const download = PixelGlyph._([
    '.....#.....',
    '.....#.....',
    '.....#.....',
    '.....#.....',
    '..#..#..#..',
    '...#.#.#...',
    '....###....',
    '.....#.....',
    '...........',
    '#.........#',
    '###########',
  ]);

  static const refresh = PixelGlyph._([
    '...#####..#',
    '..#.....#.#',
    '.#.......##',
    '#......####',
    '#..........',
    '#..........',
    '#..........',
    '#.........#',
    '.#.......#.',
    '..#.....#..',
    '...#####...',
  ]);

  static const paste = PixelGlyph._([
    '...#####...',
    '.##.....##.',
    '.#.#####.#.',
    '.#.......#.',
    '.#.#####.#.',
    '.#.......#.',
    '.#.#####.#.',
    '.#.......#.',
    '.#.###...#.',
    '.#.......#.',
    '.#########.',
  ]);

  // Player controls.

  static const skipNext = PixelGlyph._([
    '.#......##.',
    '.##.....##.',
    '.###....##.',
    '.####...##.',
    '.#####..##.',
    '.######.##.',
    '.#####..##.',
    '.####...##.',
    '.###....##.',
    '.##.....##.',
    '.#......##.',
  ]);

  /// A list with a play mark: the episodes of the release.
  static const episodes = PixelGlyph._([
    '...........',
    '###########',
    '...........',
    '...........',
    '#####..#...',
    '.......##..',
    '.......###.',
    '#####..####',
    '.......###.',
    '.......##..',
    '#####..#...',
  ]);

  /// A frame with lines of text: audio and subtitle tracks.
  static const subtitles = PixelGlyph._([
    '...........',
    '###########',
    '#.........#',
    '#.........#',
    '#.........#',
    '#..#####..#',
    '#.........#',
    '#.###.###.#',
    '#.........#',
    '###########',
    '...........',
  ]);

  /// 6-tooth hollow cog on a 23×23 grid (2-cell stroke matches 1/11 weight
  /// while keeping clean 60° teeth and a round centre ring).
  static const settings = PixelGlyph._([
    '.........#####.........',
    '........#######........',
    '........##...##........',
    '...##...##...##...##...',
    '.####..###...###..####.',
    '##..####.......####..##',
    '##...##.........##...##',
    '###......#####......###',
    '.####...#######...####.',
    '..###..###...###..###..',
    '...##..##.....##..##...',
    '...##..##.....##..##...',
    '...##..##.....##..##...',
    '..###..###...###..###..',
    '.####...#######...####.',
    '###......#####......###',
    '##...##.........##...##',
    '##..####.......####..##',
    '.####..###...###..####.',
    '...##...##...##...##...',
    '........##...##........',
    '........#######........',
    '.........#####.........',
  ]);

  /// A page with its corner folded: a file.
  static const file = PixelGlyph._([
    '.######....',
    '.#....##...',
    '.#....#.#..',
    '.#....####.',
    '.#.......#.',
    '.#.......#.',
    '.#.......#.',
    '.#.......#.',
    '.#.......#.',
    '.#.......#.',
    '.#########.',
  ]);

  /// A small window in the corner of a large one.
  static const pictureInPicture = PixelGlyph._([
    '...........',
    '###########',
    '#.........#',
    '#.........#',
    '#....####.#',
    '#....####.#',
    '#....####.#',
    '#....####.#',
    '#.........#',
    '###########',
    '...........',
  ]);

  static const fullscreen = PixelGlyph._([
    '####...####',
    '#.........#',
    '#.........#',
    '#.........#',
    '...........',
    '...........',
    '...........',
    '#.........#',
    '#.........#',
    '#.........#',
    '####...####',
  ]);

  static const fullscreenExit = PixelGlyph._([
    '...#...#...',
    '...#...#...',
    '...#...#...',
    '####...####',
    '...........',
    '...........',
    '...........',
    '####...####',
    '...#...#...',
    '...#...#...',
    '...#...#...',
  ]);

  static const volumeUp = PixelGlyph._([
    '....#......',
    '...##...#..',
    '..###....#.',
    '#####.#...#',
    '#####..#..#',
    '#####..#..#',
    '#####..#..#',
    '#####.#...#',
    '..###....#.',
    '...##...#..',
    '....#......',
  ]);

  static const volumeDown = PixelGlyph._([
    '....#......',
    '...##......',
    '..###......',
    '#####.#....',
    '#####..#...',
    '#####..#...',
    '#####..#...',
    '#####.#....',
    '..###......',
    '...##......',
    '....#......',
  ]);

  static const plus = PixelGlyph._([
    '.....#.....',
    '.....#.....',
    '.....#.....',
    '.....#.....',
    '.....#.....',
    '###########',
    '.....#.....',
    '.....#.....',
    '.....#.....',
    '.....#.....',
    '.....#.....',
  ]);

  static const minus = PixelGlyph._([
    '...........',
    '...........',
    '...........',
    '...........',
    '...........',
    '###########',
    '...........',
    '...........',
    '...........',
    '...........',
    '...........',
  ]);

  /// A sun: the screen's brightness.
  static const brightness = PixelGlyph._([
    '.....#.....',
    '.....#.....',
    '..#.....#..',
    '....###....',
    '...#...#...',
    '##.#...#.##',
    '...#...#...',
    '....###....',
    '..#.....#..',
    '.....#.....',
    '.....#.....',
  ]);

  /// A closed padlock: the screen takes no touches.
  static const lock = PixelGlyph._([
    '...#####...',
    '..#.....#..',
    '..#.....#..',
    '..#.....#..',
    '.#########.',
    '.#########.',
    '.####.####.',
    '.####.####.',
    '.####.####.',
    '.#########.',
    '.#########.',
  ]);

  /// The padlock with its shackle let go on the right.
  static const lockOpen = PixelGlyph._([
    '...#####...',
    '..#.....#..',
    '..#........',
    '..#........',
    '.#########.',
    '.#########.',
    '.####.####.',
    '.####.####.',
    '.####.####.',
    '.#########.',
    '.#########.',
  ]);

  static const volumeOff = PixelGlyph._([
    '....#......',
    '...##......',
    '..###......',
    '#####.#...#',
    '#####..#.#.',
    '#####...#..',
    '#####..#.#.',
    '#####.#...#',
    '..###......',
    '...##......',
    '....#......',
  ]);

  /// A star: a user's score or rating.
  static const star = PixelGlyph._([
    '.....#.....',
    '....###....',
    '....###....',
    '###########',
    '.#########.',
    '..#######..',
    '...#####...',
    '..###.###..',
    '.###...###.',
    '.#.......#.',
  ]);
}

/// An icon drawn from a [PixelGlyph], sized and coloured by the ambient
/// [IconTheme] like [Icon].
///
/// [size] is the glyph's height; a wider glyph is wider in proportion.
/// Cells snap to whole device pixels whenever an integer cell fills at least
/// 85% of [size], and otherwise scale uniformly so symmetric strokes keep equal
/// thickness on 1× displays.
///
/// With [fill], a share from 0 to 1, the glyph shows progress: that share
/// of its pixels, from the bottom row up, is in [color], the rest in
/// [trackColor].
class PixelIcon extends StatelessWidget {
  const PixelIcon(
    this.glyph, {
    this.size,
    this.color,
    this.semanticLabel,
    this.fill,
    this.trackColor,
    super.key,
  });

  final PixelGlyph glyph;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final double? fill;

  /// The unfilled pixels; [color] at a third of its opacity when unset.
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final size = this.size ?? iconTheme.size ?? 24;
    var color = this.color ?? iconTheme.color ?? const Color(0xFF000000);
    final opacity = iconTheme.opacity;
    if (opacity != null && opacity != 1) {
      color = color.withValues(alpha: color.a * opacity);
    }
    // In a loading placeholder the glyph is one block of noise, like the
    // button it usually sits in.
    final icon = Skeleton.unite(
      child: SizedBox(
        width: size * glyph.width / glyph.height,
        height: size,
        child: CustomPaint(
          painter: _PixelGlyphPainter(
            glyph: glyph,
            color: color,
            fill: fill?.clamp(0.0, 1.0),
            trackColor: trackColor ?? color.withValues(alpha: color.a / 3),
            size: size,
            pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
          ),
        ),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(child: icon),
    );
  }
}

class _PixelGlyphPainter extends CustomPainter {
  const _PixelGlyphPainter({
    required this.glyph,
    required this.color,
    required this.fill,
    required this.trackColor,
    required this.size,
    required this.pixelRatio,
  });

  final PixelGlyph glyph;
  final Color color;
  final double? fill;
  final Color trackColor;

  /// The icon's own size; a parent may stretch the canvas around it (an
  /// input decoration does), and the glyph keeps to this size, centred.
  final double size;

  /// Device pixel ratio used to snap uniform integer cells to physical pixels.
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    double snap(double value) =>
        (value * pixelRatio).roundToDouble() / pixelRatio;
    final targetPhysical = size * pixelRatio;
    final flooredCell = (targetPhysical / glyph.height).floor();
    // Use a uniform whole-device-pixel cell whenever it fills at least 85% of
    // the requested size; otherwise scale uniformly with anti-aliasing so
    // symmetric strokes stay equal in thickness instead of alternating 1/2 px.
    final useUniformCell =
        flooredCell >= 1 && flooredCell * glyph.height >= targetPhysical * 0.85;
    final cell = useUniformCell
        ? flooredCell / pixelRatio
        : size / glyph.height;
    final origin = useUniformCell
        ? Offset(
            snap((canvasSize.width - cell * glyph.width) / 2),
            snap((canvasSize.height - cell * glyph.height) / 2),
          )
        : Offset(
            (canvasSize.width - cell * glyph.width) / 2,
            (canvasSize.height - cell * glyph.height) / 2,
          );
    // Bottom row first, so a fill rises through the glyph.
    final lit = [
      for (var y = glyph.height - 1; y >= 0; y--)
        for (var x = 0; x < glyph.width; x++)
          if (glyph.rows[y].codeUnitAt(x) == 0x23) (x, y),
    ];
    // Some progress lights a pixel, and only all of it lights them all.
    final fill = this.fill;
    final filled = switch (fill) {
      null => lit.length,
      <= 0 => 0,
      >= 1 => lit.length,
      _ => math.max(1, math.min(lit.length - 1, (fill * lit.length).floor())),
    };
    final path = Path();
    final track = Path();
    for (final (index, (x, y)) in lit.indexed) {
      (index < filled ? path : track).addRect(
        Rect.fromLTWH(origin.dx + x * cell, origin.dy + y * cell, cell, cell),
      );
    }
    canvas
      ..drawPath(
        track,
        Paint()
          ..color = trackColor
          ..isAntiAlias = !useUniformCell,
      )
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..isAntiAlias = !useUniformCell,
      );
  }

  @override
  bool shouldRepaint(_PixelGlyphPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.fill != fill ||
      old.trackColor != trackColor ||
      old.size != size ||
      old.pixelRatio != pixelRatio;
}
