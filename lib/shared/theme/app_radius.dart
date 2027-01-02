import 'package:flutter/painting.dart';

/// Restrained corner-radius scale shared across controls, cards and overlays.
abstract final class AppRadius {
  /// Micro badges, checkboxes, tooltips, compact thumbnails (<= 56 px),
  /// grid tiles and recessed inner thumbs.
  static const double xs = 4;

  /// Buttons, inputs, chips, standard posters and over-video plates.
  static const double sm = 6;

  /// Cards, floating menus and popovers.
  static const double md = 8;

  /// Dialogs, top edge of bottom sheets and floating drawers.
  static const double lg = 12;

  /// Semantic circles and pills (avatars, live signal dots, pill switches).
  static const double full = 999;

  static const BorderRadius xsBorder = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius smBorder = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdBorder = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgBorder = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius lgTopBorder = BorderRadius.vertical(
    top: Radius.circular(lg),
  );
  static const BorderRadius fullBorder = BorderRadius.all(
    Radius.circular(full),
  );
}
