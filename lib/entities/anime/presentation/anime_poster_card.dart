import 'package:flutter/material.dart';

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_badge.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_book_cubit.dart';
import 'package:iris/features/settings/presentation/anime_title_labels.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/utils/anime_metadata_formatter.dart';
import 'package:iris/shared/utils/incomplete_date.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/pixel_separated_text.dart';
import 'package:iris/shared/widgets/poster_image.dart';
import 'package:iris/shared/widgets/poster_tap_surface.dart';

/// Shared anime poster card: cover first (with live [UserRateBadge] from
/// [UserRateBookCubit]), then localized names and one short line of facts.
class AnimePosterCard extends StatelessWidget {
  const AnimePosterCard({
    required this.anime,
    this.userRate,
    this.showUserRateBadge = true,
    this.footer,
    this.onTap,
    super.key,
  });

  final AnimeSummary anime;
  final UserRate? userRate;

  /// Set to false when every card in the enclosing list shares the same
  /// status (e.g. the "From Planned" shelf) so the badge isn't tautological.
  final bool showUserRateBadge;

  /// Optional extra row below the metadata facts (e.g. friend context on the
  /// "From friends" showcase shelf).
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final titles = watchAnimeTitleLabels(context, anime.titles);
    final rate = showUserRateBadge
        ? context.watchUserRate(anime.id, userRate)
        : null;
    final airing = anime.status == 'ongoing';
    final announced = anime.status == 'anons';
    final year = yearOfIsoDate(anime.airedOn);
    final facts = [
      formatAnimeKind(l10n, anime.kind),
      if (airing) ...[
        formatAnimeStatus(l10n, anime.status),
        if (anime.episodesAired > 0 && anime.episodes > 0)
          '${anime.episodesAired}/${anime.episodes}',
      ] else if (announced && anime.airedOn.isNotEmpty)
        formatAiredOn(l10n, anime.airedOn)
      else if (year != null)
        '$year',
    ];
    final factStyle = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w400,
    );
    final scoreStyle = DetailLayout.monoTelemetryStyle(
      theme.textTheme.labelMedium,
      color: scheme.onSurface,
    );
    final titleStyle = theme.textTheme.titleSmall!.copyWith(
      fontWeight: FontWeight.w500,
      height: 1.2,
    );
    final alternateStyle = theme.textTheme.bodySmall!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final textScaler = MediaQuery.textScalerOf(context);
    // Paragraphs round line heights; reserve whole lines before multiplying.
    double lineHeight(TextStyle style) =>
        (textScaler.scale(style.fontSize!) * (style.height ?? 1))
            .ceilToDouble();

    return PosterTapSurface(
      onTap: onTap,
      builder: (context, hovered, focused) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PosterHoverFrame(
              hovered: hovered,
              focused: focused,
              poster: PosterImage(
                url: anime.posterUrl,
                borderColor: Colors.transparent,
                borderRadius: BorderRadius.zero,
              ),
              overlay: rate != null
                  ? PositionedDirectional(
                      start: 0,
                      bottom: 0,
                      end: 0,
                      child: Align(
                        alignment: AlignmentDirectional.bottomStart,
                        child: UserRateBadge(
                          rate: rate,
                          totalEpisodes: anime.episodes,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: lineHeight(titleStyle) * 2,
              ),
              child: Text(
                titles.primary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
            ),
            const SizedBox(height: 2),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: lineHeight(alternateStyle),
              ),
              child: Text(
                titles.secondary ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: alternateStyle,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (airing) ...[
                  SizedBox.square(
                    dimension: 6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.tertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: PixelSeparatedText.parts(
                    facts,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: factStyle,
                  ),
                ),
                if (anime.score > 0)
                  Text(
                    formatAnimeScoreValue(l10n, anime.score),
                    semanticsLabel: formatAnimeScore(l10n, anime.score),
                    style: scoreStyle,
                  ),
              ],
            ),
            if (footer case final footer?) ...[
              const SizedBox(height: 8),
              footer,
            ],
          ],
        ),
      ),
    );
  }
}
