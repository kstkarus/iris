import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/features/anime_details/domain/entities/similar_anime.dart';
import 'package:iris/features/anime_details/domain/repositories/similar_anime_repository.dart';
import 'package:iris/shared/utils/equality.dart';

sealed class SimilarAnimeState {
  const SimilarAnimeState();
}

final class SimilarAnimeLoading extends SimilarAnimeState {
  const SimilarAnimeLoading();
}

final class SimilarAnimeLoaded extends SimilarAnimeState {
  const SimilarAnimeLoaded(this.items);

  final List<SimilarAnime> items;

  @override
  bool operator ==(Object other) =>
      other is SimilarAnimeLoaded && sameList(other.items, items);

  @override
  int get hashCode => Object.hashAll(items);
}

final class SimilarAnimeUnavailable extends SimilarAnimeState {
  const SimilarAnimeUnavailable();
}

class SimilarAnimeCubit extends Cubit<SimilarAnimeState> {
  SimilarAnimeCubit({
    required this.animeId,
    required SimilarAnimeRepository repository,
  }) : _repository = repository,
       super(const SimilarAnimeLoading());

  final String animeId;
  final SimilarAnimeRepository _repository;
  int _requestId = 0;

  Future<void> load() async {
    final requestId = ++_requestId;
    if (animeId.trim().isEmpty) {
      emit(const SimilarAnimeUnavailable());
      return;
    }
    try {
      final items = await _repository.fetchSimilar(animeId);
      if (isClosed || requestId != _requestId) return;
      emit(
        items.isEmpty
            ? const SimilarAnimeUnavailable()
            : SimilarAnimeLoaded(items),
      );
    } catch (_) {
      if (isClosed || requestId != _requestId) return;
      emit(const SimilarAnimeUnavailable());
    }
  }
}
