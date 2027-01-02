import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/theme/over_video_theme.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';

/// Default interface typeface; numeric telemetry opts into `Medeo Mono`.
const _appFontFamily = 'Medeo Sans';

/// Monochrome ink-and-bone surfaces, restrained radii and one signal colour.
///
/// [ColorScheme.tertiary] is the signal: it marks what is live or in progress
/// (watch and download progress, the playing episode, an airing title) and
/// nothing else, so it stays meaningful. [ColorScheme.tertiaryFixed] is the
/// same signal in both themes, for marks drawn over video. Actions are
/// monochrome: the primary one is the inverted bone (or ink) button.
///
/// The light theme carries a dark twin for the player as its [OverVideoTheme].
ThemeData buildAppTheme({
  Brightness brightness = Brightness.light,
  bool withTwin = true,
  bool disableAnimations = false,
}) {
  final scheme = brightness == Brightness.dark ? _darkScheme : _lightScheme;
  final text = _textTheme(scheme);
  final dark = brightness == Brightness.dark;
  final darkTwin = withTwin && !dark
      ? buildAppTheme(
          brightness: Brightness.dark,
          withTwin: false,
          disableAnimations: disableAnimations,
        )
      : null;
  final fadeTransition = disableAnimations
      ? const _InstantFadeForwardsTransitions()
      : const FadeForwardsPageTransitionsBuilder();
  final cupertinoTransition = disableAnimations
      ? const _InstantCupertinoTransitions()
      : const CupertinoPageTransitionsBuilder();

  const xsShape = RoundedRectangleBorder(borderRadius: AppRadius.xsBorder);
  const smShape = RoundedRectangleBorder(borderRadius: AppRadius.smBorder);
  const mdShape = RoundedRectangleBorder(borderRadius: AppRadius.mdBorder);
  const buttonSize = Size(64, 44);
  const buttonPadding = EdgeInsets.symmetric(horizontal: 18);
  const buttonText = TextStyle(
    fontFamily: _appFontFamily,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w500,
  );
  const chromeText = TextStyle(
    fontFamily: _appFontFamily,
    fontSize: 12,
    height: 1.35,
  );

  final overlayBackground = dark
      ? scheme.surfaceContainerHigh
      : scheme.surfaceContainerLowest;
  final overlayBorder = dark ? scheme.outline : scheme.outlineVariant;
  final overlayElevation = dark ? 0.0 : 3.0;
  final overlayShadow = dark ? Colors.transparent : const Color(0x1F161514);
  final modalScrim = dark ? const Color(0x99000000) : const Color(0x4D161514);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: _appFontFamily,
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    canvasColor: scheme.surface,
    dividerColor: scheme.outlineVariant,
    splashFactory: NoSplash.splashFactory,
    hoverColor: scheme.onSurface.withValues(alpha: 0.06),
    focusColor: scheme.onSurface.withValues(alpha: 0.12),
    highlightColor: scheme.onSurface.withValues(alpha: 0.10),
    visualDensity: VisualDensity.standard,
    // Pages fade forward over the one before, a quiet move that suits the
    // matte surfaces; Apple platforms keep their native slide.
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: fadeTransition,
        TargetPlatform.windows: fadeTransition,
        TargetPlatform.linux: fadeTransition,
        TargetPlatform.iOS: cupertinoTransition,
        TargetPlatform.macOS: cupertinoTransition,
      },
    ),
    extensions: [if (darkTwin != null) OverVideoTheme(darkTwin)],
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const PixelIcon(PixelGlyph.arrowLeft),
      closeButtonIconBuilder: (_) => const PixelIcon(PixelGlyph.close),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 4,
      titleTextStyle: text.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        mouseCursor: _clickableCursor,
        minimumSize: const WidgetStatePropertyAll(buttonSize),
        padding: const WidgetStatePropertyAll(buttonPadding),
        textStyle: const WidgetStatePropertyAll(buttonText),
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: _unlessDisabled(
          scheme.primary,
          disabled: scheme.surfaceContainerHigh,
        ),
        foregroundColor: _unlessDisabled(
          scheme.onPrimary,
          disabled: scheme.onSurfaceVariant,
        ),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return scheme.onPrimary.withValues(alpha: 0.20);
          }
          if (states.contains(WidgetState.pressed)) {
            return scheme.onPrimary.withValues(alpha: 0.18);
          }
          if (states.contains(WidgetState.hovered)) {
            return scheme.onPrimary.withValues(alpha: 0.10);
          }
          return Colors.transparent;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: scheme.outlineVariant);
          }
          if (states.contains(WidgetState.focused)) {
            return BorderSide(
              color: scheme.onSurface.withValues(alpha: 0.48),
              width: 2,
              strokeAlign: BorderSide.strokeAlignOutside,
            );
          }
          return BorderSide.none;
        }),
        shape: const WidgetStatePropertyAll(smShape),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        mouseCursor: _clickableCursor,
        minimumSize: const WidgetStatePropertyAll(buttonSize),
        padding: const WidgetStatePropertyAll(buttonPadding),
        textStyle: const WidgetStatePropertyAll(buttonText),
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: dark
            ? WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return scheme.surfaceContainerHigh;
                }
                if (states.contains(WidgetState.pressed)) {
                  return scheme.onSurface.withValues(alpha: 0.12);
                }
                if (states.contains(WidgetState.hovered)) {
                  return scheme.onSurface.withValues(alpha: 0.08);
                }
                return scheme.onSurface.withValues(alpha: 0.04);
              })
            : _unlessDisabled(
                scheme.surfaceContainerLowest,
                disabled: scheme.surfaceContainerHigh,
              ),
        foregroundColor: _unlessDisabled(
          scheme.onSurface,
          disabled: scheme.onSurfaceVariant,
        ),
        overlayColor: dark
            ? const WidgetStatePropertyAll(Colors.transparent)
            : WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return scheme.onSurface.withValues(alpha: 0.09);
                }
                if (states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)) {
                  return scheme.onSurface.withValues(alpha: 0.05);
                }
                return Colors.transparent;
              }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: scheme.onSurface, width: 2);
          }
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: scheme.outlineVariant);
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)) {
            return BorderSide(color: scheme.outline);
          }
          return BorderSide(color: scheme.outlineVariant);
        }),
        shape: const WidgetStatePropertyAll(smShape),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        mouseCursor: _clickableCursor,
        minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12),
        ),
        textStyle: const WidgetStatePropertyAll(buttonText),
        foregroundColor: _unlessDisabled(
          scheme.onSurface,
          disabled: scheme.onSurfaceVariant,
        ),
        overlayColor: WidgetStatePropertyAll(
          scheme.onSurface.withValues(alpha: 0.08),
        ),
        side: _focusRing(scheme),
        shape: const WidgetStatePropertyAll(smShape),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        mouseCursor: _clickableCursor,
        minimumSize: const WidgetStatePropertyAll(Size.square(44)),
        shape: const WidgetStatePropertyAll(smShape),
        foregroundColor: _unlessDisabled(
          scheme.onSurface,
          disabled: scheme.onSurfaceVariant.withValues(alpha: 0.5),
        ),
        overlayColor: WidgetStatePropertyAll(
          scheme.onSurface.withValues(alpha: 0.08),
        ),
        side: _focusRing(scheme),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: mdShape,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark
          ? scheme.surfaceContainerLow
          : scheme.surfaceContainerLowest,
      hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      floatingLabelStyle: text.bodySmall?.copyWith(color: scheme.onSurface),
      helperStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      prefixIconColor: scheme.onSurfaceVariant,
      suffixIconColor: scheme.onSurfaceVariant,
      border: const OutlineInputBorder(
        borderRadius: AppRadius.smBorder,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.smBorder,
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.smBorder,
        borderSide: BorderSide(color: scheme.onSurface),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: AppRadius.smBorder,
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: AppRadius.smBorder,
        borderSide: BorderSide(color: scheme.error, width: 2),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.onSurface,
      selectionColor: scheme.onSurface.withValues(alpha: 0.24),
      selectionHandleColor: scheme.onSurface,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdBorder,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: smShape,
      mouseCursor: _clickableCursor,
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurface),
      subtitleTextStyle: text.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: overlayBackground,
      surfaceTintColor: Colors.transparent,
      elevation: overlayElevation,
      shadowColor: overlayShadow,
      barrierColor: modalScrim,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgBorder,
        side: BorderSide(color: overlayBorder),
      ),
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: overlayBackground,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: overlayBackground,
      modalBarrierColor: modalScrim,
      elevation: 0,
      modalElevation: overlayElevation,
      shadowColor: overlayShadow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgTopBorder,
        side: BorderSide(
          color: overlayBorder,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
      ),
      dragHandleColor: scheme.outline,
      dragHandleSize: const Size(32, 3),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: overlayBackground,
      surfaceTintColor: Colors.transparent,
      elevation: overlayElevation,
      shadowColor: overlayShadow,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdBorder,
        side: BorderSide(color: overlayBorder),
      ),
      textStyle: text.bodyMedium?.copyWith(color: scheme.onSurface),
      labelTextStyle: WidgetStatePropertyAll(
        text.bodyMedium?.copyWith(color: scheme.onSurface),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(overlayBackground),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(overlayElevation),
        shadowColor: WidgetStatePropertyAll(overlayShadow),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: AppRadius.mdBorder,
            side: BorderSide(color: overlayBorder),
          ),
        ),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        mouseCursor: _clickableCursor,
        foregroundColor: _unlessDisabled(
          scheme.onSurface,
          disabled: scheme.onSurfaceVariant,
        ),
        overlayColor: WidgetStatePropertyAll(
          scheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: chromeText.copyWith(
        fontSize: 13,
        color: scheme.onInverseSurface,
      ),
      actionTextColor: scheme.onInverseSurface,
      elevation: 0,
      shape: smShape,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: AppRadius.xsBorder,
      ),
      textStyle: chromeText.copyWith(color: scheme.onInverseSurface),
      waitDuration: const Duration(milliseconds: 400),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.smBorder,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      labelStyle: text.labelMedium,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.onSurface,
      linearTrackColor: scheme.surfaceContainerHighest,
      circularTrackColor: Colors.transparent,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(2),
      thumbColor: WidgetStatePropertyAll(scheme.outline),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: scheme.onSurface,
      thumbColor: scheme.onSurface,
      inactiveTrackColor: scheme.surfaceContainerHighest,
    ),
    switchTheme: SwitchThemeData(
      mouseCursor: _clickableCursor,
      trackOutlineColor: WidgetStatePropertyAll(scheme.outline),
    ),
    radioTheme: RadioThemeData(
      mouseCursor: _clickableCursor,
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onSurface
            : scheme.onSurfaceVariant,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      mouseCursor: _clickableCursor,
      shape: xsShape,
      side: BorderSide(color: scheme.onSurfaceVariant, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onSurface
            : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(scheme.surface),
    ),
  );
}

