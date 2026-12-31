import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/presentation/cubit/player_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_state.dart';
import 'package:iris/features/player/presentation/widgets/player_viewport_factory.dart';
import 'package:iris/features/player/presentation/widgets/player_wait_indicator.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/logging/copy_diagnostic_logs.dart';
import 'package:iris/shared/online/online_source_link.dart';
import 'package:iris/shared/widgets/status_views.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';

class PlayerView extends StatelessWidget {
  const PlayerView({
    required this.viewportFactory,
    required this.chrome,
    this.input = PlayerInputMode.pointer,
    this.onChooseEpisode,
    super.key,
  });

  final PlayerViewportFactory viewportFactory;

  /// Passed to the viewport; the loading and failure states take its way
  /// back, as the page has no app bar.
  final PlayerChrome chrome;
  final PlayerInputMode input;

  /// Opens the release's episode picker when direct resume fails.
  final VoidCallback? onChooseEpisode;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PlayerCubit, PlayerState>(
      builder: (context, state) {
        final cubit = context.read<PlayerCubit>();
        final Widget status;
        switch (state) {
          case PlayerReady() || PlayerPreparing(keepsPlayer: true):
            return viewportFactory.build(
              engine: cubit.engine,
              chrome: chrome,
              input: input,
              next: switch (cubit.source.nextFile) {
                final next? => PlayerNextFile(
                  title: next.displayName,
                  play: () => cubit.playFile(next),
                ),
                null => null,
              },
            );
          case PlayerInitial() || PlayerPreparing():
            status = _LoadingState(
              isOnline: OnlineSourceLink.tryParse(cubit.source.magnet) != null,
            );
          case PlayerFailure(:final reason):
            status = _FailureState(
              reason: reason,
              onBack: chrome.onBack,
              onChooseEpisode: onChooseEpisode,
            );
        }
        // Clear of a camera cutout at the side of a phone in landscape.
        final safe = MediaQuery.paddingOf(context);
        return Stack(
          fit: StackFit.expand,
          children: [
            status,
            Positioned(
              left: 24 + safe.left,
              top: 20 + safe.top,
              child: IconButton(
                key: const Key('player_back_button'),
                tooltip: AppLocalizations.of(context).playerBack,
                iconSize: 28,
                icon: const PixelIcon(PixelGlyph.arrowLeft),
                onPressed: chrome.onBack,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LoadingState extends StatefulWidget {
  const _LoadingState({required this.isOnline});

  final bool isOnline;

  @override
  State<_LoadingState> createState() => _LoadingStateState();
}

class _LoadingStateState extends State<_LoadingState> {
  Timer? _slowTimer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _armSlowTimer();
  }

  @override
  void didUpdateWidget(covariant _LoadingState oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOnline != oldWidget.isOnline) {
      _slowTimer?.cancel();
      _slow = false;
      _armSlowTimer();
    }
  }

  void _armSlowTimer() {
    if (!widget.isOnline) return;
    _slowTimer = Timer(PlayerWaitLabel.slowHintDelay, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return LoadingView(
      label: l10n.playerPreparing,
      details: _slow ? [l10n.playerWaitSlowGeneric] : const [],
    );
  }
}

class _FailureState extends StatelessWidget {
  const _FailureState({
    required this.reason,
    required this.onBack,
    this.onChooseEpisode,
  });

  final PlayerLaunchFailureReason reason;
  final VoidCallback onBack;
  final VoidCallback? onChooseEpisode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final chooseEpisode = onChooseEpisode;
    if (reason == PlayerLaunchFailureReason.episodeNotFound) {
      return MessageView(
        message: l10n.playerEpisodeNotFound,
        action: chooseEpisode != null
            ? FilledButton(
                onPressed: chooseEpisode,
                child: Text(l10n.playerChooseEpisodeButton),
              )
            : FilledButton(onPressed: onBack, child: Text(l10n.playerBack)),
      );
    }
    final message = switch (reason) {
      PlayerLaunchFailureReason.network => l10n.playerErrorNetwork,
      PlayerLaunchFailureReason.timeout => l10n.playerErrorTimeout,
      PlayerLaunchFailureReason.blocked => l10n.playerErrorBlocked,
      PlayerLaunchFailureReason.serverError => l10n.playerErrorServer,
      PlayerLaunchFailureReason.noStreams => l10n.playerErrorNoStreams,
      PlayerLaunchFailureReason.generic ||
      PlayerLaunchFailureReason.episodeNotFound => l10n.playerUnableToStart,
    };
    return MessageView(
      message: message,
      action: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton(
            onPressed: () => context.read<PlayerCubit>().loadPlayback(),
            child: Text(l10n.commonRetry),
          ),
          if (chooseEpisode != null)
            OutlinedButton(
              onPressed: chooseEpisode,
              child: Text(l10n.playerChooseEpisodeButton),
            ),
          OutlinedButton(
            key: const Key('player_copy_logs_button'),
            onPressed: () => unawaited(copyDiagnosticLogs(context)),
            child: Text(l10n.commonCopyLogs),
          ),
        ],
      ),
    );
  }
}
