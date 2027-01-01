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

  final CatalogShowcaseRepository _repository;
  final DateTime Function() _clock;
  late final StreamSubscription<UserRateChange>? _rateChanges;
  int _requestId = 0;
  int _shuffleRequestId = 0;
  int _plannedRequestId = 0;
  bool _waitingForAuth = false;
  bool _hasStartedFetch = false;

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

  Future<void> _fetch({required bool clearExisting}) async {
    final requestId = ++_requestId;
    _shuffleRequestId++;
    _plannedRequestId++;
    _hasStartedFetch = true;
    final signedIn = state.signedIn;

    emit(
      state.copyWith(
        shelves: clearExisting ? const [] : state.shelves,
        hasLoadedOnce: clearExisting ? false : state.hasLoadedOnce,
        isInitialLoading: clearExisting,
        isRefreshing: !clearExisting,
        isShufflingDiscover: false,
        hasError: false,
      ),
    );

    try {
      final showcase = await _repository.fetchShowcase(
        signedIn: signedIn,
        now: _clock(),
      );
      if (isClosed || requestId != _requestId) return;
      emit(
        state.copyWith(
          shelves: showcase.shelves,
          isInitialLoading: false,
          isRefreshing: false,
          hasLoadedOnce: true,
          hasError: false,
        ),
      );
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
      } else if (addedToList && shelf.id == CatalogShelfId.discover) {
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
