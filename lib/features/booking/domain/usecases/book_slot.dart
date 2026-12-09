import '../entities/booking.dart';
import '../repositories/booking_repository.dart';
import 'get_available_slots.dart';

/// Books a time for a service.
///
/// The list of free times can be minutes old by the time the customer
/// confirms, so the notice period is checked again here before the request
/// goes out. Whether the time is still free is the backend's decision: two
/// customers can confirm the same time at once, and only the backend sees
/// both.
class BookSlot {
  const BookSlot(this._repository, {this._now = DateTime.now});

  final BookingRepository _repository;

  /// The clock. A parameter so tests can fix the current time.
  final DateTime Function() _now;

  /// Throws a [SlotUnavailableException] when [start] is too close or was
  /// taken in the meantime, and a [BookingException] when the booking could
  /// not be made for another reason.
  Future<Booking> call(String serviceId, DateTime start) async {
    final earliest = _now().add(GetAvailableSlots.leadTime);
    if (start.isBefore(earliest)) throw const SlotUnavailableException();

    return _repository.book(serviceId, start);
  }
}
