part of '../player_immersive_controls.dart';

class _BottomSection extends StatelessWidget {
  const _BottomSection({
    required this.chrome,
    required this.metrics,
    required this.insets,
    required this.showTitle,
    required this.onTitleHeight,
    required this.onBarHeight,
    required this.player,
    required this.userVolume,
    required this.timeline,
    required this.accent,
    required this.next,
    required this.finishing,
    required this.completed,
    required this.fullscreen,
    required this.onSeek,
    required this.onSeekActive,
    required this.onToggleMute,
    required this.onVolume,
    required this.onVolumeActive,
    required this.openPanel,
    required this.onPictureInPicture,
    required this.onShowTracks,
    required this.onShowSettings,
    required this.onToggleFullscreen,
    required this.onEpisodes,
  });

  static const titleAnimation = Duration(milliseconds: 200);

  /// Narrower windows put the buttons on their own row.
  static const _singleRowMinWidth = 720.0;

  final PlayerChrome chrome;
  final _ControlsMetrics metrics;

  /// From the screen's edges; on the right less the last button's room
  /// around its glyph, so the glyph ends in line with the offers above.
  final EdgeInsets insets;

  /// The titles take room only while paused.
  final bool showTitle;

  /// The titles' full height, also while they animate in.
  final ValueChanged<double> onTitleHeight;

  /// The timeline and buttons' height.
  final ValueChanged<double> onBarHeight;
  final Player player;
  final ValueListenable<double> userVolume;

  /// Where the bar is cut: the file's chapters, or its opening and ending.
  final ValueListenable<List<PlayerTimelinePart>> timeline;
  final Color accent;
  final PlayerNextFile? next;
  final ValueListenable<bool> finishing;
  final ValueListenable<bool> completed;
  final ValueListenable<bool> fullscreen;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool> onSeekActive;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onVolume;
  final ValueChanged<bool> onVolumeActive;
  final Object? openPanel;
  final VoidCallback? onPictureInPicture;
  final ValueChanged<BuildContext>? onShowTracks;
  final ValueChanged<BuildContext> onShowSettings;
  final VoidCallback onToggleFullscreen;
  final VoidCallback? onEpisodes;

