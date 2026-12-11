import '../entities/booking.dart';
import '../repositories/booking_repository.dart';
import 'cancel_booking.dart';
import 'get_available_slots.dart';

/// Moves a booking to another time.
///
/// Two rules are checked before a request goes out. The booking itself must
/// still be changeable: moving follows the same notice period as
/// cancelling, otherwise "move it to next week" would be a way around the
/// cancellation rule. And the new time needs the same lead time as a fresh
/// booking.
///
/// The move is one request, not "cancel, then book": if the new time was
/// taken in the meantime the customer still has the old one.
class RescheduleBooking {
  const RescheduleBooking(this._repository, {this._now = DateTime.now});

  /// How long before its start a booking can still be moved.
  static const Duration notice = CancelBooking.notice;

  final BookingRepository _repository;

  /// The clock. A parameter so tests can fix the current time.
  final DateTime Function() _now;

  /// Returns the booking with its new time.
  ///
  /// Throws a [RescheduleTooLateException] when [booking] starts in less
  /// than [notice], a [SlotUnavailableException] when [newStart] is too
  /// close or was taken in the meantime, a [BookingNotFoundException] when
  /// the booking is gone, and a [BookingException] when it could not be
  /// moved for another reason.
  Future<Booking> call(Booking booking, DateTime newStart) async {
    final now = _now();
    if (now.isAfter(booking.start.subtract(notice))) {
      throw const RescheduleTooLateException();
    }
    if (newStart.isBefore(now.add(GetAvailableSlots.leadTime))) {
      throw const SlotUnavailableException();
    }
    if (newStart.isAtSameMomentAs(booking.start)) return booking;

    return _repository.reschedule(booking.id, newStart);
  }
}
