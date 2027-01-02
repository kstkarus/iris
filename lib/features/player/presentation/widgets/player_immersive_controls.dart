import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'package:iris/features/player/domain/entities/player_skip_segment.dart';
import 'package:iris/features/player/domain/player_timeline_parts.dart';
import 'package:iris/features/player/presentation/playback/media_kit_player_engine.dart';
import 'package:iris/features/player/presentation/playback/player_track_availability.dart';
import 'package:iris/features/player/presentation/widgets/player_auto_hiding_offer.dart';
import 'package:iris/features/player/presentation/widgets/player_countdown.dart';
import 'package:iris/features/player/presentation/widgets/player_episodes_drawer.dart';
import 'package:iris/features/player/presentation/widgets/player_seek_bar.dart';
import 'package:iris/features/player/presentation/widgets/player_viewport_factory.dart';
import 'package:iris/features/player/presentation/widgets/player_wait_indicator.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/utils/duration_formatter.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/window/screen_brightness_control.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/dither_transition.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/features/player/presentation/widgets/player_glyph_switcher.dart';
import 'package:iris/features/player/presentation/widgets/player_offers.dart';
import 'package:iris/features/player/presentation/widgets/player_colors.dart';

part 'immersive/immersive_glyph_button.dart';
part 'immersive/immersive_bottom_bar.dart';
part 'immersive/immersive_plates.dart';
part 'immersive/height_reporter.dart';
part 'immersive/controls_metrics.dart';
part 'immersive/touch_gestures.dart';
part 'immersive/screen_lock.dart';
part 'immersive/brightness_slider.dart';

/// How fast the controls, and what hides with them, fade.
const _controlsFade = Duration(milliseconds: 250);
const _hudDuration = Duration(milliseconds: 900);

/// Opens a panel as a popover of [anchor], its button; completes when the
/// panel closes.
typedef PlayerPanelOpener = Future<void> Function(BuildContext anchor);

/// Streaming-app controls drawn over a full-bleed video: the way back and
/// the episodes at the top, play/pause in the middle, the titles and
/// the timeline at the bottom, the episodes in a drawer on the right.
///
/// With a pointer they hide with the cursor after a few seconds of
/// playback without pointer activity and stay while paused, hovered or
/// with the drawer open; a click on the video plays or pauses. By touch a
/// tap on the video shows or hides them, a touch on them keeps them a
/// while longer, and the buttons are finger-sized; the volume and full
/// screen are the phone's own. The video takes a phone's gestures too
/// (see [_TouchGestures]): double taps at the sides seek, a long press
/// plays at 2×, a pinch fills the screen. The lock at the top stops every
/// touch, and Back, while playback goes on; a tap shows the way to unlock
/// for a few seconds. The titles show only while paused, as in streaming
/// apps, and the subtitles move above whatever the controls
/// cover at the bottom. Back closes the open drawer first.
///
/// Keyboard: Space/K play-pause (Space held plays at 2× until let go),
/// ←/→ and J/L ∓10 s, ↑/↓ volume, M mute,
/// F full screen, Z fit/fill, N next episode, S skip, E episodes, Esc closes the drawer
/// or leaves full screen.
///
/// In Android picture in picture only the video shows. iOS keeps the player
/// page under the system window and shows a placeholder, or the failure
/// card, with Back and Restore. Offers and the resume notice keep counting
/// down unseen so returning from picture in picture never resets them.
class PlayerImmersiveControls extends StatefulWidget {
  const PlayerImmersiveControls({
    required this.engine,
    required this.chrome,
    required this.video,
    required this.statsPanel,
    this.startupLabel,
    this.slowWaitHint,
    this.failure,
    required this.fullscreen,
    required this.onToggleFullscreen,
    required this.onShowTracks,
    required this.onShowSettings,
    this.input = PlayerInputMode.pointer,
    this.onSubtitleClearance,
    this.videoFit,
    this.brightness,
    this.next,
    this.pictureInPicture = false,
    this.onPictureInPicture,
    this.windowsPictureInPicture = false,
    this.externalPictureInPicture = false,
    this.onRestorePictureInPicture,
    this.onDismissPictureInPicture,
    this.onDragPictureInPicture,
    super.key,
  });

  static const hideAfter = Duration(seconds: 3);
  static const seekStep = Duration(seconds: 10);
  static const volumeStep = 5.0;

  /// Space held this long during playback plays at 2× until let go; a
  /// shorter press plays or pauses as it is let go.
  static const spaceHoldDelay = Duration(milliseconds: 300);

  final MediaKitPlayerEngine engine;
  final PlayerChrome chrome;
  final PlayerInputMode input;

  /// The video, drawn on black.
  final Widget video;

  /// While the stream starts: what it waits for. A spinner takes the play
  /// button's place meanwhile.
  final String? startupLabel;

