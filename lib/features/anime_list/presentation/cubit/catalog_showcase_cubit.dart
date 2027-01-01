import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/domain/repositories/catalog_showcase_repository.dart';
import 'package:iris/features/anime_list/presentation/cubit/catalog_showcase_state.dart';

class CatalogShowcaseCubit extends Cubit<CatalogShowcaseState> {
  CatalogShowcaseCubit({
    required CatalogShowcaseRepository repository,
    Stream<UserRateChange>? rateChanges,
    DateTime Function()? clock,
  }) : _repository = repository,
       _clock = clock ?? DateTime.now,
       super(const CatalogShowcaseState()) {
    _rateChanges = rateChanges?.listen((change) {
      if (change is UserRateMutation) _onRateChanged(change);
    });
  }

  static const _maxAnchorAttempts = 3;
  static const _minFreshSimilarBeforeBackfill = 3;

  final CatalogShowcaseRepository _repository;
  final DateTime Function() _clock;
  late final StreamSubscription<UserRateChange>? _rateChanges;
  int _requestId = 0;
  int _shuffleRequestId = 0;
  int _plannedRequestId = 0;
  int _similarSwitchRequestId = 0;
  bool _waitingForAuth = false;
  bool _hasStartedFetch = false;
  List<CatalogShelfAnchor> _similarAnchors = const [];
  final Set<String> _usedAnchorIds = <String>{};
  CatalogShelfAnchor? _currentAnchor;

  /// Keeps the showcase aligned with [AuthCubit]: while a previous session is
  /// still restoring, holds the loading skeleton without firing a guest
  /// request; once auth settles (signed in or out), fetches once; subsequent
  /// sign-ins, sign-outs, or account switches clear and reload.
  void syncAuth({required bool restoring, required String? accountId}) {
    if (restoring) {
      _waitingForAuth = true;
      if (!state.hasLoadedOnce && !state.isInitialLoading) {
        emit(state.copyWith(isInitialLoading: true, hasError: false));
      }
      return;
    }

    final wasWaiting = _waitingForAuth;
    _waitingForAuth = false;
    final accountChanged = accountId != state.accountId;

    if (accountChanged) {
      emit(
        state.copyWith(accountId: accountId, clearAccountId: accountId == null),
      );
    }

    if (!_hasStartedFetch || wasWaiting || accountChanged) {
      unawaited(_fetch(clearExisting: true));
    }
  }

  void accountChanged({required bool signedIn, bool reload = true}) {
    final nextAccountId = signedIn ? (state.accountId ?? 'signed_in') : null;
    if (nextAccountId == state.accountId) return;
    emit(
      state.copyWith(
        accountId: nextAccountId,
        clearAccountId: nextAccountId == null,
      ),
    );
    if (!reload || (!_hasStartedFetch && !state.hasLoadedOnce)) return;
    unawaited(_fetch(clearExisting: true));
  }

  Future<void> load() async {
    if (_waitingForAuth || state.hasLoadedOnce || _hasStartedFetch) return;
    await _fetch(clearExisting: true);
  }

  Future<void> refresh() async {
    if (_waitingForAuth || state.isInitialLoading || state.isRefreshing) return;
    await _fetch(clearExisting: !state.hasLoadedOnce);
  }

  Future<void> shuffleDiscover() async {
    if (!state.hasLoadedOnce || state.isShufflingDiscover) return;
    final currentDiscover = state.shelves
        .where((shelf) => shelf.id == CatalogShelfId.discover)
        .firstOrNull;
    if (currentDiscover == null) return;

    final previousDiscoverIds = {
      for (final item in currentDiscover.items) item.anime.id,
    };
    final shuffleId = ++_shuffleRequestId;
    final loadId = _requestId;
    emit(state.copyWith(isShufflingDiscover: true));
    try {
      final candidates = await _repository.fetchDiscoverShelf(
        signedIn: state.signedIn,
      );
      if (isClosed || shuffleId != _shuffleRequestId || loadId != _requestId) {
        return;
      }
      final otherIds = <String>{
        for (final shelf in state.shelves)
          if (shelf.id != CatalogShelfId.discover)
            for (final item in shelf.items) item.anime.id,
      };
      // Prefer titles not shown in the previous Random picks batch; only
      // backfill from previous picks if fewer than a full shelf are fresh.
      final freshFirst = <AnimeListItem>[
        for (final item in candidates)
          if (!previousDiscoverIds.contains(item.anime.id)) item,
        for (final item in candidates)
          if (previousDiscoverIds.contains(item.anime.id)) item,
      ];
      final nextItems = deduplicateShelfItems(freshFirst, excludeIds: otherIds);
      if (nextItems.isEmpty) {
        emit(state.copyWith(isShufflingDiscover: false));
        return;
      }
      final nextShelves = [
        for (final shelf in state.shelves)
          if (shelf.id == CatalogShelfId.discover)
            shelf.copyWith(items: nextItems)
          else
            shelf,
      ];
      emit(state.copyWith(shelves: nextShelves, isShufflingDiscover: false));
    } catch (_) {
      if (isClosed || shuffleId != _shuffleRequestId || loadId != _requestId) {
        return;
      }
      emit(state.copyWith(isShufflingDiscover: false));
    }
  }

