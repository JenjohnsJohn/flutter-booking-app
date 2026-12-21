import '../entities/catalogue_snapshot.dart';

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
  /// A missing connection is not a failure once the catalogue has been
  /// loaded before: the result is then the copy kept on the device, and
  /// its [CatalogueSnapshot.savedAt] says from when.
  ///
  /// Throws a [CatalogueException] when there is nothing to return.
  Future<CatalogueSnapshot> getServices();
}