  /// Optional muted note shown beneath [startupLabel] if startup takes long.
  final String? slowWaitHint;

  /// Shown above the controls when playback failed, in place of the tap layer
  /// and the spinner. The centre buttons go too: they would drive a player
  /// that failed.
  final Widget? failure;
  final Widget statsPanel;
  final ValueListenable<bool> fullscreen;
  final VoidCallback onToggleFullscreen;

  /// Open the panels from their buttons; done when they close.
  final PlayerPanelOpener onShowTracks;
  final PlayerPanelOpener onShowSettings;
  final PlayerNextFile? next;

  /// Pixels the visible controls cover at the bottom of a box of the given
  /// size (0 while hidden), so the subtitles can move above them.
  final void Function(double clearance, Size viewSize)? onSubtitleClearance;

  /// How the video fits its box; by touch a pinch switches it between the
  /// whole video and the screen filled with it.
  final ValueNotifier<BoxFit>? videoFit;

  /// By touch, a slider at the left sets it while the controls show.
  final ScreenBrightnessControl? brightness;

  /// The player is in a small window over other apps.
  final bool pictureInPicture;

  /// Goes into picture in picture; null where there is none.
  final VoidCallback? onPictureInPicture;

  /// Windows keeps this player page open in a compact native window.
  final bool windowsPictureInPicture;

  /// iOS shows a system PiP window over this page; the video stays mounted
  /// but hidden, and the page shows a placeholder or the failure card.
  final bool externalPictureInPicture;
  final VoidCallback? onRestorePictureInPicture;
  final VoidCallback? onDismissPictureInPicture;
  final VoidCallback? onDragPictureInPicture;

  @override
  State<PlayerImmersiveControls> createState() =>
      _PlayerImmersiveControlsState();
}

class _PlayerImmersiveControlsState extends State<PlayerImmersiveControls> {
  final _focusNode = FocusNode(debugLabel: 'player_immersive_controls');

  /// What keeps the controls on screen besides a paused player.
  final _holds = <Object>{};

  Player? _player;
  StreamSubscription<bool>? _playingSubscription;
  bool _playing = false;

  /// The offers over the video follow it once their first showing is over.
  final _visibility = ValueNotifier<bool>(true);
  bool get _controlsVisible => _visibility.value;
  set _controlsVisible(bool visible) => _visibility.value = visible;

  bool _episodesOpen = false;
  bool _episodesMounted = false;

  _ScreenLock _lock = _ScreenLock.unlocked;
  Timer? _unlockPlateTimer;
  bool get _locked => _lock != _ScreenLock.unlocked;

  /// The panel open from the bar; its button shows it, and the controls
  /// stay while it is open.
  Object? _openPanel;
  Timer? _hideTimer;

  /// The controls' margins from the screen's edges, past a camera cutout.
  EdgeInsets _insets = EdgeInsets.zero;

  /// The bottom controls' parts at their full sizes, so the subtitles move
  /// once per change, not with every frame of the titles' animation.
  double _titleHeight = 0;
  double _barHeight = 0;
  Size _viewSize = Size.zero;

  /// The clearance last decided on, and the one the owner was told.
  double? _targetClearance;
  double? _reportedClearance;
  Size? _reportedViewSize;
  Timer? _lowerSubtitlesTimer;

  Widget? _hud;
  Timer? _hudTimer;
  double _volumeBeforeMute = 100;

  /// Space is down; let go before [PlayerImmersiveControls.spaceHoldDelay]
  /// it plays or pauses, held past it during playback it plays at 2×.
  bool _spaceDown = false;
  bool _spaceFastForward = false;
  Timer? _spaceHoldTimer;