  /// Switches the "Similar to ..." shelf to another anchor from the user's
  /// completed pool without reloading the rest of the showcase.
  Future<void> switchSimilarAnchor() async {
    final accountId = state.accountId;
    if (!state.hasLoadedOnce ||
        accountId == null ||
        state.isSwitchingSimilarAnchor ||
        _similarAnchors.length <= 1) {
      return;
    }

    final switchId = ++_similarSwitchRequestId;
    final loadId = _requestId;
    emit(state.copyWith(isSwitchingSimilarAnchor: true));

    var candidates = [
      for (final anchor in _similarAnchors)
        if (!_usedAnchorIds.contains(anchor.id)) anchor,
    ];
    if (candidates.isEmpty) {
      _usedAnchorIds
        ..clear()
        ..addAll([?_currentAnchor?.id]);
      candidates = [
        for (final anchor in _similarAnchors)
          if (anchor.id != _currentAnchor?.id) anchor,
      ];
    }

    final exhaustedEmpty = <String>{};
    for (final anchor in candidates.take(_maxAnchorAttempts)) {
      _usedAnchorIds.add(anchor.id);
      try {
        final raw = await _repository.fetchSimilarForAnchor(
          anchorId: anchor.id,
        );
        if (isClosed ||
            switchId != _similarSwitchRequestId ||
            loadId != _requestId ||
            state.accountId != accountId) {
          return;
        }
        final items = _dedupSimilarItems(raw);
        if (items.isEmpty) {
          exhaustedEmpty.add(anchor.id);
          continue;
        }
        if (exhaustedEmpty.isNotEmpty) {
          _similarAnchors = [
            for (final a in _similarAnchors)
              if (!exhaustedEmpty.contains(a.id)) a,
          ];
        }
        _currentAnchor = anchor;
        final shelf = CatalogShelf(
          id: CatalogShelfId.similarTo,
          items: items,
          anchor: anchor,
          canSwitchAnchor: _similarAnchors.length > 1,
        );
        emit(
          state.copyWith(
            shelves: upsertShowcaseShelf(state.shelves, shelf),
            isSwitchingSimilarAnchor: false,
          ),
        );
        return;
      } catch (_) {
        if (isClosed ||
            switchId != _similarSwitchRequestId ||
            loadId != _requestId ||
            state.accountId != accountId) {
          return;
        }
      }
    }

    if (!isClosed &&
        switchId == _similarSwitchRequestId &&
        loadId == _requestId &&
        state.accountId == accountId) {
      if (exhaustedEmpty.isNotEmpty) {
        _similarAnchors = [
          for (final a in _similarAnchors)
            if (!exhaustedEmpty.contains(a.id)) a,
        ];
      }
      final nextShelves = _similarAnchors.length <= 1
          ? [
              for (final shelf in state.shelves)
                if (shelf.id == CatalogShelfId.similarTo)
                  shelf.copyWith(canSwitchAnchor: false)
                else
                  shelf,
            ]
          : state.shelves;
      emit(
        state.copyWith(shelves: nextShelves, isSwitchingSimilarAnchor: false),
      );
    }
  }

