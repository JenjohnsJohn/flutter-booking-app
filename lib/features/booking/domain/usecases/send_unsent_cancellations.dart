import '../entities/unsent_cancellations.dart';
import '../repositories/booking_repository.dart';

/// Sends the cancellations that were made without a connection and returns
/// how many are still waiting, and for what.
///
/// Called whenever the customer opens their bookings, so the list and the
/// note about unsent cancellations start from what the backend really has,
/// and when the app comes back to the foreground.
class SendUnsentCancellations {
  const SendUnsentCancellations(this._repository);

  final BookingRepository _repository;

  /// With [retryNow], cancellations that failed a moment ago and would
  /// wait for their next turn are tried as well.
  ///
  /// Does not throw; see [BookingRepository.sendUnsentCancellations].
  Future<UnsentCancellations> call({bool retryNow = false}) =>
      _repository.sendUnsentCancellations(retryNow: retryNow);
}
