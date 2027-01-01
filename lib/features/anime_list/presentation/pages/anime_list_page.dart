import 'package:flutter/material.dart';

import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_list/presentation/widgets/anime_list_view.dart';
import 'package:iris/shared/widgets/adaptive/framed_app_bar.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';

/// The full catalog grid. Used directly in tests and pushed as the browse
/// screen from showcase shelves and presets (with [showAppBar] enabled so
/// Back returns cleanly to the showcase).
class AnimeListPage extends StatelessWidget {
  const AnimeListPage({
    this.detailsRepository,
    this.showAppBar = false,
    this.titleOverride,
    super.key,
  });

  final AnimeDetailsRepository? detailsRepository;
  final bool showAppBar;
  final String? titleOverride;

  @override
  Widget build(BuildContext context) {
    final topPadding = showAppBar ? 12.0 : WindowSizeClass.of(context).pageTop;
    return Scaffold(
      appBar: showAppBar ? const FramedAppBar() : null,
      body: SafeArea(
        top: !showAppBar,
        child: Padding(
          padding: EdgeInsets.only(top: topPadding),
          child: AnimeListView(
            detailsRepository: detailsRepository,
            titleOverride: titleOverride,
          ),
        ),
      ),
    );
  }
}
