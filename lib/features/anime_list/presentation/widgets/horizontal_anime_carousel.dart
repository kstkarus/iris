import 'package:flutter/material.dart';

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/presentation/widgets/anime_card.dart';
import 'package:iris/shared/widgets/horizontal_card_carousel.dart';

/// A horizontal row of catalog [AnimeCard]s backed by [HorizontalCardCarousel].
class HorizontalAnimeCarousel extends StatelessWidget {
  const HorizontalAnimeCarousel({
    required this.items,
    required this.onOpenAnime,
    this.padding = EdgeInsets.zero,
    this.loading = false,
    this.showUserRateBadge = true,
    this.footerBuilder,
    this.cardWidth,
    super.key,
  });

  static const _standInCount = 8;

  final List<AnimeListItem> items;
  final ValueChanged<AnimeListItem> onOpenAnime;
  final EdgeInsetsGeometry padding;
  final bool loading;
  final bool showUserRateBadge;
  final Widget? Function(BuildContext context, AnimeListItem item)?
  footerBuilder;
  final double? cardWidth;

  @override
  Widget build(BuildContext context) {
    final visibleCount = loading
        ? (items.isNotEmpty ? items.length : _standInCount)
        : items.length;
    final visible = loading
        ? [
            for (var i = 0; i < visibleCount; i++)
              _standInItems[i % _standInItems.length],
          ]
        : items;

    return HorizontalCardCarousel(
      itemCount: visible.length,
      firstItemKey: items.isEmpty ? null : items.first.anime.id,
      padding: padding,
      loading: loading,
      cardWidth: cardWidth,
      itemBuilder: (context, index) {
        final item = visible[index];
        return AnimeCard(
          key: loading ? null : ValueKey(item.anime.id),
          item: item,
          showUserRateBadge: showUserRateBadge,
          footer: loading ? null : footerBuilder?.call(context, item),
          onTap: loading ? null : () => onOpenAnime(item),
        );
      },
    );
  }
}

const _standInItems = [
  AnimeListItem(
    anime: AnimeSummary(
      id: '',
      name: 'An anime title',
      russian: 'Its name in Russian',
      kind: 'tv',
      score: 8.5,
      status: 'released',
      episodes: 24,
      episodesAired: 24,
      airedOn: '2025-01-01',
      posterUrl: '',
    ),
  ),
  AnimeListItem(
    anime: AnimeSummary(
      id: '',
      name: 'A longer anime title',
      russian: 'Name',
      kind: 'movie',
      score: 8.2,
      status: 'released',
      episodes: 1,
      episodesAired: 1,
      airedOn: '2024-01-01',
      posterUrl: '',
    ),
  ),
  AnimeListItem(
    anime: AnimeSummary(
      id: '',
      name: 'Seasonal title',
      russian: 'Another Russian name',
      kind: 'tv',
      score: 7.9,
      status: 'ongoing',
      episodes: 12,
      episodesAired: 6,
      airedOn: '2026-10-01',
      posterUrl: '',
    ),
  ),
];
