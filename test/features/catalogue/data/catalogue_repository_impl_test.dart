import 'package:booking_app/features/catalogue/data/datasources/catalogue_data_source.dart';
import 'package:booking_app/features/catalogue/data/repositories/catalogue_repository_impl.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCatalogueDataSource extends Mock implements CatalogueDataSource {}

void main() {
  late _MockCatalogueDataSource dataSource;
  late CatalogueRepositoryImpl repository;

  setUp(() {
    dataSource = _MockCatalogueDataSource();
    repository = CatalogueRepositoryImpl(dataSource);
  });

  test('maps the payload to domain services', () async {
    when(dataSource.fetchServices).thenAnswer(
      (_) async => [
        {
          'id': 'svc-1',
          'name': 'Wash',
          'duration_minutes': 30,
          'price_cents': 1900,
          'is_active': false,
        },
      ],
    );

    expect(await repository.getServices(), const [
      Service(
        id: 'svc-1',
        name: 'Wash',
        duration: Duration(minutes: 30),
        priceCents: 1900,
        isActive: false,
      ),
    ]);
  });

  test('treats a service without is_active as active', () async {
    when(dataSource.fetchServices).thenAnswer(
      (_) async => [
        {
          'id': 'svc-1',
          'name': 'Wash',
          'duration_minutes': 30,
          'price_cents': 1900,
        },
      ],
    );

    expect((await repository.getServices()).single.isActive, isTrue);
  });

  test('reports a malformed payload as a CatalogueException', () {
    when(dataSource.fetchServices).thenAnswer(
      (_) async => [
        {'id': 'svc-1', 'name': 'Wash', 'duration_minutes': '30'},
      ],
    );

    expect(
      repository.getServices(),
      throwsA(
        isA<CatalogueException>().having(
          (e) => e.cause,
          'cause',
          isA<FormatException>(),
        ),
      ),
    );
  });

  test('reports a data source failure as a CatalogueException', () {
    when(dataSource.fetchServices).thenThrow(Exception('offline'));

    expect(repository.getServices(), throwsA(isA<CatalogueException>()));
  });

  test('the sample data source matches the wire format', () async {
    const sample = CatalogueRepositoryImpl(InMemoryCatalogueDataSource());

    expect(await sample.getServices(), isNotEmpty);
  });
}
