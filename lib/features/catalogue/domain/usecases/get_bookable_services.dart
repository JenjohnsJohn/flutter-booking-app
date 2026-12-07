import '../entities/service.dart';
import '../repositories/catalogue_repository.dart';

/// Returns the services a customer can book right now, sorted by name.
///
/// The rule lives here rather than in a widget or in the repository, so it
/// is applied the same way wherever the catalogue is shown.
class GetBookableServices {
  const GetBookableServices(this._repository);

  final CatalogueRepository _repository;

  Future<List<Service>> call() async {
    final services = await _repository.getServices();
    return services.where((service) => service.isActive).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
}
