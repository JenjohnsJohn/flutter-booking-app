import '../entities/service.dart';

/// Narrows a list of services to those matching what the customer typed.
///
/// Every word of the query has to occur in the service name; case and the
/// order of the words do not matter. An empty query matches everything.
class SearchServices {
  const SearchServices();

  static final _whitespace = RegExp(r'\s+');

  List<Service> call(List<Service> services, String query) {
    final words = query
        .toLowerCase()
        .split(_whitespace)
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return services;

    return services.where((service) {
      final name = service.name.toLowerCase();
      return words.every(name.contains);
    }).toList();
  }
}
