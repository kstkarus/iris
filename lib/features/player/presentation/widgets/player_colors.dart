import 'package:flutter/material.dart';

/// The player's accent over video: the app's signal, which reads the same
/// on a dark frame in both themes.
Color playerAccentColor(ColorScheme scheme) => scheme.tertiaryFixed;

/// Shared surface, border and text tokens for floating plates and panels over video.
const playerPlateBackground = Color(0xE0111110);
const playerPlateBorder = Color(0x21FFFFFF);
const playerPlateActionBorder = Color(0x38FFFFFF);
const playerPlateDivider = Color(0x14FFFFFF);
const playerPlateText = Color(0xFFECEAE4);
const playerPlateSecondary = Color(0xFFA19E97);
const playerPlateWarning = Color(0xFFFFD93B);
const playerOverlayBlurSigma = 24.0;