class _InstantFadeForwardsTransitions
    extends FadeForwardsPageTransitionsBuilder {
  const _InstantFadeForwardsTransitions();

  @override
  Duration get transitionDuration => Duration.zero;
}

class _InstantCupertinoTransitions extends CupertinoPageTransitionsBuilder {
  const _InstantCupertinoTransitions();

  @override
  Duration get transitionDuration => Duration.zero;
}

/// A keyboard user sees which button Enter will press; a pointer user
/// never focuses one, so the ring stays out of their way.
WidgetStateProperty<BorderSide> _focusRing(ColorScheme scheme) =>
    WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: scheme.onSurface, width: 2)
          : BorderSide.none,
    );

final _clickableCursor = WidgetStateProperty.resolveWith<MouseCursor>(
  (states) => states.contains(WidgetState.disabled)
      ? SystemMouseCursors.basic
      : SystemMouseCursors.click,
);

WidgetStateProperty<Color> _unlessDisabled(
  Color enabled, {
  required Color disabled,
}) => WidgetStateProperty.resolveWith(
  (states) => states.contains(WidgetState.disabled) ? disabled : enabled,
);

/// Proportional Geist-calibrated type scale for [Medeo Sans] (400/500/600)
/// with optical negative tracking on display and heading sizes.
TextTheme _textTheme(ColorScheme scheme) {
  TextStyle style(
    double size,
    double height, {
    FontWeight weight = FontWeight.w400,
    double spacing = 0,
    Color? color,
  }) => TextStyle(
    fontFamily: _appFontFamily,
    fontSize: size,
    height: height,
    fontWeight: weight,
    letterSpacing: spacing,
    color: color ?? scheme.onSurface,
  );

  final muted = scheme.onSurfaceVariant;
  return TextTheme(
    displayLarge: style(56, 1.04, weight: FontWeight.w600, spacing: -1.4),
    displayMedium: style(40, 1.08, weight: FontWeight.w600, spacing: -0.9),
    displaySmall: style(32, 1.12, weight: FontWeight.w600, spacing: -0.65),
    headlineLarge: style(28, 1.18, weight: FontWeight.w600, spacing: -0.5),
    headlineMedium: style(24, 1.20, weight: FontWeight.w600, spacing: -0.4),
    headlineSmall: style(20, 1.25, weight: FontWeight.w600, spacing: -0.3),
    titleLarge: style(18, 1.28, weight: FontWeight.w600, spacing: -0.25),
    titleMedium: style(15, 1.33, weight: FontWeight.w500, spacing: -0.1),
    titleSmall: style(14, 1.30, weight: FontWeight.w500),
    bodyLarge: style(15, 1.55),
    bodyMedium: style(14, 1.45),
    bodySmall: style(12, 1.40, color: muted),
    labelLarge: style(14, 1.20, weight: FontWeight.w500),
    labelMedium: style(12, 1.25, weight: FontWeight.w500),
    labelSmall: style(11, 1.25, weight: FontWeight.w500, spacing: 0.5),
  );
}

