/// Raw access to the catalogue. Returns decoded JSON so the repository owns
/// the mapping to domain objects.
abstract interface class CatalogueDataSource {
  Future<List<Map<String, Object?>>> fetchServices();
}

/// Sample data used until the backend is wired in. It has the same shape
/// the API will return, so swapping the implementation is a one-line change
/// in the service locator.
class InMemoryCatalogueDataSource implements CatalogueDataSource {
  const InMemoryCatalogueDataSource();

  @override
  Future<List<Map<String, Object?>>> fetchServices() async => const [
    {
      'id': 'svc-wash-basic',
      'name': 'Exterior wash',
      'duration_minutes': 30,
      'price_cents': 1900,
    },
    {
      'id': 'svc-wash-full',
      'name': 'Full valet',
      'duration_minutes': 120,
      'price_cents': 8900,
    },
    {
      'id': 'svc-interior',
      'name': 'Interior clean',
      'duration_minutes': 60,
      'price_cents': 4500,
    },
    {
      'id': 'svc-wax-legacy',
      'name': 'Hand wax',
      'duration_minutes': 45,
      'price_cents': 3500,
      'is_active': false,
    },
  ];
}
