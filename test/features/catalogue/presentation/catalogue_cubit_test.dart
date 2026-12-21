import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/catalogue/domain/entities/catalogue_snapshot.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:booking_app/features/catalogue/domain/usecases/get_bookable_services.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetBookableServices extends Mock implements GetBookableServices {}

const _wash = Service(
  id: 'svc-1',
  name: 'Wash',
  duration: Duration(minutes: 30),
  priceCents: 1900,
);

const _valet = Service(
  id: 'svc-2',
  name: 'Valet',
  duration: Duration(minutes: 120),
  priceCents: 8900,
);

void main() {
  late _MockGetBookableServices getBookableServices;

  setUp(() => getBookableServices = _MockGetBookableServices());

  test('starts in the loading state', () {
    expect(CatalogueCubit(getBookableServices).state, const CatalogueLoading());
  });

  blocTest<CatalogueCubit, CatalogueState>(
    'emits the services when loading succeeds',
    setUp: () =>
        when(getBookableServices.call)
            .thenAnswer((_) async => const CatalogueSnapshot([_wash])),
    build: () => CatalogueCubit(getBookableServices),
    act: (cubit) => cubit.load(),
    expect: () => const [
      CatalogueLoading(),
      CatalogueLoaded([_wash]),
    ],
  );

  group('without a connection', () {
    // A Monday evening.
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    setUp(
      () => when(getBookableServices.call).thenAnswer(
        (_) async => CatalogueSnapshot(const [_valet, _wash], savedAt: savedAt),
      ),
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'emits the services kept on the device and says from when',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) => cubit.load(),
      expect: () => [
        const CatalogueLoading(),
        CatalogueLoaded(const [_valet, _wash], savedAt: savedAt),
      ],
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'a search keeps the note about the copy',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) async {
        await cubit.load();
        cubit.search('wa');
      },
      skip: 2,
      expect: () => [
        CatalogueLoaded(
          const [_valet, _wash],
          query: 'wa',
          matches: const [_wash],
          savedAt: savedAt,
        ),
      ],
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'drops the note when the backend answers again',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) async {
        await cubit.load();
        when(getBookableServices.call)
            .thenAnswer((_) async => const CatalogueSnapshot([_wash]));
        await cubit.load();
      },
      skip: 3,
      expect: () => const [
        CatalogueLoaded([_wash]),
      ],
    );
  });

  blocTest<CatalogueCubit, CatalogueState>(
    'emits a failure when loading fails',
    setUp: () =>
        when(getBookableServices.call)
            .thenThrow(const CatalogueException('boom')),
    build: () => CatalogueCubit(getBookableServices),
    act: (cubit) => cubit.load(),
    expect: () => const [CatalogueLoading(), CatalogueFailure()],
  );

  blocTest<CatalogueCubit, CatalogueState>(
    'recovers when load is called again after a failure',
    setUp: () {
      var calls = 0;
      when(getBookableServices.call).thenAnswer((_) async {
        if (calls++ == 0) throw const CatalogueException('boom');
        return const CatalogueSnapshot([_wash]);
      });
    },
    build: () => CatalogueCubit(getBookableServices),
    act: (cubit) async {
      await cubit.load();
      await cubit.load();
    },
    expect: () => const [
      CatalogueLoading(),
      CatalogueFailure(),
      CatalogueLoading(),
      CatalogueLoaded([_wash]),
    ],
  );

  group('search', () {
    setUp(
      () => when(getBookableServices.call)
          .thenAnswer((_) async => const CatalogueSnapshot([_valet, _wash])),
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'narrows the loaded services to those matching the query',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) async {
        await cubit.load();
        cubit.search('wa');
      },
      skip: 2,
      expect: () => const [
        CatalogueLoaded([_valet, _wash], query: 'wa', matches: [_wash]),
      ],
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'shows everything again when the query is cleared',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) async {
        await cubit.load();
        cubit
          ..search('wa')
          ..search('');
      },
      skip: 3,
      expect: () => const [
        CatalogueLoaded([_valet, _wash]),
      ],
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'keeps the full list available while nothing matches',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) async {
        await cubit.load();
        cubit.search('polish');
      },
      skip: 2,
      expect: () => const [
        CatalogueLoaded([_valet, _wash], query: 'polish', matches: []),
      ],
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'is ignored until the catalogue is loaded',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) => cubit.search('wa'),
      expect: () => const <CatalogueState>[],
    );

    blocTest<CatalogueCubit, CatalogueState>(
      'starts without a query after a reload',
      build: () => CatalogueCubit(getBookableServices),
      act: (cubit) async {
        await cubit.load();
        cubit.search('wa');
        await cubit.load();
      },
      skip: 3,
      expect: () => const [
        CatalogueLoading(),
        CatalogueLoaded([_valet, _wash]),
      ],
    );
  });
}
