import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/player_video_file.dart';
import 'package:iris/shared/utils/equality.dart';

enum PlayerLaunchFailureReason { generic, episodeNotFound }

sealed class PlayerLaunchUpdate {
  const PlayerLaunchUpdate();
}

final class PlayerLaunchSourcePreparedUpdate extends PlayerLaunchUpdate {
  const PlayerLaunchSourcePreparedUpdate(this.files);

  final List<PlayerVideoFile> files;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlayerLaunchSourcePreparedUpdate &&
          sameList(other.files, files));

  @override
  int get hashCode => Object.hashAll(files);
}

final class PlayerLaunchReadyUpdate extends PlayerLaunchUpdate {
  const PlayerLaunchReadyUpdate(this.session);

  final PlayerSession session;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is PlayerLaunchReadyUpdate && other.session == session;
  }

  @override
  int get hashCode => session.hashCode;
}

final class PlayerLaunchFailureUpdate extends PlayerLaunchUpdate {
  const PlayerLaunchFailureUpdate({
    this.reason = PlayerLaunchFailureReason.generic,
  });

  final PlayerLaunchFailureReason reason;

  @override
  bool operator ==(Object other) =>
      other is PlayerLaunchFailureUpdate && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;
}
