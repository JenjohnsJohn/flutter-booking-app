import '../repositories/booking_repository.dart';

/// Sends the cancellations that were made without a connection and returns
/// how many are still waiting.
///
/// Called whenever the customer opens their bookings, so the list and the
/// note about unsent cancellations start from what the backend really has.
class SendUnsentCancellations {
  const SendUnsentCancellations(this._repository);

  final BookingRepository _repository;

  /// Does not throw; see [BookingRepository.sendUnsentCancellations].
  Future<int> call() => _repository.sendUnsentCancellations();
}
