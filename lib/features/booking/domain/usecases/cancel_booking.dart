import '../entities/booking.dart';
import '../repositories/booking_repository.dart';

/// Cancels a booking, as long as it starts no sooner than [notice] from now.
class CancelBooking {
  const CancelBooking(this._repository, {this._now = DateTime.now});

  /// How long before its start a booking can still be cancelled.
  static const Duration notice = Duration(hours: 2);

  final BookingRepository _repository;

  /// The clock. A parameter so tests can fix the current time.
  final DateTime Function() _now;

  /// Says whether the backend already has the cancellation or the device
  /// keeps it until there is a connection.
  ///
  /// Throws a [CancellationTooLateException] when [booking] starts in less
  /// than [notice], and a [BookingException] when the cancellation could
  /// not be made for another reason.
  Future<CancelOutcome> call(Booking booking) async {
    final latest = booking.start.subtract(notice);
    if (_now().isAfter(latest)) throw const CancellationTooLateException();

    return _repository.cancel(booking.id);
  }
}
