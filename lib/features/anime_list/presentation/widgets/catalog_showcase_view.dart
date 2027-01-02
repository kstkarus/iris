import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_badge.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_status_label.dart';
import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_details/presentation/models/anime_details_preview.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_event.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_state.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_search_bloc.dart';
import 'package:iris/features/anime_list/presentation/cubit/catalog_showcase_cubit.dart';
import 'package:iris/features/anime_list/presentation/cubit/catalog_showcase_state.dart';
import 'package:iris/features/anime_list/presentation/cubit/search_history_cubit.dart';
import 'package:iris/features/anime_list/presentation/widgets/anime_grid.dart';
import 'package:iris/features/anime_list/presentation/widgets/anime_list_criteria_sheet.dart';
import 'package:iris/features/anime_list/presentation/widgets/anime_list_filter_chips.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_button.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_row.dart';
import 'package:iris/features/anime_list/presentation/widgets/horizontal_anime_carousel.dart';
import 'package:iris/features/anime_list/presentation/widgets/recent_searches.dart';
import 'package:iris/features/settings/presentation/anime_title_labels.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/navigation/branch_navigation.dart';
import 'package:iris/shared/utils/bayer_mask.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/active_layer.dart';
import 'package:iris/shared/widgets/adaptive/adaptive_content_width.dart';
import 'package:iris/shared/widgets/adaptive/adaptive_grid_row.dart';
import 'package:iris/shared/widgets/adaptive/desktop_rail_scope.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';
import 'package:iris/shared/widgets/app_skeleton.dart';
import 'package:iris/shared/widgets/busy_button_child.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/dither_switcher.dart';
import 'package:iris/shared/widgets/dither_transition.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/pixel_noise.dart';
import 'package:iris/shared/widgets/pixel_separated_text.dart';
import 'package:iris/shared/widgets/search_field.dart';
import 'package:iris/shared/widgets/search_toolbar.dart';
import 'package:iris/shared/widgets/square_avatar.dart';
import 'package:iris/shared/widgets/status_views.dart';

/// Discovery-first catalog home: search and filters at the top, quick browse
/// presets, and curated horizontal shelves underneath. Tapping any shelf
/// heading or preset opens the full filterable catalog grid on top of this
/// page so Back returns cleanly to the showcase.
class CatalogShowcaseView extends StatefulWidget {
  const CatalogShowcaseView({this.detailsRepository, super.key});

  final AnimeDetailsRepository? detailsRepository;

  @override
  State<CatalogShowcaseView> createState() => _CatalogShowcaseViewState();
}

