import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/catalogue/domain/entities/catalogue_snapshot.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:booking_app/features/catalogue/domain/usecases/get_service_by_id.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/service_details_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetServiceById extends Mock implements GetServiceById {}

const _wash = Service(
  id: 'svc-1',
  name: 'Wash',
  duration: Duration(minutes: 30),
  priceCents: 1900,
);

void main() {
  late _MockGetServiceById getServiceById;

  setUp(() => getServiceById = _MockGetServiceById());

  test('starts in the loading state', () {
    expect(
      ServiceDetailsCubit(getServiceById).state,
      const ServiceDetailsLoading(),
    );
  });

  blocTest<ServiceDetailsCubit, ServiceDetailsState>(
    'emits the service when it is found',
    setUp: () =>
        when(() => getServiceById('svc-1'))
            .thenAnswer((_) async => const ServiceLookup(_wash)),
    build: () => ServiceDetailsCubit(getServiceById),
    act: (cubit) => cubit.load('svc-1'),
    expect: () => const [ServiceDetailsLoading(), ServiceDetailsLoaded(_wash)],
  );

  blocTest<ServiceDetailsCubit, ServiceDetailsState>(
    'emits not found when there is no such bookable service',
    setUp: () =>
        when(() => getServiceById('gone'))
            .thenAnswer((_) async => const ServiceLookup(null)),
    build: () => ServiceDetailsCubit(getServiceById),
    act: (cubit) => cubit.load('gone'),
    expect: () => const [ServiceDetailsLoading(), ServiceDetailsNotFound()],
  );

  group('without a connection', () {
    // A Monday evening.
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    blocTest<ServiceDetailsCubit, ServiceDetailsState>(
      'emits the service kept on the device and says from when',
      setUp: () =>
          when(() => getServiceById('svc-1'))
              .thenAnswer((_) async => ServiceLookup(_wash, savedAt: savedAt)),
      build: () => ServiceDetailsCubit(getServiceById),
      act: (cubit) => cubit.load('svc-1'),
      expect: () => [
        const ServiceDetailsLoading(),
        ServiceDetailsLoaded(_wash, savedAt: savedAt),
      ],
    );

    blocTest<ServiceDetailsCubit, ServiceDetailsState>(
      'does not call a service gone because the copy does not have it',
      setUp: () =>
          when(() => getServiceById('svc-new'))
              .thenAnswer((_) async => ServiceLookup(null, savedAt: savedAt)),
      build: () => ServiceDetailsCubit(getServiceById),
      act: (cubit) => cubit.load('svc-new'),
      expect: () => const [ServiceDetailsLoading(), ServiceDetailsFailure()],
    );
  });

  blocTest<ServiceDetailsCubit, ServiceDetailsState>(
    'emits a failure when the catalogue cannot be loaded',
    setUp: () =>
        when(() => getServiceById('svc-1'))
            .thenThrow(const CatalogueException('boom')),
    build: () => ServiceDetailsCubit(getServiceById),
    act: (cubit) => cubit.load('svc-1'),
    expect: () => const [ServiceDetailsLoading(), ServiceDetailsFailure()],
  );

  blocTest<ServiceDetailsCubit, ServiceDetailsState>(
    'recovers when load is called again after a failure',
    setUp: () {
      var calls = 0;
      when(() => getServiceById('svc-1')).thenAnswer((_) async {
        if (calls++ == 0) throw const CatalogueException('boom');
        return const ServiceLookup(_wash);
      });
    },
    build: () => ServiceDetailsCubit(getServiceById),
    act: (cubit) async {
      await cubit.load('svc-1');
      await cubit.load('svc-1');
    },
    expect: () => const [
      ServiceDetailsLoading(),
      ServiceDetailsFailure(),
      ServiceDetailsLoading(),
      ServiceDetailsLoaded(_wash),
    ],
  );
}
