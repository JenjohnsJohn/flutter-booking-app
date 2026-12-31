import '../entities/booking.dart';
import '../entities/bookings_snapshot.dart';
import '../entities/slots_snapshot.dart';
import '../entities/unsent_cancellations.dart';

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

/// What became of a cancellation.
enum CancelOutcome {
  /// The backend has it; the time is free again.
  confirmed,

  /// The backend could not be reached. The cancellation is kept on the
  /// device and sent later; for the customer the booking is cancelled.
  waitingForConnection,

  /// The backend was reached and asked to be left alone for a while. The
  /// cancellation is kept on the device and sent when that time is over;
  /// for the customer the booking is cancelled. Nothing the customer does
  /// to their connection sends it sooner.
  waitingForBackend,
}

/// The domain's view of the schedule. Implemented in the data layer.
abstract interface class BookingRepository {
  /// Returns the slots of the service with [serviceId] that start at or
  /// after [from] and before [to], taken ones included, in no particular
  /// order.
  ///
  /// A missing connection is not a failure once the times of this service
  /// have been loaded before: the result is then the copy kept on the
  /// device, and its [SlotsSnapshot.savedAt] says from when. The copy is
  /// not cut to [from] and [to].
  ///
  /// Throws a [BookingException] when there is nothing to return.
  Future<SlotsSnapshot> getSlots(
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

  /// Returns every booking of the customer. A booking whose cancellation
  /// is still waiting to be sent is left out: the customer has cancelled
  /// it.
  ///
  /// A missing connection is not a failure once the bookings have been
  /// loaded before: the result is then the copy kept on the device, and
  /// its [BookingsSnapshot.savedAt] says from when.
  ///
  /// Throws a [BookingException] when there is nothing to return.
  Future<BookingsSnapshot> getBookings();

  /// Cancels the booking with [bookingId]. Cancelling a booking that is
  /// already gone succeeds.
  ///
  /// A missing connection is not a failure: the cancellation is then kept
  /// on the device and the result is [CancelOutcome.waitingForConnection].
  /// A busy backend is none either: the result is then
  /// [CancelOutcome.waitingForBackend].
  ///
  /// Throws a [BookingException] when the cancellation could not even be
  /// kept.
  Future<CancelOutcome> cancel(String bookingId);

  /// Tries to send the cancellations that are waiting and returns how many
  /// are still waiting afterwards, and for what: a connection, or a backend
  /// that asked to be left alone for a while. While that time runs nothing
  /// is sent, and the answer says so again.
  ///
  /// A cancellation that failed too often is given up by the attempt that
  /// failed last. The answer of that attempt names its booking in
  /// [UnsentCancellations.gaveUp]: it is not cancelled and will be listed
  /// again.
  ///
  /// A cancellation that failed is not tried again at once but after a
  /// waiting time that grows with every failure. [retryNow] asks to skip
  /// that time, for the moment the customer comes back to the app and may
  /// just have switched the connection on. The repository may still decide
  /// against it when it was asked a moment ago.
  ///
  /// Does not throw: whatever cannot be sent now stays where it is.
  Future<UnsentCancellations> sendUnsentCancellations({bool retryNow = false});

  /// How many cancellations are waiting for a connection, told every time
  /// that number changes, whoever changed it: a cancellation here, or
  /// [sendUnsentCancellations] called from another screen or when the app
  /// comes back to the foreground.
  ///
  /// Starts with the next change; [sendUnsentCancellations] returns the
  /// number as it is now, and what they wait for. Carries no errors: a
  /// number that cannot be read is left out.
  Stream<int> watchUnsentCancellations();

  /// Moves the booking with [bookingId] to [start] and returns it with its
  /// new time. The old time is given up only if the new one could be taken:
  /// when this throws, the booking is as it was.
  ///
  /// Throws a [SlotUnavailableException] when the new time is not free, a
  /// [BookingNotFoundException] when there is no such booking, and a
  /// [BookingException] on any other failure.
  Future<Booking> reschedule(String bookingId, DateTime start);
}
