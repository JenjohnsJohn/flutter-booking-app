import '../entities/catalogue_snapshot.dart';
import '../repositories/catalogue_repository.dart';

/// Returns the services a customer can book right now, sorted by name.
///
/// The rule lives here rather than in a widget or in the repository, so it
/// is applied the same way wherever the catalogue is shown.
///
/// Without a connection the result is the copy kept on the device; see
/// [CatalogueSnapshot.savedAt].
class GetBookableServices {
  const GetBookableServices(this._repository);

  final CatalogueRepository _repository;

  /// Throws a [CatalogueException] when the catalogue cannot be loaded.
  Future<CatalogueSnapshot> call() async {
    final snapshot = await _repository.getServices();
    final bookable =
        snapshot.services.where((service) => service.isActive).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    return CatalogueSnapshot(bookable, savedAt: snapshot.savedAt);
  }
}
