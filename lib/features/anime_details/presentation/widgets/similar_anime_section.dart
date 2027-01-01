import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/entities/anime/presentation/anime_poster_card.dart';
import 'package:iris/features/anime_details/presentation/cubit/similar_anime_cubit.dart';
import 'package:iris/features/anime_details/presentation/models/anime_details_preview.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/navigation/branch_navigation.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/dither_switcher.dart';
import 'package:iris/shared/widgets/horizontal_card_carousel.dart';

/// Horizontal carousel of Shikimori similar titles below Related on an anime's
/// details page. Silently collapses when unavailable or empty.
class SimilarAnimeSection extends StatelessWidget {
  const SimilarAnimeSection({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SimilarAnimeCubit?>();
    if (cubit == null) return const SizedBox.shrink();

    return BlocBuilder<SimilarAnimeCubit, SimilarAnimeState>(
      bloc: cubit,
      builder: (context, state) {
        final Widget child;
        if (state case SimilarAnimeLoaded(:final items) when items.isNotEmpty) {
          final l10n = AppLocalizations.of(context);
          final compact = WindowSizeClass.of(context).isCompact;
          child = Padding(
            key: const ValueKey('similar_content'),
            padding: const EdgeInsets.only(top: 32),
            child: DetailSection(
              label: l10n.animeDetailsSimilarTitle,
              child: HorizontalCardCarousel(
                key: const Key('similar_anime_carousel'),
                itemCount: items.length,
                firstItemKey: items.first.anime.id,
                cardWidth: compact ? 132 : 148,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return AnimePosterCard(
                    anime: item.anime,
                    userRate: item.userRate,
                    onTap: () => context.pushInCurrentBranch(
                      'anime-details',
                      pathParameters: {'id': item.anime.id},
                      extra: AnimeDetailsPreview.fromSummary(item.anime),
                    ),
                  );
                },
              ),
            ),
          );
        } else {
          child = const SizedBox.shrink(key: ValueKey('similar_empty'));
        }
        return DitherSwitcher(
          collapse: true,
          duration: const Duration(milliseconds: 240),
          resizeDuration: const Duration(milliseconds: 200),
          child: child,
        );
      },
    );
  }
}