class _CatalogShowcaseViewState extends State<CatalogShowcaseView>
    with SingleTickerProviderStateMixin {
  static const _minCardWidth = 150.0;
  static const _maxColumns = 8;
  static const _searchDebounceDuration = Duration(milliseconds: 400);

  final _showcaseScroll = ScrollController();
  final _resultsScroll = ScrollController();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();

  late final AnimationController _results = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  Timer? _searchDebounceTimer;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onFocusChanged);
    HardwareKeyboard.instance.addHandler(_handleRefreshKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleRefreshKey);
    _searchDebounceTimer?.cancel();
    _searchFocus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _showcaseScroll.dispose();
    _resultsScroll.dispose();
    _searchController.dispose();
    _results.dispose();
    super.dispose();
  }

  bool _handleRefreshKey(KeyEvent event) {
    if (!mounted ||
        _searching ||
        event is! KeyDownEvent ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) != true) {
      return false;
    }
    final focusWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusWidget is EditableText) return false;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed || keyboard.isShiftPressed) return false;
    final isF5 =
        event.logicalKey == LogicalKeyboardKey.f5 &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed;
    final isPrimaryModifier = defaultTargetPlatform == TargetPlatform.macOS
        ? keyboard.isMetaPressed && !keyboard.isControlPressed
        : keyboard.isControlPressed && !keyboard.isMetaPressed;
    final isReload =
        event.logicalKey == LogicalKeyboardKey.keyR && isPrimaryModifier;
    if (!isF5 && !isReload) return false;
    unawaited(context.read<CatalogShowcaseCubit>().refresh());
    return true;
  }

  void _onFocusChanged() {
    if (_searchFocus.hasFocus) _enterSearch();
  }

  void _enterSearch() {
    if (_searching) return;
    setState(() => _searching = true);
    _animateSearch(true);
  }

  void _recordQuery(String query) =>
      context.read<SearchHistoryCubit?>()?.record(query);

  void _submitSearch(String query) {
    _searchDebounceTimer?.cancel();
    _recordQuery(query);
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      context.read<AnimeSearchBloc>().add(AnimeListSearchChanged(trimmed));
    }
    _searchFocus.unfocus();
  }

  void _selectRecent(String query) {
    _searchController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    _recordQuery(query);
    _searchDebounceTimer?.cancel();
    context.read<AnimeSearchBloc>().add(AnimeListSearchChanged(query));
    _searchFocus.unfocus();
  }

  void _exitSearch() {
    if (!_searching) return;
    _recordQuery(_searchController.text);
    _searchDebounceTimer?.cancel();
    _searchController.clear();
    context.read<AnimeSearchBloc>()
      ..add(const AnimeListCriteriaReset())
      ..add(const AnimeListSearchCleared());
    setState(() => _searching = false);
    _animateSearch(false);
    _searchFocus.unfocus();
  }

  void _animateSearch(bool show) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _results.value = show ? 1 : 0;
    } else if (show) {
      _results.forward();
    } else {
      _results.reverse();
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounceTimer?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      context.read<AnimeSearchBloc>().add(const AnimeListSearchCleared());
      return;
    }
    _searchDebounceTimer = Timer(_searchDebounceDuration, () {
      if (!mounted) return;
      context.read<AnimeSearchBloc>().add(AnimeListSearchChanged(query));
    });
  }

  void _onSearchQueryChanged(BuildContext context, AnimeListState state) {
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
  }

  KeyEventResult _handleSearchKeyEvent(FocusNode node, KeyEvent event) {
    if (!_searching ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (_searchFocus.hasFocus && _searchController.value.composing.isValid) {
      return KeyEventResult.skipRemainingHandlers;
    }
    _exitSearch();
    return KeyEventResult.handled;
  }

  void _openBrowse(CatalogBrowsePreset preset) {
    context.pushInCurrentBranch('catalog-browse', extra: preset);
  }

  void _openAnime(AnimeListItem item) {
    context.pushInCurrentBranch(
      'anime-details',
      pathParameters: {'id': item.anime.id},
      extra: AnimeDetailsPreview.fromSummary(item.anime),
    );
  }

  void _openFilters() {
    final showcase = context.read<CatalogShowcaseCubit>().state;
    final searchBloc = context.read<AnimeSearchBloc>();
    final query = _searchController.text.trim();
    if (_searching && query.isNotEmpty) {
      showAnimeListCriteriaSheet(
        context,
        search: query,
        initialSort: searchBloc.state.sort,
        initialFilters: searchBloc.state.filters,
        signedIn: showcase.signedIn,
        onApplied: (sort, filters) {
          searchBloc.add(
            AnimeListCriteriaApplied(sort: sort, filters: filters),
          );
        },
      );
      return;
    }
    showAnimeListCriteriaSheet(
      context,
      search: '',
      initialSort: AnimeListSortOption.popularity,
      initialFilters: const AnimeListFilters(),
      signedIn: showcase.signedIn,
      onApplied: (sort, filters) {
        if (_searching) _exitSearch();
        _openBrowse(CatalogBrowsePreset(sort: sort, filters: filters));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitSearch();
      },
      child: BlocListener<AnimeSearchBloc, AnimeListState>(
        listenWhen: (previous, current) => previous.query != current.query,
        listener: _onSearchQueryChanged,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final inset = math.max(
              WindowSizeClass.of(context).pageMargin,
              (constraints.maxWidth - AdaptiveContentWidth.page) / 2,
            );
            final contentPadding = EdgeInsets.symmetric(horizontal: inset);
            final contentWidth = constraints.maxWidth - inset * 2;
            final columns = adaptiveColumnCount(
              availableWidth: contentWidth,
              minItemWidth: _minCardWidth,
              spacing: AnimeGrid.columnSpacing,
              maxColumns: _maxColumns,
            ).clamp(2, _maxColumns);
            final isWide = contentWidth >= WindowSizeClass.mediumMinWidth;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Focus(
                  skipTraversal: true,
                  canRequestFocus: false,
                  onKeyEvent: _handleSearchKeyEvent,
                  child: Padding(
                    padding: contentPadding,
                    child: _ShowcaseToolbar(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      onChanged: _onSearchChanged,
                      onSubmitted: _submitSearch,
                      onOpenFilters: _openFilters,
                      isWide: isWide,
                      searching: _searching,
                      onCancel: _searching ? _exitSearch : null,
                      detailsRepository: widget.detailsRepository,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: _ShowcaseLayers(
                    results: _results,
                    searching: _searching,
                    showcase: _ShowcaseBody(
                      controller: _showcaseScroll,
                      padding: contentPadding,
                      onOpenBrowse: _openBrowse,
                      onOpenAnime: _openAnime,
                    ),
                    search: _ShowcaseSearchPane(
                      columns: columns,
                      controller: _resultsScroll,
                      onRecent: _selectRecent,
                      padding: contentPadding,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShowcaseToolbar extends StatefulWidget {
  const _ShowcaseToolbar({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onOpenFilters,
    required this.isWide,
    required this.searching,
    required this.onCancel,
    required this.detailsRepository,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onOpenFilters;
  final bool isWide;
  final bool searching;
  final VoidCallback? onCancel;
  final AnimeDetailsRepository? detailsRepository;

  @override
  State<_ShowcaseToolbar> createState() => _ShowcaseToolbarState();
}

class _ShowcaseToolbarState extends State<_ShowcaseToolbar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _historyController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final CurvedAnimation _historyCurve = CurvedAnimation(
    parent: _historyController,
    curve: Curves.easeOutCubic,
  );
  bool _initialized = false;
  bool _hasHistory = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hasHistory = continueWatchingItems(
      context.watchWatchProgress(),
    ).isNotEmpty;
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (!_initialized || !animate) {
      _initialized = true;
      _hasHistory = hasHistory;
      _historyController.value = hasHistory ? 1 : 0;
      return;
    }
    if (hasHistory == _hasHistory) return;
    _hasHistory = hasHistory;
    if (hasHistory) {
      _historyController.forward();
    } else {
      _historyController.reverse();
    }
  }

  @override
  void dispose() {
    _historyCurve.dispose();
    _historyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final searchNarrowed = context.select<AnimeSearchBloc, bool>(
      (bloc) =>
          widget.searching &&
          (bloc.state.filters.hasAny ||
              bloc.state.sort != AnimeListSortOption.popularity),
    );
    final searchFilterCount = context.select<AnimeSearchBloc, int>(
      (bloc) => widget.searching ? bloc.state.filters.activeCount : 0,
    );
    final hostedInRail = DesktopRailScope.hasContinueWatching(context);
    return AnimatedBuilder(
      animation: _historyController,
      builder: (context, _) {
        final showHistory =
            !hostedInRail && (_hasHistory || !_historyController.isDismissed);
        final history = !showHistory
            ? null
            : DitherTransition.horizontalReveal(
                ActiveLayer(
                  active: _hasHistory,
                  child: ContinueWatchingButton(
                    repository: widget.detailsRepository,
                  ),
                ),
                _historyCurve.value,
                alignment: AlignmentDirectional.centerEnd,
              );
        return SearchToolbar(
          searchField: SearchField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            hintText: l10n.animeListSearchHint,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            onCancel: widget.onCancel,
          ),
          actionIcon: PixelGlyph.tune,
          actionLabel: l10n.animeListFilterSortButton,
          actionActive: searchNarrowed,
          actionCount: searchFilterCount,
          onAction: widget.onOpenFilters,
          isWide: widget.isWide,
          trailingAction: history,
        );
      },
    );
  }
}

class _ShowcaseLayers extends StatelessWidget {
  const _ShowcaseLayers({
    required this.results,
    required this.searching,
    required this.showcase,
    required this.search,
  });

  final Animation<double> results;
  final bool searching;
  final Widget showcase;
  final Widget search;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: results,
      builder: (context, _) {
        final open = (results.value * BayerMask.steps).round();
        final covered = open >= BayerMask.steps;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: covered,
              child: TickerMode(
                enabled: !covered,
                child: ActiveLayer(
                  active: !searching,
                  child: BayerMasked(
                    open: open,
                    inverse: true,
                    child: showcase,
                  ),
                ),
              ),
            ),
            if (open > 0)
              ActiveLayer(
                active: searching,
                child: BayerMasked(open: open, child: search),
              ),
          ],
        );
      },
    );
  }
}

class _ShowcaseBody extends StatelessWidget {
  const _ShowcaseBody({
    required this.controller,
    required this.padding,
    required this.onOpenBrowse,
    required this.onOpenAnime,
  });

  final ScrollController controller;
  final EdgeInsets padding;
  final ValueChanged<CatalogBrowsePreset> onOpenBrowse;
  final ValueChanged<AnimeListItem> onOpenAnime;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return BlocBuilder<CatalogShowcaseCubit, CatalogShowcaseState>(
      builder: (context, state) {
        final cubit = context.read<CatalogShowcaseCubit>();
        final Widget child;
        if (!state.isInitialLoading && state.hasError && !state.hasLoadedOnce) {
          child = Padding(
            key: const ValueKey('showcase_error'),
            padding: padding,
            child: RetryView(
              message: l10n.catalogShowcaseError,
              onRetry: cubit.refresh,
            ),
          );
        } else if (!state.isInitialLoading &&
            state.hasLoadedOnce &&
            state.shelves.isEmpty) {
          child = Padding(
            key: const ValueKey('showcase_empty'),
            padding: padding,
            child: MessageView(
              message: l10n.animeListEmpty,
              action: FilledButton(
                onPressed: () => onOpenBrowse(const CatalogBrowsePreset()),
                child: Text(l10n.catalogPresetAll),
              ),
            ),
          );
        } else if (!state.hasLoadedOnce) {
          child = CustomScrollView(
            key: const ValueKey('showcase_loading'),
            physics: const NeverScrollableScrollPhysics(),
            slivers: [
              SliverList.separated(
                itemCount: 3,
                separatorBuilder: (_, _) => const SizedBox(height: 36),
                itemBuilder: (_, index) => _ShelfSkeletonSection(
                  key: ValueKey('shelf_skeleton_$index'),
                  index: index,
                  padding: padding,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          );
        } else {
          child = Stack(
            key: const ValueKey('showcase_shelves'),
            children: [
              RefreshIndicator(
                onRefresh: cubit.refresh,
                child: CustomScrollView(
                  controller: controller,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverList.separated(
                      itemCount: state.shelves.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 36),
                      itemBuilder: (context, index) {
                        final shelf = state.shelves[index];
                        final isBusy =
                            (shelf.canShuffle && state.isShufflingDiscover) ||
                            (shelf.canSwitchAnchor &&
                                state.isSwitchingSimilarAnchor);
                        return _CatalogShelfSection(
                          key: ValueKey(shelf.id),
                          shelf: shelf,
                          padding: padding,
                          isActionBusy: isBusy,
                          onOpenBrowse: onOpenBrowse,
                          onOpenAnime: onOpenAnime,
                          onShuffle: shelf.canShuffle
                              ? cubit.shuffleDiscover
                              : null,
                          onSwitchAnchor: shelf.canSwitchAnchor
                              ? cubit.switchSimilarAnchor
                              : null,
                        );
                      },
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: padding.add(
                          const EdgeInsets.only(top: 32, bottom: 40),
                        ),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _AllCatalogFooterButton(
                            onPressed: () =>
                                onOpenBrowse(const CatalogBrowsePreset()),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (state.isRefreshing)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 2,
                  child: IgnorePointer(child: PixelNoise.surface()),
                ),
            ],
          );
        }
        return DitherSwitcher(expand: true, child: child);
      },
    );
  }
}

class _AllCatalogFooterButton extends StatelessWidget {
  const _AllCatalogFooterButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton(
      key: const Key('catalog_open_all'),
      onPressed: () {
        AppHaptics.selection();
        onPressed();
      },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        backgroundColor: scheme.surfaceContainerLow,
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: DetailLayout.ruleColor(scheme)),
        textStyle: const TextStyle(
          fontFamily: DetailLayout.sansFont,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              l10n.catalogPresetAll,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),
          PixelIcon(PixelGlyph.arrowRight, size: 12, color: scheme.onSurface),
        ],
      ),
    );
  }
}

class _CatalogShelfSection extends StatelessWidget {
  const _CatalogShelfSection({
    required this.shelf,
    required this.padding,
    required this.isActionBusy,
    required this.onOpenBrowse,
    required this.onOpenAnime,
    this.onShuffle,
    this.onSwitchAnchor,
    super.key,
  });

  final CatalogShelf shelf;
  final EdgeInsets padding;
  final bool isActionBusy;
  final ValueChanged<CatalogBrowsePreset> onOpenBrowse;
  final ValueChanged<AnimeListItem> onOpenAnime;
  final VoidCallback? onShuffle;
  final VoidCallback? onSwitchAnchor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = _shelfTitle(context, l10n, shelf);
    final subtitle = shelf.season != null
        ? seasonFilterLabel(l10n, shelf.season!)
        : null;
    final preset = shelf.browsePreset;
    final browsePreset = preset == null
        ? null
        : CatalogBrowsePreset(
            sort: preset.sort,
            filters: preset.filters,
            title: title,
          );
    final String? actionLabel;
    final Key? actionKey;
    final VoidCallback? onAction;
    if (onShuffle != null) {
      actionLabel = l10n.catalogShelfShuffle;
      actionKey = const Key('catalog_discover_shuffle');
      onAction = onShuffle;
    } else if (onSwitchAnchor != null) {
      actionLabel = l10n.catalogShelfAnother;
      actionKey = const Key('catalog_similar_switch');
      onAction = onSwitchAnchor;
    } else {
      actionLabel = null;
      actionKey = null;
      onAction = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: padding,
          child: _ShelfHeader(
            shelfId: shelf.id,
            title: title,
            subtitle: subtitle,
            similarTitleParts: shelf.id == CatalogShelfId.similarTo
                ? _splitSimilarShelfTitle(context, l10n, shelf)
                : null,
            actionLabel: actionLabel,
            actionKey: actionKey,
            isActionBusy: isActionBusy,
            skeletonizeTitle:
                shelf.id == CatalogShelfId.similarTo && isActionBusy,
            onTapTitle: browsePreset == null
                ? null
                : () => onOpenBrowse(browsePreset),
            onAction: onAction,
          ),
        ),
        const SizedBox(height: 12),
        HorizontalAnimeCarousel(
          items: shelf.items,
          padding: padding,
          loading: isActionBusy,
          showUserRateBadge: shelf.id != CatalogShelfId.fromPlanned,
          footerBuilder: shelf.friendRates.isEmpty
              ? null
              : (_, item) {
                  final friendRate = shelf.friendRates[item.anime.id];
                  if (friendRate == null) return null;
                  return _FriendCardFooter(
                    friendRate: friendRate,
                    totalEpisodes: item.anime.episodes,
                  );
                },
          onOpenAnime: onOpenAnime,
        ),
      ],
    );
  }
}

