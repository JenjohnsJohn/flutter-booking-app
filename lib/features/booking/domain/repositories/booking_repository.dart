import '../entities/booking.dart';
import '../entities/time_slot.dart';

/// Thrown when the schedule cannot be loaded or understood, or a booking
/// cannot be made.
class BookingException implements Exception {
  const BookingException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'BookingException: $message';
}

/// Thrown when a time cannot be booked any more: someone else took it, or it
/// is now too close. Trying the same time again cannot succeed, so the
/// customer has to pick another one.
class SlotUnavailableException extends BookingException {
  const SlotUnavailableException() : super('The time is no longer available');
}

/// Thrown when a booking starts too soon to be cancelled. Trying again
/// cannot succeed.
class CancellationTooLateException extends BookingException {
  const CancellationTooLateException()
    : super('The booking can no longer be cancelled');
}

/// Thrown when a booking starts too soon to be moved to another time.
/// Trying again cannot succeed.
class RescheduleTooLateException extends BookingException {
  const RescheduleTooLateException()
    : super('The booking can no longer be moved');
}

/// Thrown when a booking that should be changed does not exist any more,
/// for example because it was cancelled on another device.
class BookingNotFoundException extends BookingException {
  const BookingNotFoundException() : super('The booking does not exist');
}

/// The domain's view of the schedule. Implemented in the data layer.
abstract interface class BookingRepository {
  /// Returns the slots of the service with [serviceId] that start at or
  /// after [from] and before [to], taken ones included, in no particular
  /// order.
  ///
  /// Throws a [BookingException] on failure.
  Future<List<TimeSlot>> getSlots(
    String serviceId, {
    required DateTime from,
    required DateTime to,
  });

  /// Books the service with [serviceId] at [start] and returns the
  /// confirmed booking.
  ///
  /// Throws a [SlotUnavailableException] when the time is not free, and a
  /// [BookingException] on any other failure.
  Future<Booking> book(String serviceId, DateTime start);

  /// Returns every booking of the customer, past ones included, in no
  /// particular order.
  ///
  /// Throws a [BookingException] on failure.
  Future<List<Booking>> getBookings();

  /// Cancels the booking with [bookingId] and frees its time. Cancelling a
  /// booking that is already gone succeeds.
  ///
  /// Throws a [BookingException] on failure.
  Future<void> cancel(String bookingId);

  /// Moves the booking with [bookingId] to [start] and returns it with its
  /// new time. The old time is given up only if the new one could be taken:
  /// when this throws, the booking is as it was.
  ///
  /// Throws a [SlotUnavailableException] when the new time is not free, a
  /// [BookingNotFoundException] when there is no such booking, and a
  /// [BookingException] on any other failure.
  Future<Booking> reschedule(String bookingId, DateTime start);
}
