import 'package:flutter/material.dart';

import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/widgets/dither_switcher.dart';
import 'package:iris/shared/widgets/network_image.dart';
import 'package:iris/shared/widgets/pixel_noise.dart';

/// Cover art in the 2:3 poster ratio, framed by a hairline so light covers
/// keep their edge on a light background. A cover on its way is
/// [PixelNoise] and develops out of it; a missing one is an empty frame.
class PosterImage extends StatelessWidget {
  const PosterImage({
    required this.url,
    this.fallback,
    this.borderColor,
    this.borderRadius = AppRadius.smBorder,
    super.key,
  });

  static const aspectRatio = 2 / 3;

  final String url;
  final Widget? fallback;
  final Color? borderColor;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = url.isEmpty
        ? fallback ?? ColoredBox(color: scheme.surfaceContainer)
        : Image(
            image: networkImage(url),
            fit: BoxFit.cover,
            frameBuilder: (context, child, frame, synchronous) {
              if (synchronous) return child;
              return DitherSwitcher(
                expand: true,
                child: frame == null
                    ? const PixelNoise(key: ValueKey('noise'))
                    : KeyedSubtree(key: const ValueKey('cover'), child: child),
              );
            },
            errorBuilder: (context, error, stackTrace) =>
                fallback ?? ColoredBox(color: scheme.surfaceContainer),
          );
    final clipped = borderRadius == BorderRadius.zero
        ? content
        : ClipRRect(
            borderRadius: borderRadius,
            clipBehavior: Clip.antiAlias,
            child: content,
          );
    final effectiveBorder = borderColor ?? scheme.outlineVariant;
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: effectiveBorder == Colors.transparent
          ? clipped
          : DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                border: Border.all(color: effectiveBorder),
              ),
              child: clipped,
            ),
    );
  }
}
