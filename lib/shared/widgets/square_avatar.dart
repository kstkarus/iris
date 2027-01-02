import 'package:flutter/material.dart';

import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/network_image.dart';

/// A user's picture: circular, framed by a hairline so avatars read distinctly
/// from rectangular anime and character posters; a picture that is missing or
/// does not load leaves the frame empty.
class SquareAvatar extends StatelessWidget {
  const SquareAvatar({
    required this.url,
    required this.size,
    this.borderColor,
    super.key,
  });

  final String url;
  final double size;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: borderColor ?? scheme.outlineVariant),
          ),
          child: ClipOval(
            clipBehavior: Clip.antiAlias,
            child: ColoredBox(
              color: scheme.surfaceContainer,
              child: url.isEmpty
                  ? null
                  : Image(
                      key: ValueKey(url),
                      image: networkImage(url),
                      fit: BoxFit.cover,
                      frameBuilder: (context, child, frame, _) {
                        if (frame == null) return const SizedBox.shrink();
                        return TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: motionDuration(
                            context,
                            const Duration(milliseconds: 160),
                          ),
                          curve: Curves.easeOutCubic,
                          builder: (_, opacity, child) =>
                              Opacity(opacity: opacity, child: child),
                          child: child,
                        );
                      },
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
