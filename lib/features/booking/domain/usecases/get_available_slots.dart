import '../entities/time_slot.dart';
import '../repositories/booking_repository.dart';

/// Lists the times a customer can still book for a service, earliest first.
///
/// A slot is offered when it is free, starts no sooner than [leadTime] from
/// now and lies within the next [windowDays] days. The rule is applied here
/// as well as passed to the repository, so the answer does not depend on
/// how exactly a backend filters.
class GetAvailableSlots {
  const GetAvailableSlots(this._repository, {this._now = DateTime.now});

  /// The business needs this much notice before an appointment.
  static const Duration leadTime = Duration(minutes: 30);

  /// How far ahead a customer can book.
  static const int windowDays = 7;

  final BookingRepository _repository;

  /// The clock. A parameter so tests can fix the current time.
  final DateTime Function() _now;

  /// Throws a [BookingException] when the schedule cannot be loaded.
  Future<List<TimeSlot>> call(String serviceId) async {
    final earliest = _now().add(leadTime);
    final latest = earliest.add(const Duration(days: windowDays));
    final slots = await _repository.getSlots(
      serviceId,
      from: earliest,
      to: latest,
    );
    return slots
        .where(
          (slot) =>
              !slot.isTaken &&
              !slot.start.isBefore(earliest) &&
              slot.start.isBefore(latest),
        )
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }
}