  @override
  Widget build(BuildContext context) {
    final buttonInset = metrics.barButtonInset;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        insets.left,
        0,
        insets.right - buttonInset,
        insets.bottom,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final singleRow = constraints.maxWidth >= _singleRowMinWidth;
          final compactTitle =
              chrome.notice != null &&
              constraints.maxHeight <
                  (DetailLayout.isLargeText(context) ? 400 : 320);
          final timeline = _Timeline(
            player: player,
            parts: this.timeline,
            metrics: metrics,
            accent: accent,
            onSeek: onSeek,
            onSeekActive: onSeekActive,
          );
          final buttons = _BarButtons(
            userVolume: userVolume,
            metrics: metrics,
            next: next,
            finishing: finishing,
            completed: completed,
            fullscreen: fullscreen,
            onToggleMute: onToggleMute,
            onVolume: onVolume,
            onVolumeActive: onVolumeActive,
            openPanel: openPanel,
            onPictureInPicture: onPictureInPicture,
            onShowTracks: onShowTracks,
            onShowSettings: onShowSettings,
            onToggleFullscreen: onToggleFullscreen,
            onEpisodes: onEpisodes,
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSize(
                duration: motionDuration(context, titleAnimation),
                alignment: Alignment.bottomLeft,
                child: showTitle
                    ? _HeightReporter(
                        onHeight: onTitleHeight,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth:
                                  constraints.maxWidth * (singleRow ? 0.55 : 1),
                            ),
                            child: _TitleBlock(
                              chrome: chrome,
                              touch: metrics.touch,
                              compact: compactTitle,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              _HeightReporter(
                onHeight: onBarHeight,
                child: singleRow
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(child: timeline),
                          const SizedBox(width: 12),
                          buttons,
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(right: buttonInset),
                            child: timeline,
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: buttons,
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({
    required this.chrome,
    required this.touch,
    required this.compact,
  });

  final PlayerChrome chrome;

  /// A phone's screen gives the titles less room.
  final bool touch;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overline = chrome.overline;
    final details = chrome.details;
    final title = chrome.title;
    final titleDetail = chrome.titleDetail;
    // File names can be long; episode labels get the full display size.
    final long = title.length > 32;
    final titleStyle = compact
        ? theme.textTheme.titleMedium
        : touch
        ? (long ? theme.textTheme.titleLarge : theme.textTheme.headlineSmall)
        : (long ? theme.textTheme.headlineSmall : theme.textTheme.displaySmall);
    final detailStyle = compact
        ? titleStyle
        : touch
        ? theme.textTheme.titleLarge
        : theme.textTheme.headlineSmall;

    return Column(
      key: const Key('player_title_block'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact && overline != null && overline.isNotEmpty) ...[
          Text(
            overline,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: DetailLayout.sansFont,
              color: Colors.white70,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Text.rich(
          TextSpan(
            text: title,
            children: [
              if (titleDetail != null && titleDetail.isNotEmpty)
                TextSpan(
                  text: ' $titleDetail',
                  style: TextStyle(
                    fontFamily: DetailLayout.sansFont,
                    color: Colors.white54,
                    fontWeight: FontWeight.w400,
                    fontSize: detailStyle?.fontSize,
                  ),
                ),
              if (compact && overline != null && overline.isNotEmpty)
                TextSpan(text: ' · $overline'),
            ],
          ),
          key: const Key('player_title'),
          maxLines: compact ? 1 : 2,
          semanticsLabel: compact
              ? [
                  title,
                  titleDetail,
                  overline,
                  details,
                ].nonNulls.where((part) => part.isNotEmpty).join(', ')
              : null,
          overflow: TextOverflow.ellipsis,
          style: titleStyle?.copyWith(
            fontFamily: DetailLayout.sansFont,
            color: Colors.white,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
        if (!compact && details != null && details.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            details,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: DetailLayout.sansFont,
              color: Colors.white60,
            ),
          ),
        ],
      ],
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.player,
    required this.parts,
    required this.metrics,
    required this.accent,
    required this.onSeek,
    required this.onSeekActive,
  });

  final Player player;
  final ValueListenable<List<PlayerTimelinePart>> parts;
  final _ControlsMetrics metrics;
  final Color accent;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool> onSeekActive;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: parts,
      builder: (context, parts, _) => _bar(parts),
    );
  }

  Widget _bar(List<PlayerTimelinePart> parts) {
    return StreamBuilder<Duration>(
      stream: player.stream.duration,
      initialData: player.state.duration,
      builder: (context, durationSnapshot) {
        final duration = durationSnapshot.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: player.stream.buffer,
          initialData: player.state.buffer,
          builder: (context, bufferSnapshot) {
            return StreamBuilder<Duration>(
              stream: player.stream.position,
              initialData: player.state.position,
              builder: (context, positionSnapshot) {
                final position = positionSnapshot.data ?? Duration.zero;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: PlayerSeekBar(
                        position: position,
                        duration: duration,
                        buffered: bufferSnapshot.data ?? Duration.zero,
                        color: accent,
                        parts: parts,
                        onSeek: onSeek,
                        onActiveChanged: onSeekActive,
                      ),
                    ),
                    const SizedBox(width: 16),
                    _TimeReadout(
                      position: position,
                      duration: duration,
                      height: metrics.barButton.height,
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Time left as `−17:34`; a click switches to where playback is and the
/// file's length, `5:23 / 23:00`, and back.
class _TimeReadout extends StatefulWidget {
  const _TimeReadout({
    required this.position,
    required this.duration,
    required this.height,
  });

  final Duration position;
  final Duration duration;

  /// As tall as the bar's buttons, to sit on their line.
  final double height;

  @override
  State<_TimeReadout> createState() => _TimeReadoutState();
}

class _TimeReadoutState extends State<_TimeReadout> {
  static const _unknownTime = '--:--';

  bool _elapsed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final duration = widget.duration;
    final known = duration > Duration.zero;
    var left = known ? duration - widget.position : Duration.zero;
    if (left < Duration.zero) left = Duration.zero;
    final String text;
    final String? label;
    if (_elapsed) {
      if (known) {
        final position = formatPlaybackPosition(widget.position);
        final length = formatPlaybackPosition(duration);
        text = '$position / $length';
        label = l10n.playerTimePosition(position, length);
      } else {
        text = '$_unknownTime / $_unknownTime';
        label = null;
      }
    } else {
      if (known) {
        final time = formatPlaybackPosition(left);
        // A real minus sign, as wide as the digits.
        text = '\u2212$time';
        label = l10n.playerTimeLeft(time);
      } else {
        text = _unknownTime;
        label = null;
      }
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: const Key('player_time_toggle'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _elapsed = !_elapsed),
        child: SizedBox(
          height: widget.height,
          child: Center(
            child: Text(
              text,
              key: const Key('player_time_left'),
              semanticsLabel: label,
              style: playerTimeStyle,
            ),
          ),
        ),
      ),
    );
  }
}

class _BarButtons extends StatelessWidget {
  const _BarButtons({
    required this.userVolume,
    required this.metrics,
    required this.next,
    required this.finishing,
    required this.completed,
    required this.fullscreen,
    required this.onToggleMute,
    required this.onVolume,
    required this.onVolumeActive,
    required this.openPanel,
    required this.onPictureInPicture,
    required this.onShowTracks,
    required this.onShowSettings,
    required this.onToggleFullscreen,
    required this.onEpisodes,
  });

  final ValueListenable<double> userVolume;
  final _ControlsMetrics metrics;
  final PlayerNextFile? next;
  final ValueListenable<bool> finishing;
  final ValueListenable<bool> completed;
  final ValueListenable<bool> fullscreen;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onVolume;
  final ValueChanged<bool> onVolumeActive;
  final Object? openPanel;
  final VoidCallback? onPictureInPicture;
  final ValueChanged<BuildContext>? onShowTracks;
  final ValueChanged<BuildContext> onShowSettings;
  final VoidCallback onToggleFullscreen;
  final VoidCallback? onEpisodes;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final next = this.next;
    final onPictureInPicture = this.onPictureInPicture;
    final onShowTracks = this.onShowTracks;
    final onEpisodes = this.onEpisodes;
    final touch = metrics.touch;
    final playback = [
      if (next != null)
        _NextHint(
          next: next,
          finishing: finishing,
          completed: completed,
          metrics: metrics,
        ),
      if (onEpisodes != null)
        _BarButton(
          key: const Key('player_episodes_button'),
          metrics: metrics,
          glyph: PixelGlyph.episodes,
          label: l10n.playerEpisodesTitle,
          onPressed: onEpisodes,
        ),
    ];
    final view = [
      // The panels open from their buttons, which stay lit meanwhile.
      if (onShowTracks != null)
        Builder(
          builder: (anchor) => _BarButton(
            key: const Key('player_tracks_button'),
            metrics: metrics,
            glyph: PixelGlyph.subtitles,
            label: l10n.playerAudioAndSubtitles,
            selected: openPanel == #tracks,
            onPressed: () => onShowTracks(anchor),
          ),
        ),
      Builder(
        builder: (anchor) => _BarButton(
          key: const Key('player_settings_button'),
          metrics: metrics,
          glyph: PixelGlyph.settings,
          label: l10n.playerSettingsTitle,
          selected: openPanel == #settings,
          onPressed: () => onShowSettings(anchor),
        ),
      ),
      if (onPictureInPicture != null)
        _BarButton(
          key: const Key('player_picture_in_picture_button'),
          metrics: metrics,
          glyph: PixelGlyph.pictureInPicture,
          label: l10n.playerPictureInPicture,
          onPressed: onPictureInPicture,
        ),
      // A phone's player is always full screen.
      if (!touch)
        ValueListenableBuilder<bool>(
          valueListenable: fullscreen,
          builder: (context, isFullscreen, _) => _BarButton(
            key: const Key('player_fullscreen_button'),
            metrics: metrics,
            glyph: isFullscreen
                ? PixelGlyph.fullscreenExit
                : PixelGlyph.fullscreen,
            label: isFullscreen
                ? l10n.playerExitFullscreen
                : l10n.playerEnterFullscreen,
            onPressed: onToggleFullscreen,
          ),
        ),
    ];
    // Volume, then what to watch, then how to watch it. A phone keeps the
    // volume on its own buttons.
    final groups = [
      if (!touch)
        [
          _VolumeControl(
            userVolume: userVolume,
            metrics: metrics,
            onToggleMute: onToggleMute,
            onVolume: onVolume,
            onActiveChanged: onVolumeActive,
          ),
        ],
      playback,
      view,
    ].where((group) => group.isNotEmpty);
    // A group stays whole; a window too narrow for all of them moves the
    // last ones to a second line, still ending at the right edge.
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: _barGroupGap,
      children: [
        for (final group in groups)
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: group,
          ),
      ],
    );
  }
}

const _barGroupGap = 20.0;

class _NextHint extends StatelessWidget {
  const _NextHint({
    required this.next,
    required this.finishing,
    required this.completed,
    required this.metrics,
    this.floating = false,
  });

  final PlayerNextFile next;
  final ValueListenable<bool> finishing;
  final ValueListenable<bool> completed;
  final _ControlsMetrics metrics;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final accent = playerAccentColor(Theme.of(context).colorScheme);
    final label =
        '${AppLocalizations.of(context).playerPlayNext}: ${next.title}';
    return ListenableBuilder(
      listenable: Listenable.merge([finishing, completed]),
      builder: (context, _) {
        final active = finishing.value || completed.value;
        if (floating && !active) return const SizedBox.shrink();
        return TweenAnimationBuilder<double>(
          key: ValueKey(active),
          tween: Tween(begin: active ? 1 : 0, end: 0),
          duration: motionDuration(context, const Duration(milliseconds: 1700)),
          builder: (context, value, child) {
            final wave = math.pow(math.sin(value * math.pi * 2), 2).toDouble();
            return DecoratedBox(
              decoration: BoxDecoration(
                color: floating
                    ? playerPlateBackground
                    : active
                    ? accent.withValues(alpha: .13 + .27 * wave * value)
                    : Colors.transparent,
                border: Border.all(
                  color: active
                      ? accent.withValues(alpha: .9)
                      : floating
                      ? playerPlateBorder
                      : Colors.transparent,
                ),
              ),
              child: child,
            );
          },
          child: _GlyphButton(
            key: Key(
              floating
                  ? 'player_floating_next_button'
                  : 'player_next_file_button',
            ),
            glyph: PixelIcon(PixelGlyph.skipNext, size: metrics.barGlyph),
            color: active ? accent : null,
            iconSize: metrics.barGlyph,
            size: floating ? const Size.square(48) : metrics.barButton,
            label: label,
            onPressed: next.play,
          ),
        );
      },
    );
  }
}

/// A button of the bottom bar, and the lock at the top by touch. Pixel
/// glyphs share one height scale, so one size fits every button.
class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.glyph,
    required this.label,
    required this.onPressed,
    required this.metrics,
    this.selected = false,
    super.key,
  });

  final _ControlsMetrics metrics;

  /// Its state's glyph; it cross-fades when the state changes it.
  final PixelGlyph glyph;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return _GlyphButton(
      glyph: PixelIcon(glyph, key: ValueKey(glyph)),
      iconSize: metrics.barGlyph,
      size: metrics.barButton,
      label: label,
      selected: selected,
      onPressed: onPressed,
    );
  }
}

