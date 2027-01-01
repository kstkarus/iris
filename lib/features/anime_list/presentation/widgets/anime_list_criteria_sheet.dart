import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_status_label.dart';
import 'package:iris/features/anime_list/domain/entities/anime_genre.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_bloc.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_event.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_search_bloc.dart';
import 'package:iris/features/anime_list/presentation/cubit/anime_genres_cubit.dart';
import 'package:iris/features/anime_list/presentation/cubit/anime_list_preview_cubit.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/adaptive/show_adaptive_sheet.dart';
import 'package:iris/shared/widgets/app_skeleton.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/dither_switcher.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/section_label.dart';
import 'package:iris/shared/widgets/segmented_choice.dart';
import 'package:iris/shared/widgets/status_views.dart';

/// Opens sort and filter controls: a bottom sheet on phones, a dialog on
/// wider windows.
///
/// When [onApplied] is provided, the sheet starts from [initialSort] /
/// [initialFilters] / [signedIn] and invokes [onApplied] instead of reading
/// [AnimeListBloc] from [context].
Future<void> showAnimeListCriteriaSheet(
  BuildContext context, {
  String? search,
  AnimeListSortOption? initialSort,
  AnimeListFilters? initialFilters,
  bool? signedIn,
  void Function(AnimeListSortOption sort, AnimeListFilters filters)? onApplied,
}) {
  final bloc = onApplied == null ? context.read<AnimeListBloc>() : null;
  final genres = context.read<AnimeGenresCubit?>()?..load();
  final preview = context.read<AnimeListPreviewCubit?>();
  final searchQuery =
      search ??
      context.read<AnimeSearchBloc?>()?.state.query ??
      bloc?.state.query ??
      '';

  return showAdaptiveSheet<void>(
    context: context,
    builder: (_) => _AnimeListCriteriaSheet(
      initialSort:
          initialSort ?? bloc?.state.sort ?? AnimeListSortOption.popularity,
      initialFilters:
          initialFilters ?? bloc?.state.filters ?? const AnimeListFilters(),
      signedIn: signedIn ?? bloc?.state.signedIn ?? false,
      onApplied:
          onApplied ??
          (sort, filters) =>
              bloc!.add(AnimeListCriteriaApplied(sort: sort, filters: filters)),
      genres: genres,
      preview: preview,
      now: DateTime.now(),
      search: searchQuery,
    ),
  );
}

const _minScoreOptions = [6, 7, 8];

class _AnimeListCriteriaSheet extends StatefulWidget {
  const _AnimeListCriteriaSheet({
    required this.initialSort,
    required this.initialFilters,
    required this.signedIn,
    required this.onApplied,
    required this.genres,
    required this.preview,
    required this.now,
    required this.search,
  });

  final AnimeListSortOption initialSort;
  final AnimeListFilters initialFilters;
  final bool signedIn;
  final void Function(AnimeListSortOption sort, AnimeListFilters filters)
  onApplied;
  final String search;

  /// Null leaves genres out.
  final AnimeGenresCubit? genres;
  final AnimeListPreviewCubit? preview;

  /// The day the seasons on offer count from.
  final DateTime now;

  @override
  State<_AnimeListCriteriaSheet> createState() =>
      _AnimeListCriteriaSheetState();
}

class _AnimeListCriteriaSheetState extends State<_AnimeListCriteriaSheet> {
  late AnimeListSortOption _sort;
  late Set<AnimeKindFilter> _kinds;
  late Set<AnimeStatusFilter> _statuses;
  late Set<UserRateStatus> _myList;
  late bool _hideCompleted;
  late bool _hideInList;
  late Set<AnimeGenre> _genres;
  late Set<SeasonFilter> _seasons;
  late Set<AnimeRatingFilter> _ratings;
  late Set<AnimeDurationFilter> _durations;
  late Set<AnimeOriginFilter> _origins;
  late int? _minScore;
  late final List<SeasonFilter> _seasonOptions;
  late final bool _signedIn;