  Future<void> _fetch({required bool clearExisting}) async {
    final requestId = ++_requestId;
    _shuffleRequestId++;
    _plannedRequestId++;
    _similarSwitchRequestId++;
    _hasStartedFetch = true;
    final accountId = state.accountId;
    final signedIn = accountId != null;

    if (clearExisting) {
      _similarAnchors = const [];
      _usedAnchorIds.clear();
      _currentAnchor = null;
    }

    emit(
      state.copyWith(
        shelves: clearExisting ? const [] : state.shelves,
        hasLoadedOnce: clearExisting ? false : state.hasLoadedOnce,
        isInitialLoading: clearExisting,
        isRefreshing: !clearExisting,
        isShufflingDiscover: false,
        isSwitchingSimilarAnchor: false,
        hasError: false,
      ),
    );

    try {
      final showcase = await _repository.fetchShowcase(
        signedIn: signedIn,
        now: _clock(),
      );
      if (isClosed || requestId != _requestId) return;

      var nextShelves = showcase.shelves;
      // On an in-place refresh for the same signed-in account, keep existing
      // social/personalized shelves on screen until their lazy refresh lands
      // so the page doesn't collapse and re-expand.
      if (!clearExisting && signedIn) {
        for (final existing in state.shelves) {
          if (existing.id == CatalogShelfId.friends ||
              existing.id == CatalogShelfId.similarTo) {
            nextShelves = upsertShowcaseShelf(nextShelves, existing);
          }
        }
      }

      emit(
        state.copyWith(
          shelves: nextShelves,
          isInitialLoading: false,
          isRefreshing: false,
          hasLoadedOnce: true,
          hasError: false,
        ),
      );

      if (accountId != null) {
        _loadPersonalizedShelves(requestId: requestId, accountId: accountId);
      }
    } catch (_) {
      if (isClosed || requestId != _requestId) return;
      emit(
        state.copyWith(
          isInitialLoading: false,
          isRefreshing: false,
          hasError: !state.hasLoadedOnce,
        ),
      );
    }
  }

  void _loadPersonalizedShelves({
    required int requestId,
    required String accountId,
  }) {
    unawaited(_loadFriendsShelf(requestId: requestId, accountId: accountId));
    unawaited(_loadSimilarShelf(requestId: requestId, accountId: accountId));
  }

  Future<void> _loadFriendsShelf({
    required int requestId,
    required String accountId,
  }) async {
    try {
      final shelf = await _repository.fetchFriendsShelf(userId: accountId);
      if (isClosed || requestId != _requestId || state.accountId != accountId) {
        return;
      }
      if (shelf != null && shelf.items.isNotEmpty) {
        emit(
          state.copyWith(shelves: upsertShowcaseShelf(state.shelves, shelf)),
        );
      } else {
        _removeShelf(CatalogShelfId.friends);
      }
    } catch (_) {
      // Quietly omit or keep existing shelves when friends fail to load.
    }
  }

  Future<void> _loadSimilarShelf({
    required int requestId,
    required String accountId,
  }) async {
    try {
      final anchors = await _repository.fetchSimilarAnchors(userId: accountId);
      if (isClosed || requestId != _requestId || state.accountId != accountId) {
        return;
      }
      _similarAnchors = anchors;
      _usedAnchorIds.clear();
      _currentAnchor = null;
      if (anchors.isEmpty) {
        _removeShelf(CatalogShelfId.similarTo);
        return;
      }

      final exhaustedEmpty = <String>{};
      for (final anchor in anchors.take(_maxAnchorAttempts)) {
        _usedAnchorIds.add(anchor.id);
        try {
          final raw = await _repository.fetchSimilarForAnchor(
            anchorId: anchor.id,
          );
          if (isClosed ||
              requestId != _requestId ||
              state.accountId != accountId) {
            return;
          }
          final items = _dedupSimilarItems(raw);
          if (items.isEmpty) {
            exhaustedEmpty.add(anchor.id);
            continue;
          }
          if (exhaustedEmpty.isNotEmpty) {
            _similarAnchors = [
              for (final a in _similarAnchors)
                if (!exhaustedEmpty.contains(a.id)) a,
            ];
          }
          _currentAnchor = anchor;
          final shelf = CatalogShelf(
            id: CatalogShelfId.similarTo,
            items: items,
            anchor: anchor,
            canSwitchAnchor: _similarAnchors.length > 1,
          );
          emit(
            state.copyWith(shelves: upsertShowcaseShelf(state.shelves, shelf)),
          );
          return;
        } catch (_) {
          if (isClosed ||
              requestId != _requestId ||
              state.accountId != accountId) {
            return;
          }
        }
      }
      _removeShelf(CatalogShelfId.similarTo);
    } catch (_) {
      // Quietly omit or keep existing shelves when recommendations fail.
    }
  }

