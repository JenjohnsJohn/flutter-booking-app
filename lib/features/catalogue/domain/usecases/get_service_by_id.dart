import '../entities/catalogue_snapshot.dart';
import '../repositories/catalogue_repository.dart';
import 'get_bookable_services.dart';

/// Looks up one bookable service, for example when a deep link opens its
/// details directly.
///
/// The service is null when the id is unknown or the service can no longer
/// be booked. Both cases look the same to a customer, so they are not errors.
///
/// Without a connection the answer comes from the copy kept on the device;
/// see [ServiceLookup.savedAt].
class GetServiceById {
  const GetServiceById(this._getBookableServices);

  final GetBookableServices _getBookableServices;

  /// Throws a [CatalogueException] when the catalogue cannot be loaded.
  Future<ServiceLookup> call(String id) async {
    final snapshot = await _getBookableServices();
    return ServiceLookup(
      snapshot.services.where((service) => service.id == id).firstOrNull,
      savedAt: snapshot.savedAt,
    );
  }
}
