import 'package:flutter/material.dart';

import 'package:iris/entities/anime/presentation/anime_poster_card.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';

/// A catalog title: the cover first, then the names and one short line of
/// facts. Airing titles carry the signal mark; one in the user's list
/// carries its status on the cover.
class AnimeCard extends StatelessWidget {
  const AnimeCard({
    required this.item,
    this.showUserRateBadge = true,
    this.footer,
    this.onTap,
    super.key,
  });

  final AnimeListItem item;
  final bool showUserRateBadge;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AnimePosterCard(
    anime: item.anime,
    userRate: item.userRate,
    showUserRateBadge: showUserRateBadge,
    footer: footer,
    onTap: onTap,
  );
}