  List<AnimeListItem> _dedupSimilarItems(List<AnimeListItem> candidates) {
    final otherIds = <String>{
      for (final shelf in state.shelves)
        if (shelf.id != CatalogShelfId.similarTo &&
            shelf.id != CatalogShelfId.friends)
          for (final item in shelf.items) item.anime.id,
    };
    final fresh = deduplicateShelfItems(candidates, excludeIds: otherIds);
    if (fresh.length >= _minFreshSimilarBeforeBackfill) return fresh;
    // Backfill from the anchor's remaining unlisted matches when overlap with
    // upper shelves would otherwise leave a sparse shelf.
    return deduplicateShelfItems([
      ...fresh,
      ...candidates,
    ], excludeIds: const {});
  }

  void _removeShelf(CatalogShelfId id) {
    final kept = [
      for (final shelf in state.shelves)
        if (shelf.id != id) shelf,
    ];
    if (kept.length != state.shelves.length) {
      emit(state.copyWith(shelves: kept));
    }
  }

  /// Reflects confirmed Shikimori list edits without reloading the entire
  /// showcase or resetting Random picks: removals happen immediately in memory,
  /// and additions into Planned refresh only the From Planned shelf.
  void _onRateChanged(UserRateMutation change) {
    if (!state.signedIn || !state.hasLoadedOnce) return;
    final nextStatus = change.rate?.status;
    final leftPlanned =
        change.previousStatus == UserRateStatus.planned &&
        nextStatus != UserRateStatus.planned;
    final enteredPlanned =
        change.previousStatus != UserRateStatus.planned &&
        nextStatus == UserRateStatus.planned;
    final addedToList = change.previousStatus == null && nextStatus != null;
    if (!leftPlanned && !enteredPlanned && !addedToList) return;

    var changed = false;
    final updated = <CatalogShelf>[];
    for (final shelf in state.shelves) {
      if (leftPlanned && shelf.id == CatalogShelfId.fromPlanned) {
        final kept = [
          for (final item in shelf.items)
            if (item.anime.id != change.animeId) item,
        ];
        if (kept.length != shelf.items.length) {
          changed = true;
          if (kept.isNotEmpty) updated.add(shelf.copyWith(items: kept));
          continue;
        }
      } else if (addedToList &&
          (shelf.id == CatalogShelfId.discover ||
              shelf.id == CatalogShelfId.similarTo)) {
        final kept = [
          for (final item in shelf.items)
            if (item.anime.id != change.animeId) item,
        ];
        if (kept.length != shelf.items.length) {
          changed = true;
          if (kept.isNotEmpty) updated.add(shelf.copyWith(items: kept));
          continue;
        }
      }
      updated.add(shelf);
    }
    if (changed) emit(state.copyWith(shelves: updated));
    if (enteredPlanned) unawaited(_refreshPlannedShelf());
  }

  Future<void> _refreshPlannedShelf() async {
    final plannedId = ++_plannedRequestId;
    final loadId = _requestId;
    try {
      final raw = await _repository.fetchPlannedShelf();
      if (isClosed ||
          !state.signedIn ||
          plannedId != _plannedRequestId ||
          loadId != _requestId) {
        return;
      }
      final watchable = deduplicateShelfItems(
        raw.where((item) => isWatchableAnime(item.anime)),
        excludeIds: const {},
      );
      final others = [
        for (final shelf in state.shelves)
          if (shelf.id != CatalogShelfId.fromPlanned) shelf,
      ];
      final nextShelves = <CatalogShelf>[
        if (watchable.isNotEmpty)
          CatalogShelf(
            id: CatalogShelfId.fromPlanned,
            items: watchable,
            browsePreset: const CatalogBrowsePreset(
              sort: AnimeListSortOption.airedOn,
              filters: AnimeListFilters(
                myList: {UserRateStatus.planned},
                statuses: {
                  AnimeStatusFilter.ongoing,
                  AnimeStatusFilter.released,
                },
              ),
            ),
          ),
        ...others,
      ];
      emit(state.copyWith(shelves: nextShelves));
    } catch (_) {
      // Quietly keep existing shelves on a background shelf refresh failure.
    }
  }

  @override
  Future<void> close() async {
    await _rateChanges?.cancel();
    return super.close();
  }
}
