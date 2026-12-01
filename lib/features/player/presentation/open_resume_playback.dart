import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:iris/entities/user_rate/presentation/user_rate_book_cubit.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/features/player/presentation/models/anime_player_args.dart';
import 'package:iris/features/player/presentation/models/anime_player_source_args.dart';
import 'package:iris/shared/navigation/branch_navigation.dart';

/// Opens a watch-history entry from Continue Watching or Recently Watched:
/// - unfinished episodes go straight to `/player` (local copy first, else
///   preparing the release once inside the player)
/// - finished episodes ("Play next") open the release's episode list
void openResumePlayback(
  BuildContext context,
  WatchProgress progress, {
  ValueChanged<AnimePlayerSourceArgs>? onOpenSource,
}) {
  if (!progress.isFinished) {
    final router = GoRouter.of(context);
    final config = router.routerDelegate.currentConfiguration;
    if (config.isNotEmpty && config.last.matchedLocation == '/player') {
      return;
    }
    final listedEpisodes =
        context.read<UserRateBookCubit?>()?.state[progress.animeId]?.episodes ??
        0;
    router.pushNamed(
      'player',
      extra: AnimePlayerArgs.resume(progress, listedEpisodes: listedEpisodes),
    );
    return;
  }
  final args = AnimePlayerSourceArgs.fromProgress(progress);
  if (onOpenSource != null) {
    onOpenSource(args);
    return;
  }
  context.pushInCurrentBranch('torrent-stream-files', extra: args);
}
