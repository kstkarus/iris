import 'package:iris/shared/utils/enum_by_name.dart';

enum PlayerHwdecModePreset {
  autoSafe,
  mediacodec,
  mediacodecCopy,
  softwareOnly,
}

class PlayerDecodingPreferences {
  const PlayerDecodingPreferences({
    required this.hwdecMode,
    this.debandEnabled = false,
  });

  const PlayerDecodingPreferences.defaults()
    : hwdecMode = PlayerHwdecModePreset.autoSafe,
      debandEnabled = false;

  final PlayerHwdecModePreset hwdecMode;
  final bool debandEnabled;

  PlayerDecodingPreferences copyWith({
    PlayerHwdecModePreset? hwdecMode,
    bool? debandEnabled,
  }) {
    return PlayerDecodingPreferences(
      hwdecMode: hwdecMode ?? this.hwdecMode,
      debandEnabled: debandEnabled ?? this.debandEnabled,
    );
  }

  Map<String, Object?> toJson() {
    return {'hwdecMode': hwdecMode.name, 'debandEnabled': debandEnabled};
  }

  factory PlayerDecodingPreferences.fromJson(Map<String, Object?> json) {
    return PlayerDecodingPreferences(
      hwdecMode: enumByName(
        PlayerHwdecModePreset.values,
        json['hwdecMode'],
        const PlayerDecodingPreferences.defaults().hwdecMode,
      ),
      debandEnabled: json['debandEnabled'] is bool
          ? json['debandEnabled']! as bool
          : const PlayerDecodingPreferences.defaults().debandEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is PlayerDecodingPreferences &&
        other.hwdecMode == hwdecMode &&
        other.debandEnabled == debandEnabled;
  }

  @override
  int get hashCode => Object.hash(hwdecMode, debandEnabled);
}