  @override
  void initState() {
    super.initState();
    final filters = widget.initialFilters;
    _signedIn = widget.signedIn;
    _sort = widget.initialSort;
    _kinds = Set.of(filters.kinds);
    _statuses = Set.of(filters.statuses);
    _myList = Set.of(filters.myList);
    _hideCompleted = filters.hideCompleted;
    _hideInList = filters.hideInList;
    _genres = Set.of(filters.genres);
    _seasons = Set.of(filters.seasons);
    _ratings = Set.of(filters.ratings);
    _durations = Set.of(filters.durations);
    _origins = Set.of(filters.origins);
    _minScore = filters.minScore;
    // A season chosen before the presets moved on stays offered.
    final presets = seasonFilterPresets(widget.now);
    _seasonOptions = [
      ...presets,
      ...filters.seasons.where((season) => !presets.contains(season)),
    ];
    _preview();
  }

  @override
  void dispose() {
    widget.preview?.cancel();
    super.dispose();
  }

  AnimeListFilters get _filters => AnimeListFilters(
    kinds: Set.unmodifiable(_kinds),
    statuses: Set.unmodifiable(_statuses),
    myList: _signedIn && !_hideInList ? Set.unmodifiable(_myList) : const {},
    hideCompleted: _signedIn && !_hideInList && _hideCompleted,
    hideInList: _signedIn && _hideInList,
    genres: Set.unmodifiable(_genres),
    seasons: Set.unmodifiable(_seasons),
    ratings: Set.unmodifiable(_ratings),
    durations: Set.unmodifiable(_durations),
    origins: Set.unmodifiable(_origins),
    minScore: _minScore,
  );

  void _preview() => widget.preview?.update(
    AnimeListQuery(
      page: 1,
      limit: AnimeListPreviewCubit.limit,
      search: widget.search,
      sort: _sort,
      filters: _filters,
    ),
  );

  void _change(VoidCallback change) {
    setState(change);
    _preview();
  }

  void _reset() {
    if (_filters.hasAny || _sort != AnimeListSortOption.popularity) {
      AppHaptics.selection();
    }
    _change(() {
      _sort = AnimeListSortOption.popularity;
      _kinds = {};
      _statuses = {};
      _myList = {};
      _hideCompleted = false;
      _hideInList = false;
      _genres = {};
      _seasons = {};
      _ratings = {};
      _durations = {};
      _origins = {};
      _minScore = null;
    });
  }

  void _apply() {
    final sort = _sort;
    final filters = _filters;
    Navigator.of(context).pop();
    widget.onApplied(sort, filters);
  }