/// Mute button; hovering reveals a volume slider beside it.
class _VolumeControl extends StatefulWidget {
  const _VolumeControl({
    required this.userVolume,
    required this.metrics,
    required this.onToggleMute,
    required this.onVolume,
    required this.onActiveChanged,
  });

  final ValueListenable<double> userVolume;
  final _ControlsMetrics metrics;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onVolume;
  final ValueChanged<bool> onActiveChanged;

  @override
  State<_VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<_VolumeControl> {
  bool _hovered = false;
  bool _dragging = false;

  bool get _expanded => _hovered || _dragging;

  void _setDragging(bool dragging) {
    if (!mounted || _dragging == dragging) return;
    setState(() => _dragging = dragging);
    widget.onActiveChanged(dragging);
  }

  @override
  void dispose() {
    if (_dragging) widget.onActiveChanged(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accent = playerAccentColor(Theme.of(context).colorScheme);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ValueListenableBuilder<double>(
        valueListenable: widget.userVolume,
        builder: (context, volume, _) {
          final muted = volume <= 0;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedSize(
                duration: motionDuration(
                  context,
                  const Duration(milliseconds: 150),
                ),
                // Let the drag readout float above the bar without changing
                // row height; clip only while expanding or collapsing on hover.
                clipBehavior: _dragging ? Clip.none : Clip.hardEdge,
                child: _expanded
                    ? _SquareVolumeSlider(
                        key: const Key('player_volume_slider'),
                        value: volume.clamp(0.0, 100.0),
                        barHeight: widget.metrics.barButton.height,
                        color: accent,
                        onChanged: widget.onVolume,
                        onDragChanged: _setDragging,
                      )
                    : const SizedBox.shrink(),
              ),
              _BarButton(
                key: const Key('player_mute_button'),
                metrics: widget.metrics,
                glyph: muted
                    ? PixelGlyph.volumeOff
                    : volume < 50
                    ? PixelGlyph.volumeDown
                    : PixelGlyph.volumeUp,
                label: muted ? l10n.playerUnmute : l10n.playerMute,
                onPressed: widget.onToggleMute,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Square volume track and thumb matching [PlayerSeekBar] and [_BrightnessSlider].
class _SquareVolumeSlider extends StatefulWidget {
  const _SquareVolumeSlider({
    required this.value,
    required this.barHeight,
    required this.color,
    required this.onChanged,
    required this.onDragChanged,
    super.key,
  });

  static const _width = 104.0;
  static const _thumbRest = 12.0;
  static const _thumbActive = 14.0;
  static const _horizontalInset = _thumbActive / 2;
  static const _step = PlayerImmersiveControls.volumeStep;

  final double value;
  final double barHeight;
  final Color color;
  final ValueChanged<double> onChanged;
  final ValueChanged<bool> onDragChanged;

  @override
  State<_SquareVolumeSlider> createState() => _SquareVolumeSliderState();
}

class _SquareVolumeSliderState extends State<_SquareVolumeSlider> {
  bool _hovered = false;
  bool _dragging = false;

  bool get _active => _hovered || _dragging;

  double _valueAt(double dx) {
    final trackWidth =
        _SquareVolumeSlider._width - _SquareVolumeSlider._horizontalInset * 2;
    if (trackWidth <= 0) return 0;
    final fraction = ((dx - _SquareVolumeSlider._horizontalInset) / trackWidth)
        .clamp(0.0, 1.0);
    return fraction * 100.0;
  }

  void _setDragging(bool dragging) {
    if (_dragging == dragging) return;
    setState(() => _dragging = dragging);
    widget.onDragChanged(dragging);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = widget.value.clamp(0.0, 100.0);
    final fraction = value / 100.0;
    final trackHeight = _active ? 4.0 : 3.0;
    final thumbSize = _active
        ? _SquareVolumeSlider._thumbActive
        : _SquareVolumeSlider._thumbRest;
    final trackWidth =
        _SquareVolumeSlider._width - _SquareVolumeSlider._horizontalInset * 2;
    final thumbCenter =
        _SquareVolumeSlider._horizontalInset + fraction * trackWidth;
    final totalHeight = widget.barHeight;
    final centerY = totalHeight / 2;
    final increased = (value + _SquareVolumeSlider._step).clamp(0.0, 100.0);
    final decreased = (value - _SquareVolumeSlider._step).clamp(0.0, 100.0);
    final anim = motionDuration(context, const Duration(milliseconds: 120));

    return Semantics(
      slider: true,
      label: l10n.playerVolume,
      value: '${value.round()}%',
      increasedValue: '${increased.round()}%',
      decreasedValue: '${decreased.round()}%',
      onIncrease: () => widget.onChanged(increased),
      onDecrease: () => widget.onChanged(decreased),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapUp: (details) =>
              widget.onChanged(_valueAt(details.localPosition.dx)),
          onPanStart: (details) {
            _setDragging(true);
            widget.onChanged(_valueAt(details.localPosition.dx));
          },
          onPanUpdate: (details) =>
              widget.onChanged(_valueAt(details.localPosition.dx)),
          onPanEnd: (_) => _setDragging(false),
          onPanCancel: () => _setDragging(false),
          child: SizedBox(
            width: _SquareVolumeSlider._width,
            height: totalHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (_dragging)
                  Positioned.fill(
                    child: CustomSingleChildLayout(
                      delegate: _VolumeReadoutPosition(
                        anchorX: thumbCenter,
                        thumbTop:
                            centerY - _SquareVolumeSlider._thumbActive / 2,
                      ),
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: Text(
                            '${value.round()}%',
                            key: const Key('player_volume_slider_readout'),
                            maxLines: 1,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            style: playerTimeStyle.copyWith(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: _SquareVolumeSlider._horizontalInset,
                  right: _SquareVolumeSlider._horizontalInset,
                  top: centerY - trackHeight / 2,
                  height: trackHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Colors.white30),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: fraction,
                        child: ColoredBox(color: widget.color),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: thumbCenter - thumbSize / 2,
                  top: centerY - thumbSize / 2,
                  child: AnimatedContainer(
                    duration: anim,
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      color: widget.color,
                      boxShadow: const [
                        BoxShadow(color: Colors.black45, blurRadius: 6),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VolumeReadoutPosition extends SingleChildLayoutDelegate {
  const _VolumeReadoutPosition({required this.anchorX, required this.thumbTop});

  final double anchorX;
  final double thumbTop;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      const BoxConstraints();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(0.0, size.width - childSize.width);
    final dx = (anchorX - childSize.width / 2).clamp(0.0, maxX);
    final dy = thumbTop - childSize.height - 6;
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(_VolumeReadoutPosition oldDelegate) =>
      oldDelegate.anchorX != anchorX || oldDelegate.thumbTop != thumbTop;
}