class _FriendCardFooter extends StatelessWidget {
  const _FriendCardFooter({
    required this.friendRate,
    required this.totalEpisodes,
  });

  final FriendRate friendRate;
  final int totalEpisodes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final rate = friendRate.rate;
    final isLive =
        rate.status == UserRateStatus.watching ||
        rate.status == UserRateStatus.rewatching;
    final details = [
      userRateStatusLabel(l10n, rate.status),
      ?userRateProgress(rate, totalEpisodes),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: DetailLayout.ruleColor(scheme).withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SquareAvatar(url: friendRate.friend.avatarUrl, size: 22),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (isLive) ...[
                        SizedBox.square(
                          dimension: 5,
                          child: ColoredBox(color: scheme.tertiary),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          friendRate.friend.nickname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontFamily: DetailLayout.sansFont,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      if (rate.score > 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          '${rate.score}/10',
                          semanticsLabel: l10n.userRateScore(rate.score),
                          style: DetailLayout.monoTelemetryStyle(
                            theme.textTheme.labelSmall,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  PixelSeparatedText.parts(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    sansStyle: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: DetailLayout.sansFont,
                      color: scheme.onSurfaceVariant,
                    ),
                    monoStyle: DetailLayout.monoTelemetryStyle(
                      theme.textTheme.labelSmall,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShelfHeader extends StatefulWidget {
  const _ShelfHeader({
    required this.title,
    required this.subtitle,
    required this.isActionBusy,
    this.shelfId,
    this.similarTitleParts,
    this.skeletonizeTitle = false,
    this.actionLabel,
    this.actionKey,
    this.onTapTitle,
    this.onAction,
  });

  final CatalogShelfId? shelfId;
  final String title;
  final String? subtitle;
  final ({String prefix, String anchor, String suffix})? similarTitleParts;
  final String? actionLabel;
  final Key? actionKey;
  final bool isActionBusy;
  final bool skeletonizeTitle;
  final VoidCallback? onTapTitle;
  final VoidCallback? onAction;

  @override
  State<_ShelfHeader> createState() => _ShelfHeaderState();
}

class _ShelfHeaderState extends State<_ShelfHeader> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleStyle = theme.textTheme.titleLarge?.copyWith(
      fontFamily: DetailLayout.sansFont,
      fontSize: 20,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.25,
      color: scheme.onSurface,
    );
    final subtitleStyle = DetailLayout.monoTelemetryStyle(
      theme.textTheme.labelMedium,
      color: scheme.onSurfaceVariant,
    );

    final Widget titleWidget;
    if (widget.similarTitleParts case final parts?) {
      titleWidget = MergeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (parts.prefix.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: Text(
                    parts.prefix,
                    style: titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              Flexible(
                child: AppSkeleton(
                  enabled: widget.skeletonizeTitle,
                  child: Text(
                    parts.anchor,
                    style: titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (parts.suffix.isNotEmpty)
                Text(parts.suffix, style: titleStyle, maxLines: 1),
            ],
          ),
        ),
      );
    } else {
      titleWidget = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: widget.title, style: titleStyle),
            if (widget.subtitle case final subtitle?) ...[
              const WidgetSpan(child: SizedBox(width: 10)),
              TextSpan(text: subtitle, style: subtitleStyle),
            ],
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final heading = InkWell(
      key: widget.shelfId == null
          ? null
          : ValueKey('catalog_shelf_header_${widget.shelfId!.name}'),
      onTap: widget.onTapTitle,
      onHover: (hovered) {
        if (_hovered != hovered) setState(() => _hovered = hovered);
      },
      mouseCursor: widget.onTapTitle != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      borderRadius: BorderRadius.circular(2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(child: titleWidget),
              if (widget.onTapTitle != null) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: AnimatedSlide(
                    offset: _hovered ? const Offset(0.18, 0) : Offset.zero,
                    duration: motionDuration(
                      context,
                      const Duration(milliseconds: 140),
                    ),
                    curve: Curves.easeOutCubic,
                    child: PixelIcon(
                      PixelGlyph.arrowRight,
                      size: 13,
                      color: _hovered
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (widget.onAction == null || widget.actionLabel == null) {
      return Align(alignment: AlignmentDirectional.centerStart, child: heading);
    }

    final actionButton = _ShelfActionButton(
      key: widget.actionKey,
      label: widget.actionLabel!,
      busy: widget.isActionBusy,
      onPressed: () {
        AppHaptics.selection();
        widget.onAction!();
      },
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: heading,
          ),
        ),
        const SizedBox(width: 8),
        actionButton,
      ],
    );
  }
}

class _ShelfActionButton extends StatefulWidget {
  const _ShelfActionButton({
    required this.label,
    required this.busy,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  State<_ShelfActionButton> createState() => _ShelfActionButtonState();
}

class _ShelfActionButtonState extends State<_ShelfActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = _hovered && !widget.busy
        ? scheme.onSurface
        : scheme.onSurfaceVariant;

    return TextButton(
      onPressed: widget.busy ? null : widget.onPressed,
      onHover: (hovered) {
        if (_hovered != hovered) setState(() => _hovered = hovered);
      },
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: foreground,
        textStyle: const TextStyle(
          fontFamily: DetailLayout.sansFont,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PixelIcon(PixelGlyph.refresh, size: 13, color: foreground),
          const SizedBox(width: 7),
          Flexible(child: BusyButtonChild(widget.label, busy: widget.busy)),
        ],
      ),
    );
  }
}

class _ShelfSkeletonSection extends StatelessWidget {
  const _ShelfSkeletonSection({
    required this.index,
    required this.padding,
    super.key,
  });

  static const _standInTitles = [
    'From your planned',
    'This season',
    'Random picks',
  ];

  final int index;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: padding,
          child: AppSkeleton(
            enabled: true,
            child: _ShelfHeader(
              title: _standInTitles[index % _standInTitles.length],
              subtitle: null,
              isActionBusy: false,
            ),
          ),
        ),
        const SizedBox(height: 12),
        HorizontalAnimeCarousel(
          items: const [],
          padding: padding,
          loading: true,
          onOpenAnime: (_) {},
        ),
      ],
    );
  }
}

class _ShowcaseSearchPane extends StatelessWidget {
  const _ShowcaseSearchPane({
    required this.columns,
    required this.controller,
    required this.onRecent,
    required this.padding,
  });

  final int columns;
  final ScrollController controller;
  final ValueChanged<String> onRecent;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BlocBuilder<AnimeSearchBloc, AnimeListState>(
          buildWhen: (before, after) => before.filters != after.filters,
          builder: (context, state) => AnimeListFilterChips(
            filters: state.filters,
            padding: padding.add(const EdgeInsets.only(bottom: 16)),
            onChanged: (filters) => context.read<AnimeSearchBloc>().add(
              AnimeListCriteriaApplied(filters: filters),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: padding,
            child: BlocBuilder<AnimeSearchBloc, AnimeListState>(
              builder: (context, state) {
                return DitherSwitcher(
                  expand: true,
                  child: state.query.isEmpty
                      ? RecentSearches(
                          key: const ValueKey('recent'),
                          onSelected: onRecent,
                        )
                      : _ShowcaseSearchResults(
                          key: const ValueKey('results'),
                          state: state,
                          columns: columns,
                          controller: controller,
                        ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ShowcaseSearchResults extends StatelessWidget {
  const _ShowcaseSearchResults({
    required this.state,
    required this.columns,
    required this.controller,
    super.key,
  });

  final AnimeListState state;
  final int columns;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<AnimeSearchBloc>();
    final l10n = AppLocalizations.of(context);
    final Widget child;
    if (!state.isInitialLoading &&
        state.errorType == AnimeListErrorType.initial &&
        !state.hasLoadedOnce) {
      child = RetryView(
        key: const ValueKey('search_failure'),
        message: l10n.animeListLoadError,
        onRetry: () => bloc.add(const AnimeListInitialRetryRequested()),
      );
    } else if (!state.isInitialLoading &&
        state.hasLoadedOnce &&
        state.items.isEmpty) {
      child = MessageView(
        key: ValueKey('search_empty_${state.filters.hasAny}'),
        message: l10n.animeListSearchEmpty,
        icon: PixelIcon(
          PixelGlyph.search,
          size: 42,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        action: state.filters.hasAny
            ? FilledButton(
                onPressed: () => bloc.add(
                  const AnimeListCriteriaApplied(filters: AnimeListFilters()),
                ),
                child: Text(l10n.animeListResetFilters),
              )
            : null,
      );
    } else {
      child = AnimeGrid(
        key: const ValueKey('search_grid'),
        bloc: bloc,
        state: state,
        columns: columns,
        controller: controller,
        onOpenAnime: () =>
            context.read<SearchHistoryCubit?>()?.record(state.query),
      );
    }
    return DitherSwitcher(
      expand: true,
      duration: const Duration(milliseconds: 240),
      child: child,
    );
  }
}

String _shelfTitle(
  BuildContext context,
  AppLocalizations l10n,
  CatalogShelf shelf,
) => switch (shelf.id) {
  CatalogShelfId.fromPlanned => l10n.catalogShelfFromPlanned,
  CatalogShelfId.thisSeason => l10n.catalogShelfThisSeason,
  CatalogShelfId.lastSeason => l10n.catalogShelfLastSeason,
  CatalogShelfId.friends => l10n.catalogShelfFriends,
  CatalogShelfId.similarTo =>
    shelf.anchor != null
        ? l10n.catalogShelfSimilarTo(
            watchAnimeTitleLabels(context, shelf.anchor!.titles).primary,
          )
        : l10n.animeDetailsSimilarTitle,
  CatalogShelfId.discover => l10n.catalogShelfDiscover,
  CatalogShelfId.upcoming => l10n.catalogShelfUpcoming,
};

const _similarTitleSlot = '\uE000';

/// Splits the localized `"Similar to “{title}”"` heading into its static prefix
/// (`"Similar to "` / `"Похожее на "`) and the quoted anime name so only the
/// anime name enters [AppSkeleton] while switching anchors.
({String prefix, String anchor, String suffix})? _splitSimilarShelfTitle(
  BuildContext context,
  AppLocalizations l10n,
  CatalogShelf shelf,
) {
  final anchor = shelf.anchor;
  if (anchor == null) return null;
  final anchorName = watchAnimeTitleLabels(context, anchor.titles).primary;
  final template = l10n.catalogShelfSimilarTo(_similarTitleSlot);
  final slotIndex = template.indexOf(_similarTitleSlot);
  if (slotIndex < 0) return null;

  var prefix = template.substring(0, slotIndex);
  var suffix = template.substring(slotIndex + _similarTitleSlot.length);
  var quotedAnchor = anchorName;

  if ((prefix.endsWith('«') && suffix.startsWith('»')) ||
      (prefix.endsWith('“') && suffix.startsWith('”'))) {
    quotedAnchor = '${prefix[prefix.length - 1]}$anchorName${suffix[0]}';
    prefix = prefix.substring(0, prefix.length - 1);
    suffix = suffix.substring(1);
  }

  return (prefix: prefix, anchor: quotedAnchor, suffix: suffix);
}
