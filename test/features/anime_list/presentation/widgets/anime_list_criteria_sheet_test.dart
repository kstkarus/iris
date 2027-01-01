import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/data/repositories/mock_anime_genres_repository.dart';
import 'package:iris/features/anime_list/domain/entities/anime_genre.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/features/anime_list/domain/repositories/anime_genres_repository.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_bloc.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_event.dart';
import 'package:iris/features/anime_list/presentation/cubit/anime_genres_cubit.dart';
import 'package:iris/features/anime_list/presentation/cubit/anime_list_preview_cubit.dart';
import 'package:iris/features/anime_list/presentation/widgets/anime_list_criteria_sheet.dart';

import '../../../../helpers/test_app.dart';
import '../../../../helpers/test_window.dart';
import '../../anime_list_test_doubles.dart';

void main() {
  late RecordingAnimeListRepository repository;
  late AnimeListBloc bloc;
  late AnimeGenresCubit genres;

  setUp(() {
    repository = RecordingAnimeListRepository();
    bloc = AnimeListBloc(repository: repository);
    genres = AnimeGenresCubit(repository: const MockAnimeGenresRepository());
  });

  tearDown(() async {
    await bloc.close();
    await genres.close();
  });

  Future<void> openSheet(
    WidgetTester tester, {
    required bool signedIn,
    AnimeListPreviewCubit? preview,
    String? search,
  }) async {
    setTestWindowSize(tester, const Size(1200, 2400));
    bloc
      ..add(AnimeListAccountChanged(signedIn: signedIn, reload: false))
      ..add(const AnimeListStarted());
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: bloc),
            BlocProvider.value(value: genres),
            if (preview != null) BlocProvider.value(value: preview),
          ],
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showAnimeListCriteriaSheet(context, search: search),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('signed out, the user list is not offered', (tester) async {
    await openSheet(tester, signedIn: false);

    expect(find.text('NOT COMPLETED'), findsNothing);
    expect(find.text('Not completed'), findsNothing);
  });

  testWidgets('applies the list, genre, season, rating and length', (
    tester,
  ) async {
    await openSheet(tester, signedIn: true);

    await tester.tap(find.text('Watching'));
    await tester.tap(find.text('Not completed'));
    await tester.tap(find.text('Fantasy'));
    await tester.tap(find.text('Military'));
    await tester.tap(find.text('2010s'));
    await tester.tap(find.text('PG-13'));
    await tester.tap(find.text('Over 30 min'));
    await tester.tap(find.text('Show results'));
    await tester.pumpAndSettle();

    final filters = repository.queries.last.filters;
    expect(filters.myList, {UserRateStatus.watching});
    expect(filters.hideCompleted, isTrue);
    expect(filters.genres.map((genre) => genre.name), {'Fantasy', 'Military'});
    expect(filters.seasons.single, const SeasonFilter.decade(2010));
    expect(filters.ratings, {AnimeRatingFilter.pg13});
    expect(filters.durations, {AnimeDurationFilter.long});
  });
  testWidgets('preview uses the field query before search debounce completes', (
    tester,
  ) async {
    final preview = AnimeListPreviewCubit(repository: repository);
    addTearDown(preview.close);
    await openSheet(
      tester,
      signedIn: false,
      preview: preview,
      search: 'pending query',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(repository.queries.last.search, 'pending query');
    expect(repository.queries.last.limit, 50);
    expect(find.text('Show'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets(
    'genres fold after ten, selected tags stay, audience is separate',
    (tester) async {
      await genres.close();
      genres = AnimeGenresCubit(repository: _ManyGenres());
      await openSheet(tester, signedIn: false);
      expect(find.text('Audience'), findsOneWidget);
      expect(find.text('Shounen'), findsOneWidget);
      expect(find.text('Genre 9'), findsOneWidget);
      expect(find.text('Genre 10'), findsNothing);
      await tester.tap(find.text('More (4)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Genre 13'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(find.text('Genre 13'), findsOneWidget);
      expect(find.text('Genre 10'), findsNothing);
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();
      expect(bloc.state.filters.genres.single.name, 'Genre 13');
    },
  );

  testWidgets('selected tags retain a usable touch target', (tester) async {
    await openSheet(tester, signedIn: false);
    final tag = find.widgetWithText(OutlinedButton, 'TV');
    await tester.tap(tag);
    await tester.pumpAndSettle();
    expect(tester.getSize(tag).height, greaterThanOrEqualTo(44));
  });

  testWidgets('dismissing a draft leaves the catalog criteria untouched', (
    tester,
  ) async {
    await openSheet(tester, signedIn: false);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('catalog_sort_choice')),
        matching: find.text('Score'),
      ),
    );
    await tester.tap(find.text('Movie'));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(bloc.state.sort, AnimeListSortOption.popularity);
    expect(bloc.state.filters.hasAny, isFalse);
  });

  testWidgets('filter tags animate selection and honor disableAnimations', (
    tester,
  ) async {
    await openSheet(tester, signedIn: false);
    final tag = find.widgetWithText(OutlinedButton, 'TV');
    final initialBg = tester
        .widget<OutlinedButton>(tag)
        .style!
        .backgroundColor!
        .resolve({});

    await tester.tap(tag);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final midBg = tester
        .widget<OutlinedButton>(tag)
        .style!
        .backgroundColor!
        .resolve({});

    await tester.pumpAndSettle();
    final endBg = tester
        .widget<OutlinedButton>(tag)
        .style!
        .backgroundColor!
        .resolve({});

    expect(midBg, isNot(equals(initialBg)));
    expect(midBg, isNot(equals(endBg)));

    // Reduced motion jumps straight to the settled color.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: bloc),
            BlocProvider.value(value: genres),
          ],
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAnimeListCriteriaSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(tag);
    await tester.pump();
    final immediateBg = tester
        .widget<OutlinedButton>(tag)
        .style!
        .backgroundColor!
        .resolve({});
    expect(immediateBg, equals(endBg));
  });
}

class _ManyGenres implements AnimeGenresRepository {
  @override
  Future<List<AnimeGenre>> genres() async => [
    for (var i = 0; i < 14; i++)
      AnimeGenre(
        id: '$i',
        name: 'Genre $i',
        russian: '',
        kind: AnimeGenreKind.genre,
      ),
    const AnimeGenre(
      id: '99',
      name: 'Shounen',
      russian: '',
      kind: AnimeGenreKind.demographic,
    ),
  ];
}
