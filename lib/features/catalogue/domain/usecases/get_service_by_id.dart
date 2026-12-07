import '../entities/service.dart';
import '../repositories/catalogue_repository.dart';
import 'get_bookable_services.dart';

/// Looks up one bookable service, for example when a deep link opens its
/// details directly.
///
/// Returns `null` when the id is unknown or the service can no longer be
/// booked. Both cases look the same to a customer, so they are not errors.
class GetServiceById {
  const GetServiceById(this._getBookableServices);

  final GetBookableServices _getBookableServices;

  /// Throws a [CatalogueException] when the catalogue cannot be loaded.
  Future<Service?> call(String id) async {
    final services = await _getBookableServices();
    return services.where((service) => service.id == id).firstOrNull;
  }
}
