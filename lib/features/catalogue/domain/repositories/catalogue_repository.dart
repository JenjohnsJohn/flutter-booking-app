import '../entities/service.dart';

/// Thrown when the catalogue cannot be loaded or understood.
class CatalogueException implements Exception {
  const CatalogueException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'CatalogueException: $message';
}

/// The domain's view of where services come from. Implemented in the data
/// layer; the domain and presentation layers only know this contract.
abstract interface class CatalogueRepository {
  /// Returns every service the backend knows, in no particular order.
  ///
  /// Throws a [CatalogueException] on failure.
  Future<List<Service>> getServices();
}
