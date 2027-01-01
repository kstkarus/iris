import 'package:flutter/material.dart';

import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_list/presentation/widgets/catalog_showcase_view.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';

/// The root Catalog tab: curated discovery shelves with search and filters
/// right on top.
class CatalogShowcasePage extends StatelessWidget {
  const CatalogShowcasePage({this.detailsRepository, super.key});

  final AnimeDetailsRepository? detailsRepository;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(top: WindowSizeClass.of(context).pageTop),
          child: CatalogShowcaseView(detailsRepository: detailsRepository),
        ),
      ),
    );
  }
}
