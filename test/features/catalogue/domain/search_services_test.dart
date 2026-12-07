import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/usecases/search_services.dart';
import 'package:flutter_test/flutter_test.dart';

Service _service(String name) => Service(
  id: name,
  name: name,
  duration: const Duration(minutes: 30),
  priceCents: 1000,
);

void main() {
  const searchServices = SearchServices();
  final services = [
    _service('Exterior wash'),
    _service('Full valet'),
    _service('Interior clean'),
  ];

  Iterable<String> namesFor(String query) =>
      searchServices(services, query).map((service) => service.name);

  test('returns everything for an empty query', () {
    expect(searchServices(services, ''), services);
  });

  test('treats a query of only spaces as empty', () {
    expect(searchServices(services, '   '), services);
  });

  test('finds a part of the name without regard to case', () {
    expect(namesFor('TERIOR'), ['Exterior wash', 'Interior clean']);
  });

  test('ignores spaces around the query', () {
    expect(namesFor('  valet '), ['Full valet']);
  });

  test('needs every word to match, in any order', () {
    expect(namesFor('wash ext'), ['Exterior wash']);
    expect(namesFor('wash valet'), isEmpty);
  });

  test('keeps the order of the list it was given', () {
    expect(namesFor('e'), ['Exterior wash', 'Full valet', 'Interior clean']);
  });
}
