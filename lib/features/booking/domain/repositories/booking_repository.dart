import '../entities/time_slot.dart';

/// Thrown when the schedule cannot be loaded or understood.
class BookingException implements Exception {
  const BookingException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'BookingException: $message';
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
}