const _signal = Color(0xFF76E838);
const _onSignal = Color(0xFF0E1A06);

const _darkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFECEAE4),
  onPrimary: Color(0xFF0A0A0A),
  primaryContainer: Color(0xFF21211F),
  onPrimaryContainer: Color(0xFFECEAE4),
  secondary: Color(0xFF9F9C95),
  onSecondary: Color(0xFF0A0A0A),
  secondaryContainer: Color(0xFF1B1B19),
  onSecondaryContainer: Color(0xFFECEAE4),
  tertiary: _signal,
  onTertiary: _onSignal,
  tertiaryContainer: Color(0xFF182910),
  onTertiaryContainer: Color(0xFFB9F59A),
  tertiaryFixed: _signal,
  onTertiaryFixed: _onSignal,
  error: Color(0xFFFF6B5E),
  onError: Color(0xFF0A0A0A),
  errorContainer: Color(0xFF3A1714),
  onErrorContainer: Color(0xFFFFB4AB),
  surface: Color(0xFF0A0A0A),
  onSurface: Color(0xFFECEAE4),
  onSurfaceVariant: Color(0xFF9F9C95),
  surfaceDim: Color(0xFF070707),
  surfaceBright: Color(0xFF2C2C29),
  surfaceContainerLowest: Color(0xFF0F0F0E),
  surfaceContainerLow: Color(0xFF141413),
  surfaceContainer: Color(0xFF1B1B19),
  surfaceContainerHigh: Color(0xFF21211F),
  surfaceContainerHighest: Color(0xFF2C2C29),
  outline: Color(0x33FFFFFF),
  outlineVariant: Color(0x1CFFFFFF),
  shadow: Color(0xFF000000),
  scrim: Color(0x99000000),
  inverseSurface: Color(0xFFECEAE4),
  onInverseSurface: Color(0xFF0A0A0A),
  inversePrimary: Color(0xFF0A0A0A),
  surfaceTint: Colors.transparent,
);

