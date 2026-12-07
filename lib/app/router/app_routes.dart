/// The app's locations in one place.
///
/// Paths are built here and nowhere else, so a screen is never opened with a
/// hand-written string, and a typo in a path cannot compile into the app.
abstract final class AppRoutes {
  /// The services catalogue; also the start location.
  static const String catalogue = '/';

  /// Path parameter that carries the service id.
  static const String serviceIdParam = 'serviceId';

  /// Route pattern for the details of one service.
  static const String serviceDetailsPattern = '/services/:$serviceIdParam';

  /// Location of the details of the service with [id]. The id is
  /// percent-encoded, so ids with reserved characters still round-trip.
  static String serviceDetails(String id) =>
      '/services/${Uri.encodeComponent(id)}';

  /// Route pattern for the free times of one service.
  static const String availableSlotsPattern = '$serviceDetailsPattern/times';

  /// Location of the free times of the service with [id].
  static String availableSlots(String id) => '${serviceDetails(id)}/times';
}
