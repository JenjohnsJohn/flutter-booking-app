import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:booking_app/features/catalogue/domain/usecases/get_bookable_services.dart';
import 'package:booking_app/features/catalogue/domain/usecases/get_service_by_id.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCatalogueRepository extends Mock implements CatalogueRepository {}

Service _service(String id, {bool isActive = true}) => Service(
  id: id,
  name: 'Service $id',
  duration: const Duration(minutes: 30),
  priceCents: 1000,
  isActive: isActive,
);

void main() {
  late _MockCatalogueRepository repository;
  late GetServiceById getServiceById;

  setUp(() {
    repository = _MockCatalogueRepository();
    getServiceById = GetServiceById(GetBookableServices(repository));
  });

  test('returns the service with the given id', () async {
    when(repository.getServices)
        .thenAnswer((_) async => [_service('a'), _service('b')]);

    expect(await getServiceById('b'), _service('b'));
  });

  test('returns null for an unknown id', () async {
    when(repository.getServices).thenAnswer((_) async => [_service('a')]);

    expect(await getServiceById('missing'), isNull);
  });

  test('returns null for a service that can no longer be booked', () async {
    when(repository.getServices)
        .thenAnswer((_) async => [_service('a', isActive: false)]);

    expect(await getServiceById('a'), isNull);
  });

  test('lets a repository failure through unchanged', () {
    when(repository.getServices).thenThrow(const CatalogueException('boom'));

    expect(getServiceById('a'), throwsA(isA<CatalogueException>()));
  });
}