  void _toggle<T>(Set<T> set, T value, bool selected) {
    _change(() => selected ? set.add(value) : set.remove(value));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final preview = widget.preview;
    final countStyle = DetailLayout.monoTelemetryStyle(
      const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.animeListFiltersTitle,
                style: textTheme.titleLarge?.copyWith(
                  fontFamily: DetailLayout.sansFont,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionLabel(
                        l10n.animeListSortSectionTitle,
                        style: _criteriaSectionTitleStyle(theme),
                        uppercase: false,
                      ),
                      const SizedBox(height: 8),
                      SegmentedChoice<AnimeListSortOption>(
                        key: const Key('catalog_sort_choice'),
                        options: [
                          for (final sort in AnimeListSortOption.values)
                            SegmentedOption(
                              value: sort,
                              label: animeListSortLabel(l10n, sort),
                            ),
                        ],
                        selected: _sort,
                        onSelected: (sort) => _change(() => _sort = sort),
                      ),
                      const SizedBox(height: 20),
                      _CriteriaSection(
                        title: l10n.animeListTypeSectionTitle,
                        options: [
                          for (final kind in AnimeKindFilter.values)
                            _FilterTag(
                              label: animeKindFilterLabel(l10n, kind),
                              selected: _kinds.contains(kind),
                              onChanged: (selected) =>
                                  _toggle(_kinds, kind, selected),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _CriteriaSection(
                        title: l10n.animeListStatusSectionTitle,
                        options: [
                          for (final status in AnimeStatusFilter.values)
                            _FilterTag(
                              label: animeStatusFilterLabel(l10n, status),
                              selected: _statuses.contains(status),
                              onChanged: (selected) =>
                                  _toggle(_statuses, status, selected),
                            ),
                        ],
                      ),
                      if (_signedIn) ...[
                        const SizedBox(height: 20),
                        _CriteriaSection(
                          title: l10n.userRateTitle,
                          options: [
                            for (final status in UserRateStatus.values)
                              _FilterTag(
                                label: userRateStatusLabel(l10n, status),
                                selected:
                                    !_hideInList && _myList.contains(status),
                                onChanged: (selected) => _change(() {
                                  if (selected) {
                                    _hideInList = false;
                                    _myList.add(status);
                                  } else {
                                    _myList.remove(status);
                                  }
                                }),
                              ),
                            _FilterTag(
                              label: l10n.animeListHideCompleted,
                              selected: !_hideInList && _hideCompleted,
                              onChanged: (selected) => _change(() {
                                if (selected) _hideInList = false;
                                _hideCompleted = selected;
                              }),
                            ),
                            _FilterTag(
                              label: l10n.animeListHideInList,
                              selected: _hideInList,
                              onChanged: (selected) => _change(() {
                                _hideInList = selected;
                                if (selected) {
                                  _myList.clear();
                                  _hideCompleted = false;
                                }
                              }),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      _CriteriaSection(
                        title: l10n.animeListScoreSectionTitle,
                        options: [
                          for (final score in _minScoreOptions)
                            _FilterTag(
                              label: l10n.animeListMinScore(score),
                              selected: _minScore == score,
                              onChanged: (selected) => _change(
                                () => _minScore = selected ? score : null,
                              ),
                            ),
                        ],
                      ),
                      if (widget.genres case final genres?)
                        _GenresSection(
                          cubit: genres,
                          selected: _genres,
                          onChanged: (genre, selected) =>
                              _toggle(_genres, genre, selected),
                        ),
                      const SizedBox(height: 20),
                      _CriteriaSection(
                        title: l10n.animeListSeasonSectionTitle,
                        options: [
                          for (final season in _seasonOptions)
                            _FilterTag(
                              label: seasonFilterLabel(l10n, season),
                              selected: _seasons.contains(season),
                              onChanged: (selected) =>
                                  _toggle(_seasons, season, selected),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _CriteriaSection(
                        title: l10n.animeListOriginSectionTitle,
                        options: [
                          for (final origin in AnimeOriginFilter.values)
                            _FilterTag(
                              label: animeOriginFilterLabel(l10n, origin),
                              selected: _origins.contains(origin),
                              onChanged: (selected) =>
                                  _toggle(_origins, origin, selected),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _CriteriaSection(
                        title: l10n.animeListRatingSectionTitle,
                        options: [
                          for (final rating in AnimeRatingFilter.values)
                            _FilterTag(
                              label: animeRatingFilterLabel(rating),
                              selected: _ratings.contains(rating),
                              onChanged: (selected) =>
                                  _toggle(_ratings, rating, selected),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _CriteriaSection(
                        title: l10n.animeListDurationSectionTitle,
                        options: [
                          for (final duration in AnimeDurationFilter.values)
                            _FilterTag(
                              label: animeDurationFilterLabel(l10n, duration),
                              selected: _durations.contains(duration),
                              onChanged: (selected) =>
                                  _toggle(_durations, duration, selected),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Divider(
                height: 1,
                thickness: 1,
                color: DetailLayout.ruleColor(scheme),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      textStyle: const TextStyle(
                        fontFamily: DetailLayout.sansFont,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    onPressed: _reset,
                    child: Text(l10n.animeListResetButton),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        textStyle: const TextStyle(
                          fontFamily: DetailLayout.sansFont,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: _apply,
                      child: preview == null
                          ? Text(l10n.animeListShowResults)
                          : Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(l10n.animeListShowCount('').trim()),
                                BlocBuilder<
                                  AnimeListPreviewCubit,
                                  AnimeListPreview
                                >(
                                  bloc: preview,
                                  builder: (context, state) => Stack(
                                    children: [
                                      ExcludeSemantics(
                                        child: Opacity(
                                          opacity: 0,
                                          child: Text('50+', style: countStyle),
                                        ),
                                      ),
                                      AppSkeleton(
                                        enabled: state.loading,
                                        color: scheme.onPrimary,
                                        semanticLabel: l10n.animeListLoading,
                                        child: Text(
                                          state.loading
                                              ? '00'
                                              : state.count == null
                                              ? ''
                                              : '${state.count}${state.hasMore ? '+' : ''}',
                                          style: countStyle,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GenresSection extends StatefulWidget {
  const _GenresSection({
    required this.cubit,
    required this.selected,
    required this.onChanged,
  });
  final AnimeGenresCubit cubit;
  final Set<AnimeGenre> selected;
  final void Function(AnimeGenre genre, bool selected) onChanged;

  @override
  State<_GenresSection> createState() => _GenresSectionState();
}

class _GenresSectionState extends State<_GenresSection> {
  final _expanded = <AnimeGenreKind>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return BlocBuilder<AnimeGenresCubit, AnimeGenresState>(
      bloc: widget.cubit,
      builder: (context, state) {
        final Widget child;
        if (state is AnimeGenresUnavailable) {
          child = const SizedBox.shrink(key: ValueKey('unavailable'));
        } else if (state is! AnimeGenresLoaded) {
          child = const Padding(
            key: ValueKey('loading'),
            padding: EdgeInsets.only(top: 20),
            child: SizedBox(width: 80, child: BlockSpinner()),
          );
        } else {
          final sizeDuration = motionDuration(
            context,
            const Duration(milliseconds: 200),
          );
          final sections = <Widget>[];
          for (final kind in AnimeGenreKind.values) {
            final all = state.genres
                .where((genre) => genre.kind == kind)
                .toList();
            if (all.isEmpty) continue;
            final expanded = _expanded.contains(kind);
            final visible = [
              for (final (index, genre) in all.indexed)
                if (expanded ||
                    kind == AnimeGenreKind.demographic ||
                    index < 10 ||
                    widget.selected.contains(genre))
                  genre,
            ];
            final section = _CriteriaSection(
              title: switch (kind) {
                AnimeGenreKind.genre => l10n.animeListGenresSectionTitle,
                AnimeGenreKind.demographic =>
                  l10n.animeListDemographicsSectionTitle,
                AnimeGenreKind.theme => l10n.animeListThemesSectionTitle,
              },
              options: [
                for (final genre in visible)
                  _FilterTag(
                    key: ValueKey(genre),
                    label: animeGenreLabel(l10n, genre),
                    selected: widget.selected.contains(genre),
                    onChanged: (selected) => widget.onChanged(genre, selected),
                  ),
                if (visible.length < all.length || expanded)
                  TextButton.icon(
                    key: ValueKey(('toggle_more', kind)),
                    style: TextButton.styleFrom(
                      textStyle: const TextStyle(
                        fontFamily: DetailLayout.sansFont,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    onPressed: () => setState(
                      () => expanded
                          ? _expanded.remove(kind)
                          : _expanded.add(kind),
                    ),
                    icon: AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: motionDuration(
                        context,
                        const Duration(milliseconds: 180),
                      ),
                      curve: Curves.easeOutCubic,
                      child: const PixelIcon(PixelGlyph.expand, size: 12),
                    ),
                    label: Text(
                      expanded
                          ? l10n.animeListCollapse
                          : l10n.animeListShowMore(all.length - visible.length),
                    ),
                  ),
              ],
            );
            sections.addAll([
              const SizedBox(height: 20),
              if (sizeDuration == Duration.zero)
                section
              else
                AnimatedSize(
                  duration: sizeDuration,
                  curve: Curves.easeOutCubic,
                  alignment: AlignmentDirectional.topStart,
                  child: section,
                ),
            ]);
          }
          child = Column(
            key: const ValueKey('loaded'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: sections,
          );
        }
        return DitherSwitcher(
          collapse: true,
          resizeDuration: const Duration(milliseconds: 200),
          duration: const Duration(milliseconds: 220),
          child: child,
        );
      },
    );
  }
}

class _FilterTag extends StatelessWidget {
  const _FilterTag({
    required this.label,
    required this.selected,
    required this.onChanged,
    super.key,
  });
  final String label;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unselectedBorder = DetailLayout.ruleColor(scheme);
    return Semantics(
      selected: selected,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: selected ? 1 : 0),
        duration: motionDuration(context, const Duration(milliseconds: 160)),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) {
          final background = Color.lerp(scheme.surface, scheme.onSurface, t)!;
          final foreground = Color.lerp(scheme.onSurface, scheme.surface, t)!;
          final border = Color.lerp(unselectedBorder, scheme.onSurface, t)!;
          return OutlinedButton(
            onPressed: () {
              AppHaptics.selection();
              onChanged(!selected);
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: TextStyle(
                fontFamily: DetailLayout.sansFont,
                fontSize: 13.5,
                fontWeight: t >= 0.5 ? FontWeight.w500 : FontWeight.w400,
              ),
              backgroundColor: background,
              foregroundColor: foreground,
              overlayColor: foreground,
              side: BorderSide(color: border),
            ),
            child: Text(label),
          );
        },
      ),
    );
  }
}

TextStyle? _criteriaSectionTitleStyle(ThemeData theme) =>
    theme.textTheme.titleSmall?.copyWith(
      fontFamily: DetailLayout.sansFont,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.onSurface,
    );

class _CriteriaSection extends StatelessWidget {
  const _CriteriaSection({required this.title, required this.options});

  final String title;
  final List<Widget> options;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          title,
          style: _criteriaSectionTitleStyle(theme),
          uppercase: false,
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: options),
      ],
    );
  }
}

/// How the catalog is ordered, as the sort control names it.
String animeListSortLabel(AppLocalizations l10n, AnimeListSortOption sort) =>
    switch (sort) {
      AnimeListSortOption.popularity => l10n.animeListSortPopularity,
      AnimeListSortOption.score => l10n.animeListSortScore,
      AnimeListSortOption.airedOn => l10n.animeListSortAiredOn,
    };

String animeKindFilterLabel(AppLocalizations l10n, AnimeKindFilter kind) =>
    switch (kind) {
      AnimeKindFilter.tv => l10n.animeKindTv,
      AnimeKindFilter.tv13 => l10n.animeKindTv13,
      AnimeKindFilter.movie => l10n.animeKindMovie,
      AnimeKindFilter.ova => l10n.animeKindOva,
      AnimeKindFilter.ona => l10n.animeKindOna,
    };

String animeOriginFilterLabel(
  AppLocalizations l10n,
  AnimeOriginFilter origin,
) => switch (origin) {
  AnimeOriginFilter.original => l10n.animeOriginOriginal,
  AnimeOriginFilter.manga => l10n.animeOriginManga,
  AnimeOriginFilter.lightNovel => l10n.animeOriginLightNovel,
  AnimeOriginFilter.visualNovel => l10n.animeOriginVisualNovel,
  AnimeOriginFilter.game => l10n.animeOriginGame,
};

String animeStatusFilterLabel(
  AppLocalizations l10n,
  AnimeStatusFilter status,
) => switch (status) {
  AnimeStatusFilter.released => l10n.animeStatusReleased,
  AnimeStatusFilter.ongoing => l10n.animeStatusOngoing,
  AnimeStatusFilter.announced => l10n.animeStatusAnnounced,
};

String animeRatingFilterLabel(AnimeRatingFilter rating) => switch (rating) {
  AnimeRatingFilter.g => 'G',
  AnimeRatingFilter.pg => 'PG',
  AnimeRatingFilter.pg13 => 'PG-13',
  AnimeRatingFilter.r => 'R-17',
  AnimeRatingFilter.rPlus => 'R+',
};

String animeDurationFilterLabel(
  AppLocalizations l10n,
  AnimeDurationFilter duration,
) => switch (duration) {
  AnimeDurationFilter.short => l10n.animeDurationShort,
  AnimeDurationFilter.standard => l10n.animeDurationStandard,
  AnimeDurationFilter.long => l10n.animeDurationLong,
};

String seasonFilterLabel(AppLocalizations l10n, SeasonFilter season) {
  final year = '${season.year}';
  return switch (season.kind) {
    SeasonFilterKind.season => switch (season.season!) {
      AnimeSeason.winter => l10n.animeSeasonWinter(year),
      AnimeSeason.spring => l10n.animeSeasonSpring(year),
      AnimeSeason.summer => l10n.animeSeasonSummer(year),
      AnimeSeason.fall => l10n.animeSeasonFall(year),
    },
    SeasonFilterKind.year => year,
    SeasonFilterKind.decade => l10n.animeListDecade(year),
    SeasonFilterKind.before2000 => l10n.animeListBefore2000,
  };
}

/// The genre's name in the app's language, Shikimori's own otherwise.
String animeGenreLabel(AppLocalizations l10n, AnimeGenre genre) =>
    l10n.localeName.startsWith('ru') && genre.russian.isNotEmpty
    ? genre.russian
    : genre.name;
