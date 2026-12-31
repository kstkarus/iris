import 'package:iris/shared/utils/equality.dart';

/// The video servers/mirrors the playing episode is offered on, and which one
/// is currently selected.
class PlayerStreamServerChoice {
  const PlayerStreamServerChoice({
    required this.offered,
    required this.selected,
  });

  /// Server names, preferred first.
  final List<String> offered;

  /// One of [offered].
  final String selected;

  @override
  bool operator ==(Object other) =>
      other is PlayerStreamServerChoice &&
      other.selected == selected &&
      sameList(other.offered, offered);

  @override
  int get hashCode => Object.hash(selected, Object.hashAll(offered));
}
