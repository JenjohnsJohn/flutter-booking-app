import '../repositories/booking_repository.dart';

/// Tells how many cancellations are waiting for a connection, every time
/// that number changes.
///
/// The cancellations can be sent while "My bookings" is on screen: the app
/// tries when it comes back to the foreground. The note about them follows
/// this stream, so it never claims that something is waiting which has
/// been sent meanwhile.
class WatchUnsentCancellations {
  const WatchUnsentCancellations(this._repository);

  final BookingRepository _repository;

  /// Starts with the next change and carries no errors; see
  /// [BookingRepository.watchUnsentCancellations].
  Stream<int> call() => _repository.watchUnsentCancellations();
}