  /// A window that loses the focus never hears Space let go.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _attachPlayer();
    _restartHideTimer();
    _lifecycle = AppLifecycleListener(onInactive: _releaseSpace);
  }

  @override
  void didUpdateWidget(covariant PlayerImmersiveControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    _attachPlayer();
    if (widget.pictureInPicture != oldWidget.pictureInPicture) {
      // Replaced controls receive no MouseRegion.onExit when unmounted.
      _holds.clear();
      widget.pictureInPicture ? _enterPictureInPicture() : _showControls();
    }
    if (widget.chrome.episodes == null && (_episodesOpen || _episodesMounted)) {
      _episodesOpen = false;
      _episodesMounted = false;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _spaceHoldTimer?.cancel();
    if (_spaceFastForward) widget.engine.holdFastForward(false);
    _playingSubscription?.cancel();
    _hideTimer?.cancel();
    _lowerSubtitlesTimer?.cancel();
    _hudTimer?.cancel();
    _unlockPlateTimer?.cancel();
    _visibility.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Follows the engine's current player; a new one replaces it when the
  /// decoding preferences change.
  void _attachPlayer() {
    final engine = widget.engine;
    final player = engine.hasPlayer ? engine.player : null;
    if (identical(player, _player)) return;
    _playingSubscription?.cancel();
    _player = player;
    _playing = player?.state.playing ?? false;
    _playingSubscription = player?.stream.playing.listen(_onPlaying);
  }

  void _onPlaying(bool playing) {
    if (!mounted || playing == _playing) return;
    setState(() {
      _playing = playing;
      if (!playing && !_locked) _controlsVisible = true;
    });
    if (playing) _restartHideTimer();
  }

  bool get _touch => widget.input == PlayerInputMode.touch;

  /// Nothing over the video in the small window: the controls, the drawer,
  /// a panel and the HUD go.
  void _enterPictureInPicture() {
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    if (_openPanel != null) Navigator.of(context).maybePop();
    _controlsVisible = widget.windowsPictureInPicture;
    if (widget.windowsPictureInPicture) _restartHideTimer();
    _episodesOpen = false;
    _episodesMounted = false;
    _hud = null;
  }

  /// The bottom controls' height once the titles finish showing or hiding.
  double get _bottomHeight =>
      _barHeight + _insets.bottom + (_playing ? 0 : _titleHeight);

  /// Where offers over the video stop, clear of the timeline and, on a
  /// narrow screen, of the buttons under it.
  double get _offerClearance =>
      _insets.bottom + math.max(_barHeight, PlayerSeekBar.height) + 24;

  /// Just above the bottom controls, with a little air.
  double get _subtitleClearanceAbove => _bottomHeight + 12;

  /// Tells the owner how much of the bottom the controls cover. The
  /// subtitles rise at once, before the titles grow under them, and come
  /// down only after the titles have collapsed.
  void _reportSubtitleClearance() {
    final report = widget.onSubtitleClearance;
    if (report == null) return;
    // A little air between the subtitles and the controls.
    final clearance =
        !widget.pictureInPicture && _controlsVisible && _barHeight > 0
        ? _subtitleClearanceAbove
        : 0.0;
    final viewSize = _viewSize;
    if (clearance == _targetClearance && viewSize == _reportedViewSize) return;
    _targetClearance = clearance;
    _lowerSubtitlesTimer?.cancel();

    void send() {
      if (!mounted) return;
      _reportedClearance = clearance;
      _reportedViewSize = viewSize;
      report(clearance, viewSize);
    }

    final reported = _reportedClearance;
    if (reported != null &&
        clearance < reported &&
        viewSize == _reportedViewSize) {
      _lowerSubtitlesTimer = Timer(_BottomSection.titleAnimation, send);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => send());
    }
  }

  void _onTitleHeight(double height) {
    if (mounted && height != _titleHeight) {
      setState(() => _titleHeight = height);
    }
  }

  void _onBarHeight(double height) {
    if (mounted && height != _barHeight) setState(() => _barHeight = height);
  }

  void _showControls() {
    if (_locked) return;
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _restartHideTimer();
  }

  /// A tap on the video by touch: hides the controls at once, also while
  /// paused, or shows them for a while.
  void _toggleControls() {
    if (!_controlsVisible) {
      _showControls();
      return;
    }
    _hideTimer?.cancel();
    setState(() => _controlsVisible = false);
  }

  /// A finger on the screen keeps visible controls a while longer; showing
  /// hidden ones is the tap's to decide.
  void _onTouchDown() {
    if (_controlsVisible) _restartHideTimer();
  }

  /// Everything over the video goes and takes no touches; playback goes
  /// on.
  void _lockScreen() {
    AppHaptics.light();
    _hideTimer?.cancel();
    setState(() {
      _lock = _ScreenLock.locked;
      _controlsVisible = false;
      _episodesOpen = false;
      _episodesMounted = false;
    });
  }

  /// A touch on the locked screen shows the way out for a while.
  void _revealUnlock({bool fromTap = false}) {
    if (fromTap && _lock == _ScreenLock.locked) AppHaptics.warning();
    _unlockPlateTimer?.cancel();
    setState(() => _lock = _ScreenLock.revealed);
    _unlockPlateTimer = Timer(_ScreenLock.plateShownFor, () {
      if (mounted && _lock == _ScreenLock.revealed) {
        setState(() => _lock = _ScreenLock.locked);
      }
    });
  }

  void _unlockScreen() {
    AppHaptics.light();
    _unlockPlateTimer?.cancel();
    setState(() => _lock = _ScreenLock.unlocked);
    _showControls();
  }

  void _restartHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(PlayerImmersiveControls.hideAfter, _hideIfIdle);
  }

  void _hideIfIdle() {
    if (!mounted || !_playing || _episodesOpen || _holds.isNotEmpty) return;
    setState(() => _controlsVisible = false);
  }

  void _setHold(Object reason, bool held) {
    if (held) {
      _holds.add(reason);
      return;
    }
    if (_holds.remove(reason)) _restartHideTimer();
  }

  void _togglePlay() {
    _focusNode.requestFocus();
    unawaited(widget.engine.togglePlayPause());
  }

  void _seekBy(Duration delta) {
    final player = _player;
    if (player == null) return;
    final duration = player.state.duration;
    var target = widget.engine.position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    unawaited(widget.engine.seek(target));
    _showControls();
  }

  void _seekTo(Duration position) {
    unawaited(widget.engine.seek(position));
  }

  void _setVolume(double volume, {bool showHud = true}) {
    if (_player == null) return;
    final clamped = volume.clamp(0.0, 100.0);
    unawaited(widget.engine.setUserVolume(clamped));
    if (showHud) {
      _showHud(
        _VolumeHud(key: const Key('player_volume_hud'), volume: clamped),
      );
    } else if (_hud is _VolumeHud) {
      _hudTimer?.cancel();
      setState(() => _hud = null);
    }
  }

  void _showHud(Widget hud) {
    _hudTimer?.cancel();
    setState(() => _hud = hud);
    _hudTimer = Timer(_hudDuration, () {
      if (mounted) setState(() => _hud = null);
    });
  }

  void _changeVolume(double delta) {
    _setVolume(widget.engine.userVolume.value + delta);
  }

  void _toggleMute() {
    if (_player == null) return;
    final volume = widget.engine.userVolume.value;
    if (volume > 0) {
      _volumeBeforeMute = volume;
      _setVolume(0);
    } else {
      _setVolume(_volumeBeforeMute > 0 ? _volumeBeforeMute : 100);
    }
  }

  void _skip() {
    if (widget.engine.skipSegment.value != null) {
      unawaited(widget.engine.skipCurrentSegment());
    } else if (widget.engine.skipForwardOffered.value) {
      unawaited(widget.engine.skipForward());
    }
  }

  Future<void> _showPanel(
    Object panel,
    PlayerPanelOpener open,
    BuildContext anchor,
  ) async {
    if (_openPanel != null) return;
    setState(() => _openPanel = panel);
    _setHold(panel, true);
    try {
      await open(anchor);
    } finally {
      if (mounted) {
        setState(() => _openPanel = null);
        _setHold(panel, false);
      }
    }
  }

  void _openEpisodes() {
    if (widget.chrome.episodes == null || _locked) return;
    setState(() {
      _episodesMounted = true;
      _episodesOpen = true;
      _controlsVisible = true;
    });
  }

  void _closeEpisodes() {
    if (!_episodesOpen) return;
    setState(() => _episodesOpen = false);
    _focusNode.requestFocus();
    _restartHideTimer();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (_episodesOpen || event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    const step = PlayerImmersiveControls.volumeStep;
    _changeVolume(dy < 0 ? step : -step);
  }

  void _onSpaceDown() {
    _spaceDown = true;
    _spaceHoldTimer?.cancel();
    _spaceHoldTimer = Timer(
      PlayerImmersiveControls.spaceHoldDelay,
      _startSpaceFastForward,
    );
  }

  KeyEventResult _onSpaceUp() {
    final held = _spaceFastForward;
    _releaseSpace();
    if (!held) {
      _togglePlay();
      _showControls();
    }
    return KeyEventResult.handled;
  }

  /// Paused, a held Space is only slow to let go: it plays on release.
  void _startSpaceFastForward() {
    if (!mounted || !_spaceDown || !_playing) return;
    setState(() => _spaceFastForward = true);
    widget.engine.holdFastForward(true);
  }

  void _releaseSpace() {
    _spaceHoldTimer?.cancel();
    _spaceDown = false;
    if (!_spaceFastForward) return;
    widget.engine.holdFastForward(false);
    if (mounted) setState(() => _spaceFastForward = false);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // Let go wherever the focus went meanwhile (the drawer opened).
    if (event.logicalKey == LogicalKeyboardKey.space &&
        event is KeyUpEvent &&
        _spaceDown) {
      return _onSpaceUp();
    }
    if (event is KeyUpEvent || _locked) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (widget.externalPictureInPicture) {
      if (key == LogicalKeyboardKey.escape && event is! KeyRepeatEvent) {
        widget.onRestorePictureInPicture?.call();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (widget.windowsPictureInPicture) {
      if (key == LogicalKeyboardKey.escape) {
        widget.onRestorePictureInPicture?.call();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyF ||
          key == LogicalKeyboardKey.keyE ||
          key == LogicalKeyboardKey.keyN ||
          key == LogicalKeyboardKey.keyS) {
        return KeyEventResult.handled;
      }
      if (key != LogicalKeyboardKey.space &&
          key != LogicalKeyboardKey.keyK &&
          key != LogicalKeyboardKey.arrowLeft &&
          key != LogicalKeyboardKey.arrowRight &&
          key != LogicalKeyboardKey.keyJ &&
          key != LogicalKeyboardKey.keyL) {
        return KeyEventResult.ignored;
      }
    }
    // The drawer is modal: its cards take the arrows, the player only the
    // keys that close it.
    if (_episodesOpen &&
        key != LogicalKeyboardKey.keyE &&
        key != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    const step = PlayerImmersiveControls.seekStep;
    const volumeStep = PlayerImmersiveControls.volumeStep;
    final videoFit = widget.videoFit;

    // Held keys repeat only for seeking and volume.
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyJ) {
      _seekBy(-step);
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyL) {
      _seekBy(step);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _changeVolume(volumeStep);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _changeVolume(-volumeStep);
    } else if (event is KeyRepeatEvent) {
      return KeyEventResult.ignored;
    } else if (key == LogicalKeyboardKey.space) {
      if (widget.failure != null) return KeyEventResult.ignored;
      _onSpaceDown();
    } else if (key == LogicalKeyboardKey.keyK) {
      if (widget.failure != null) return KeyEventResult.ignored;
      _togglePlay();
      _showControls();
    } else if (key == LogicalKeyboardKey.keyF && !_touch) {
      widget.onToggleFullscreen();
    } else if (key == LogicalKeyboardKey.keyZ && !_touch && videoFit != null) {
      final fit = videoFit.value == BoxFit.contain
          ? BoxFit.cover
          : BoxFit.contain;
      videoFit.value = fit;
      _showHud(
        _FitHud(
          key: const Key('player_fit_plate'),
          fit: fit,
          alignment: Alignment.center,
        ),
      );
    } else if (key == LogicalKeyboardKey.keyM) {
      _toggleMute();
    } else if (key == LogicalKeyboardKey.keyN && widget.next != null) {
      widget.next!.play();
    } else if (key == LogicalKeyboardKey.keyS) {
      _skip();
    } else if (key == LogicalKeyboardKey.keyE) {
      _episodesOpen ? _closeEpisodes() : _openEpisodes();
    } else if (key == LogicalKeyboardKey.escape) {
      if (_episodesOpen) {
        _closeEpisodes();
      } else if (widget.fullscreen.value) {
        widget.onToggleFullscreen();
      } else {
        return KeyEventResult.ignored;
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final accent = playerAccentColor(Theme.of(context).colorScheme);
    final player = _player;
    final visible = _controlsVisible;
    final metrics = _ControlsMetrics.of(widget.input);
    _insets = metrics.insets(MediaQuery.paddingOf(context));
    _reportSubtitleClearance();

    final pictureInPicture = widget.pictureInPicture;
    // Everything over the video stays built in picture in picture, only
    // unseen, so it keeps its state for the full player.
    final overlays = Stack(
      fit: StackFit.expand,
      children: [
        // A paused frame steps back behind the titles and controls.
        IgnorePointer(
          child: AnimatedOpacity(
            key: const Key('player_pause_dim'),
            opacity: !_playing && widget.startupLabel == null ? 1 : 0,
            duration: motionDuration(context, _BottomSection.titleAnimation),
            child: const ColoredBox(color: Color(0x59000000)),
          ),
        ),
        if (widget.failure == null) ...[
          if (_touch)
            _TouchGestures(
              enabled: !_locked,
              playing: _playing,
              position: () => widget.engine.position,
              duration: () => _player?.state.duration ?? Duration.zero,
              onTap: _toggleControls,
              onSeek: _seekTo,
              onFastForward: widget.engine.holdFastForward,
              videoFit: widget.videoFit,
            )
          else
            GestureDetector(
              key: const Key('player_immersive_tap_layer'),
              behavior: HitTestBehavior.opaque,
              onTap: _togglePlay,
              onDoubleTap: widget.onToggleFullscreen,
            ),
          _BufferingSpinner(
            engine: widget.engine,
            color: accent,
            startupLabel: widget.startupLabel,
            slowWaitHint: widget.slowWaitHint,
            playBox: metrics.playBox,
          ),
        ],
        if (widget.windowsPictureInPicture)
          GestureDetector(
            key: const Key('player_picture_in_picture_drag_surface'),
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => widget.onDragPictureInPicture?.call(),
            onDoubleTap: widget.onRestorePictureInPicture,
          ),
        IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            key: const Key('player_immersive_controls'),
            opacity: visible ? 1 : 0,
            duration: motionDuration(context, _controlsFade),
            child: player == null
                ? const SizedBox.shrink()
                : _buildControls(context, player, accent, metrics),
          ),
        ),
        // Above the controls: the message and its retry take the taps
        // where they are, and the controls keep the rest of the screen.
        // iOS PiP shows the same card on the placeholder layer instead.
        if (!widget.externalPictureInPicture) ?widget.failure,
        _buildOffers(widget.chrome.notice, accent, metrics),
        if (widget.chrome.mark case final mark?)
          Positioned(
            key: const ValueKey('player_mark_slot'),
            top: _insets.top + metrics.backButton + 12,
            left: _insets.left + (_touch && widget.brightness != null ? 40 : 0),
            right: _insets.right + (widget.next == null ? 0 : 60),
            child: Offstage(
              offstage:
                  _locked || pictureInPicture || widget.windowsPictureInPicture,
              child: TickerMode(
                enabled:
                    !_locked &&
                    !pictureInPicture &&
                    !widget.windowsPictureInPicture,
                child: mark(context, _visibility),
              ),
            ),
          ),
        if (widget.next case final next?
            when !_controlsVisible &&
                !_locked &&
                !pictureInPicture &&
                !widget.windowsPictureInPicture)
          Positioned(
            key: const ValueKey('player_floating_next_slot'),
            top: _insets.top + metrics.backButton + 12,
            right: _insets.right,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: motionDuration(context, _controlsFade),
              builder: (context, value, child) =>
                  Opacity(opacity: value, child: child),
              child: _NextHint(
                next: next,
                finishing: widget.engine.finishing,
                completed: widget.engine.completed,
                metrics: metrics,
                floating: true,
              ),
            ),
          ),
        if (!widget.windowsPictureInPicture) ...[
          if (_hud case final hud?)
            hud
          else if (_spaceFastForward)
            const _FastForwardHud(key: Key('player_fast_forward_plate')),
        ],
        if (!widget.windowsPictureInPicture &&
            _episodesMounted &&
            widget.chrome.episodes != null)
          PlayerEpisodesDrawer(
            key: const ValueKey('player_episodes_drawer_slot'),
            open: _episodesOpen,
            onClose: _closeEpisodes,
            onExited: () {
              if (mounted && !_episodesOpen) {
                setState(() => _episodesMounted = false);
              }
            },
            builder: widget.chrome.episodes!,
            caption: widget.chrome.episodesCaption,
          ),
      ],
    );
    final overlaysOffstage =
        pictureInPicture && !widget.windowsPictureInPicture;
    final overVideo = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Colors.black,
          child: Offstage(
            offstage: widget.externalPictureInPicture,
            child: widget.video,
          ),
        ),
        Offstage(
          offstage: overlaysOffstage,
          child: ExcludeFocus(excluding: overlaysOffstage, child: overlays),
        ),
        if (widget.externalPictureInPicture)
          _ExternalPictureInPictureLayer(
            chrome: widget.chrome,
            metrics: metrics,
            insets: _insets,
            failure: widget.failure,
            onRestore: widget.onRestorePictureInPicture,
          ),
      ],
    );
    final controls = Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKey,
      child: MouseRegion(
        cursor: visible || widget.externalPictureInPicture
            ? MouseCursor.defer
            : SystemMouseCursors.none,
        onHover: (_) => _showControls(),
        child: Listener(
          onPointerDown: (_) => _touch ? _onTouchDown() : _showControls(),
          onPointerSignal: _onPointerSignal,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AbsorbPointer(absorbing: _locked, child: overVideo),
              if (_locked)
                _LockLayer(
                  revealed: _lock == _ScreenLock.revealed,
                  onReveal: () => _revealUnlock(fromTap: true),
                  onUnlock: _unlockScreen,
                ),
            ],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewSize = constraints.biggest;
        // Hover tooltips get in the way over video (the stats chips have
        // some); the controls label themselves for screen readers instead.
        return PopScope(
          // A locked screen only shows the way to unlock.
          canPop: !_episodesOpen && !_locked,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            _locked ? _revealUnlock() : _closeEpisodes();
          },
          child: TooltipVisibility(visible: false, child: controls),
        );
      },
    );
  }

  Widget _buildControls(
    BuildContext context,
    Player player,
    Color accent,
    _ControlsMetrics metrics,
  ) {
    if (widget.windowsPictureInPicture) {
      return _buildWindowsPictureInPictureControls(context, player);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        const _Scrims(),
        Align(
          alignment: Alignment.topCenter,
          child: MouseRegion(
            onEnter: (_) => _setHold(#top, true),
            onExit: (_) => _setHold(#top, false),
            child: _TopBar(
              chrome: widget.chrome,
              statsPanel: widget.statsPanel,
              metrics: metrics,
              insets: _insets,
              onLock: _touch ? _lockScreen : null,
            ),
          ),
        ),
        // A failed player has nothing to play; the failure stands here.
        if (widget.failure == null)
          Center(
            child: _CenterButton(
              playing: _playing,
              engine: widget.engine,
              metrics: metrics,
              starting: widget.startupLabel != null,
              onPlayPause: _togglePlay,
            ),
          ),
        Align(
          alignment: Alignment.bottomCenter,
          child: MouseRegion(
            onEnter: (_) => _setHold(#bottom, true),
            onExit: (_) => _setHold(#bottom, false),
            child: ValueListenableBuilder<Tracks>(
              valueListenable: widget.engine.availableTracks,
              builder: (context, tracks, _) => _BottomSection(
                chrome: widget.chrome,
                metrics: metrics,
                insets: _insets,
                showTitle: !_playing,
                onTitleHeight: _onTitleHeight,
                onBarHeight: _onBarHeight,
                player: player,
                userVolume: widget.engine.userVolume,
                timeline: widget.engine.timeline,
                accent: accent,
                next: widget.next,
                finishing: widget.engine.finishing,
                completed: widget.engine.completed,
                fullscreen: widget.fullscreen,
                onSeek: _seekTo,
                onSeekActive: (active) => _setHold(#seek, active),
                onToggleMute: _toggleMute,
                onVolume: (volume) => _setVolume(volume, showHud: false),
                onVolumeActive: (active) => _setHold(#volume, active),
                openPanel: _openPanel,
                onPictureInPicture: widget.onPictureInPicture,
                onShowTracks: tracks.hasTrackChoice || _openPanel == #tracks
                    ? (anchor) =>
                          _showPanel(#tracks, widget.onShowTracks, anchor)
                    : null,
                onShowSettings: (anchor) =>
                    _showPanel(#settings, widget.onShowSettings, anchor),
                onToggleFullscreen: widget.onToggleFullscreen,
                onEpisodes: widget.chrome.episodes == null
                    ? null
                    : _openEpisodes,
              ),
            ),
          ),
        ),
        if (widget.brightness case final brightness? when _touch)
          // Between the back button and the bottom controls, beside the
          // titles' column.
          AnimatedPositioned(
            duration: motionDuration(context, _BottomSection.titleAnimation),
            left: _insets.left - _BrightnessSlider.glyphInset,
            top: _insets.top + metrics.backButton + 12,
            bottom: _bottomHeight + 12,
            child: _BrightnessSlider(
              control: brightness,
              onActive: (active) => _setHold(#brightness, active),
            ),
          ),
      ],
    );
  }

  Widget _buildWindowsPictureInPictureControls(
    BuildContext context,
    Player player,
  ) {
    final l10n = AppLocalizations.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: 4,
          right: 4,
          child: MouseRegion(
            onEnter: (_) => _setHold(#compactControls, true),
            onExit: (_) => _setHold(#compactControls, false),
            child: _GlyphButton(
              key: const Key('player_picture_in_picture_dismiss'),
              glyph: const PixelIcon(PixelGlyph.close, size: 20),
              iconSize: 20,
              size: const Size.square(44),
              label: l10n.playerClosePictureInPicture,
              onPressed: () => widget.onDismissPictureInPicture?.call(),
              onFocusChange: _onCompactControlFocus,
            ),
          ),
        ),
        Positioned(
          bottom: 4,
          right: 4,
          child: MouseRegion(
            onEnter: (_) => _setHold(#compactControls, true),
            onExit: (_) => _setHold(#compactControls, false),
            child: _GlyphButton(
              key: const Key('player_picture_in_picture_restore'),
              glyph: const PixelIcon(PixelGlyph.fullscreenExit, size: 20),
              iconSize: 20,
              size: const Size.square(44),
              label: l10n.playerRestoreFromPictureInPicture,
              onPressed: () => widget.onRestorePictureInPicture?.call(),
              onFocusChange: _onCompactControlFocus,
            ),
          ),
        ),
        if (widget.failure == null &&
            widget.startupLabel == null &&
            widget.engine.phase.value == PlayerEnginePhase.ready)
          Center(
            child: MouseRegion(
              onEnter: (_) => _setHold(#compactControls, true),
              onExit: (_) => _setHold(#compactControls, false),
              child: _PlayPauseButton(
                playing: _playing,
                size: 48,
                glyphSize: 24,
                label: _playing
                    ? l10n.playerPauseButton
                    : l10n.playerPlayButton,
                onPressed: _togglePlay,
                onFocusChange: _onCompactControlFocus,
              ),
            ),
          ),
      ],
    );
  }

  void _onCompactControlFocus(bool focused) {
    if (focused) {
      _holds.add(#compactControlFocus);
      _showControls();
    } else {
      _setHold(#compactControlFocus, false);
    }
  }

  /// The notice and skip offer divide the width above the timeline.
  Widget _buildOffers(
    PlayerNotice? notice,
    Color accent,
    _ControlsMetrics metrics,
  ) {
    final engine = widget.engine;
    final left = _insets.left + (_touch && widget.brightness != null ? 40 : 0);
    final hidden = _locked || widget.pictureInPicture;
    return Positioned(
      left: left,
      right: _insets.right,
      bottom: _offerClearance,
      child: Offstage(
        offstage: hidden,
        child: ExcludeFocus(
          excluding: hidden,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final layoutWidth = hidden
                  ? math.max(constraints.maxWidth, 640.0)
                  : constraints.maxWidth;
              return OverflowBox(
                alignment: AlignmentDirectional.bottomStart,
                fit: OverflowBoxFit.deferToChild,
                minWidth: 0,
                maxWidth: layoutWidth,
                child: SizedBox(
                  width: layoutWidth,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: notice == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: EdgeInsets.only(
                                  bottom: _playing
                                      ? 0
                                      : math.max(0, _titleHeight - 12),
                                ),
                                child: Align(
                                  key: const ValueKey('player_notice_slot'),
                                  alignment: Alignment.bottomLeft,
                                  child: ConstrainedBox(
                                    // Leave the centered play target clear even in a
                                    // short landscape viewport with large text.
                                    constraints: BoxConstraints(
                                      maxWidth: math.max(
                                        0,
                                        (layoutWidth +
                                                    _insets.right -
                                                    left -
                                                    metrics.playBox) /
                                                2 -
                                            8,
                                      ),
                                    ),
                                    child: _NoticeCard(
                                      key: ValueKey((
                                        notice.onTimeout,
                                        notice.id,
                                      )),
                                      notice: notice,
                                      accent: accent,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: notice == null
                              ? layoutWidth
                              : layoutWidth * .4,
                        ),
                        child: MouseRegion(
                          onEnter: (_) => _setHold(#offers, true),
                          onExit: (_) => _setHold(#offers, false),
                          child: PlayerSkipSegmentOffer(
                            segment: engine.skipSegment,
                            controlsVisible: _visibility,
                            running: engine.advancing,
                            fallback: _SkipForwardOffer(
                              engine: engine,
                              controlsVisible: _visibility,
                            ),
                            plate: (label, _) => _OfferButton.outlined(
                              key: const Key('player_skip_segment_button'),
                              label: label,
                              onPressed: () {
                                if (engine.skipSegment.value?.kind ==
                                    PlayerSkipKind.opening) {
                                  AppHaptics.light();
                                }
                                unawaited(engine.skipCurrentSegment());
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Scrims extends StatelessWidget {
  const _Scrims();

  static const _topScrimHeight = 160.0;
  static const _bottomScrimHeight = 320.0;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Both keep their full sizes while the window fits them, and shrink
          // together below their sum.
          final scale = math.min(
            1.0,
            constraints.maxHeight / (_topScrimHeight + _bottomScrimHeight),
          );
          return Column(
            children: [
              SizedBox(
                key: const Key('player_scrim_top'),
                height: _topScrimHeight * scale,
                width: double.infinity,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xB3000000), Color(0x00000000)],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                key: const Key('player_scrim_bottom'),
                height: _bottomScrimHeight * scale,
                width: double.infinity,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x00000000),
                        Color(0x99000000),
                        Color(0xE6000000),
                      ],
                      stops: [0, 0.55, 1],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.chrome,
    required this.statsPanel,
    required this.metrics,
    required this.insets,
    required this.onLock,
  });

  final PlayerChrome chrome;
  final Widget statsPanel;
  final _ControlsMetrics metrics;
  final EdgeInsets insets;

  /// Locks the screen; by touch only, in the corner opposite the way back.
  final VoidCallback? onLock;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      // The arrow's glyph starts in line with the titles and the timeline,
      // the lock's ends in line with the bar's last glyph.
      padding: EdgeInsets.fromLTRB(
        insets.left - metrics.backButtonInset,
        insets.top,
        insets.right - (onLock == null ? 0 : metrics.barButtonInset),
        insets.top,
      ),
      child: Row(
        // A first row of details sits on the arrow's axis; more rows of
        // them grow downwards.
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _GlyphButton(
            key: const Key('player_back_button'),
            glyph: const PixelIcon(PixelGlyph.arrowLeft),
            iconSize: metrics.backGlyph,
            size: Size.square(metrics.backButton),
            label: l10n.playerBack,
            onPressed: chrome.onBack,
          ),
          const SizedBox(width: 12),
          statsPanel,
          if (onLock case final onLock?) ...[
            const SizedBox(width: 12),
            _BarButton(
              key: const Key('player_lock_button'),
              metrics: metrics,
              glyph: PixelGlyph.lock,
              label: l10n.playerLockScreen,
              onPressed: onLock,
            ),
          ],
        ],
      ),
    );
  }
}
