import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:booking_app/features/catalogue/domain/usecases/get_bookable_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCatalogueRepository extends Mock implements CatalogueRepository {}

Service _service(String name, {bool isActive = true}) => Service(
  id: name,
  name: name,
  duration: const Duration(minutes: 30),
  priceCents: 1000,
  isActive: isActive,
);

void main() {
  late _MockCatalogueRepository repository;
  late GetBookableServices getBookableServices;

  setUp(() {
    repository = _MockCatalogueRepository();
    getBookableServices = GetBookableServices(repository);
  });

  test('leaves out services that can no longer be booked', () async {
    when(repository.getServices).thenAnswer(
      (_) async => [_service('Wash'), _service('Wax', isActive: false)],
    );

    expect(await getBookableServices(), [_service('Wash')]);
  });

  test('sorts by name without regard to case', () async {
    when(repository.getServices).thenAnswer(
      (_) async => [_service('valet'), _service('Wash'), _service('Interior')],
    );

    final names = (await getBookableServices()).map((s) => s.name);

    expect(names, ['Interior', 'valet', 'Wash']);
  });

  test('lets a repository failure through unchanged', () {
    when(repository.getServices).thenThrow(const CatalogueException('boom'));

    expect(getBookableServices(), throwsA(isA<CatalogueException>()));
  });
}
