import 'package:booking_app/features/catalogue/data/datasources/catalogue_data_source.dart';
import 'package:booking_app/features/catalogue/data/local/catalogue_cache.dart';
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
    repository = CatalogueRepositoryImpl(dataSource, InMemoryCatalogueCache());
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

    expect((await repository.getServices()).services, const [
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

    expect((await repository.getServices()).services.single.isActive, isTrue);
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

  group('without a connection', () {
    // A Monday evening.
    final loadedAt = DateTime(2026, 12, 7, 18, 5);

    late CatalogueCache cache;
    late DateTime now;

    Map<String, Object?> payload(String id, {int priceCents = 1900}) => {
      'id': id,
      'name': 'Service $id',
      'duration_minutes': 30,
      'price_cents': priceCents,
    };

    void givenOnline(List<Map<String, Object?>> services) =>
        when(dataSource.fetchServices).thenAnswer((_) async => services);

    void givenOffline() =>
        when(dataSource.fetchServices).thenThrow(Exception('offline'));

    setUp(() {
      cache = InMemoryCatalogueCache();
      now = loadedAt;
      repository = CatalogueRepositoryImpl(dataSource, cache, now: () => now);
      givenOnline([payload('svc-1'), payload('svc-2')]);
    });

    test('services from the backend are not marked as a copy', () async {
      expect((await repository.getServices()).savedAt, isNull);
    });

    test('returns the services of the last load and says from when', () async {
      final loaded = await repository.getServices();
      givenOffline();
      now = loadedAt.add(const Duration(hours: 3));

      final snapshot = await repository.getServices();

      expect(snapshot.services, loaded.services);
      expect(snapshot.savedAt, loadedAt);
      expect(snapshot.savedAt?.isUtc, isFalse);
    });

    test('also after a restart', () async {
      await repository.getServices();
      givenOffline();

      // The cache is what a restart leaves behind.
      final restarted = CatalogueRepositoryImpl(dataSource, cache);

      expect((await restarted.getServices()).savedAt, loadedAt);
    });

    test('fails as before when the catalogue was never loaded', () {
      givenOffline();

      expect(repository.getServices(), throwsA(isA<CatalogueException>()));
    });

    test('an answer that cannot be read does not replace the copy', () async {
      await repository.getServices();
      givenOnline([
        {'id': 'svc-3'},
      ]);
      await expectLater(
        repository.getServices(),
        throwsA(isA<CatalogueException>()),
      );
      givenOffline();

      final snapshot = await repository.getServices();

      expect(snapshot.services.map((service) => service.id), [
        'svc-1',
        'svc-2',
      ]);
    });

    test('a newer answer replaces the copy', () async {
      await repository.getServices();
      givenOnline([payload('svc-2', priceCents: 2100)]);
      now = loadedAt.add(const Duration(hours: 1));
      await repository.getServices();
      givenOffline();

      final snapshot = await repository.getServices();

      expect(snapshot.services.single.priceCents, 2100);
      expect(snapshot.savedAt, now);
    });

    test('a copy that cannot be understood is a CatalogueException', () async {
      await cache.write((
        savedAt: loadedAt,
        services: [
          {'id': 'svc-1'},
        ],
      ));
      givenOffline();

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
  });

  test('the sample data source matches the wire format', () async {
    final sample = CatalogueRepositoryImpl(
      const InMemoryCatalogueDataSource(),
      InMemoryCatalogueCache(),
    );

    expect((await sample.getServices()).services, isNotEmpty);
  });
}
