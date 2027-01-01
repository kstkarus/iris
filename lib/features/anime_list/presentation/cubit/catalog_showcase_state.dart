import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/shared/utils/equality.dart';

class CatalogShowcaseState {
  const CatalogShowcaseState({
    this.shelves = const [],
    this.isInitialLoading = false,
    this.isRefreshing = false,
    this.isShufflingDiscover = false,
    this.hasLoadedOnce = false,
    this.hasError = false,
    this.accountId,
  });

  final List<CatalogShelf> shelves;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isShufflingDiscover;
  final bool hasLoadedOnce;
  final bool hasError;
  final String? accountId;

  bool get signedIn => accountId != null;

  CatalogShowcaseState copyWith({
    List<CatalogShelf>? shelves,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isShufflingDiscover,
    bool? hasLoadedOnce,
    bool? hasError,
    String? accountId,
    bool clearAccountId = false,
  }) => CatalogShowcaseState(
    shelves: shelves ?? this.shelves,
    isInitialLoading: isInitialLoading ?? this.isInitialLoading,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    isShufflingDiscover: isShufflingDiscover ?? this.isShufflingDiscover,
    hasLoadedOnce: hasLoadedOnce ?? this.hasLoadedOnce,
    hasError: hasError ?? this.hasError,
    accountId: clearAccountId ? null : (accountId ?? this.accountId),
  );

  @override
  bool operator ==(Object other) =>
      other is CatalogShowcaseState &&
      sameList(other.shelves, shelves) &&
      other.isInitialLoading == isInitialLoading &&
      other.isRefreshing == isRefreshing &&
      other.isShufflingDiscover == isShufflingDiscover &&
      other.hasLoadedOnce == hasLoadedOnce &&
      other.hasError == hasError &&
      other.accountId == accountId;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(shelves),
    isInitialLoading,
    isRefreshing,
    isShufflingDiscover,
    hasLoadedOnce,
    hasError,
    accountId,
  );
}