const _lightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF161514),
  onPrimary: Color(0xFFFAF9F7),
  primaryContainer: Color(0xFFE2DDD7),
  onPrimaryContainer: Color(0xFF161514),
  secondary: Color(0xFF5C5954),
  onSecondary: Color(0xFFFAF9F7),
  secondaryContainer: Color(0xFFEAE6E0),
  onSecondaryContainer: Color(0xFF161514),
  // Dark enough for small status text: at least 4.5:1 on the surfaces up
  // to surfaceContainerHigh.
  tertiary: Color(0xFF237009),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFDCF2CE),
  onTertiaryContainer: Color(0xFF154404),
  tertiaryFixed: _signal,
  onTertiaryFixed: _onSignal,
  error: Color(0xFFB3261E),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFF9DEDC),
  onErrorContainer: Color(0xFF410E0B),
  surface: Color(0xFFF3F0EC),
  onSurface: Color(0xFF161514),
  onSurfaceVariant: Color(0xFF5C5954),
  surfaceDim: Color(0xFFECE8E2),
  surfaceBright: Color(0xFFFAF9F7),
  surfaceContainerLowest: Color(0xFFFAF9F7),
  surfaceContainerLow: Color(0xFFF8F6F3),
  surfaceContainer: Color(0xFFEAE6E0),
  surfaceContainerHigh: Color(0xFFE2DDD7),
  surfaceContainerHighest: Color(0xFFD6D1CA),
  outline: Color(0x38161514),
  outlineVariant: Color(0x1C161514),
  shadow: Color(0xFF161514),
  scrim: Color(0x4D161514),
  inverseSurface: Color(0xFF161514),
  onInverseSurface: Color(0xFFFAF9F7),
  inversePrimary: Color(0xFFECEAE4),
  surfaceTint: Colors.transparent,
);
