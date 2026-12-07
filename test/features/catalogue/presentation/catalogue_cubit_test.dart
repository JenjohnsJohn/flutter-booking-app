import 'package:bloc_test/bloc_test.dart';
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

void main() {
  late _MockGetBookableServices getBookableServices;

  setUp(() => getBookableServices = _MockGetBookableServices());

  test('starts in the loading state', () {
    expect(CatalogueCubit(getBookableServices).state, const CatalogueLoading());
  });

  blocTest<CatalogueCubit, CatalogueState>(
    'emits the services when loading succeeds',
    setUp: () =>
        when(getBookableServices.call).thenAnswer((_) async => [_wash]),
    build: () => CatalogueCubit(getBookableServices),
    act: (cubit) => cubit.load(),
    expect: () => const [
      CatalogueLoading(),
      CatalogueLoaded([_wash]),
    ],
  );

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
        return [_wash];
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
}
