import '../../domain/entities/booking.dart';
import '../../domain/entities/time_slot.dart';
import '../../domain/repositories/booking_repository.dart';
import '../datasources/booking_data_source.dart';
import '../sync/cancellation_outbox.dart';

class BookingRepositoryImpl implements BookingRepository {
  const BookingRepositoryImpl(this._dataSource, this._cancellations);

  final BookingDataSource _dataSource;
  final CancellationOutbox _cancellations;

  @override
  Future<List<TimeSlot>> getSlots(
    String serviceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final payload = await _dataSource.fetchSlots(
        serviceId,
        from: from,
        to: to,
      );
      return [for (final json in payload) _slotFromJson(json)];
    } on FormatException catch (error) {
      throw BookingException('Malformed schedule response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not load the schedule', cause: error);
    }
  }

  @override
  Future<Booking> book(String serviceId, DateTime start) async {
    try {
      return _bookingFromJson(
        await _dataSource.createBooking(serviceId, start),
      );
    } on SlotConflict {
      throw const SlotUnavailableException();
    } on FormatException catch (error) {
      throw BookingException('Malformed booking response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not create the booking', cause: error);
    }
  }

  @override
  Future<List<Booking>> getBookings() async {
    try {
      final payload = await _dataSource.fetchBookings();
      // Read after the request: a cancellation made while it was running
      // must not bring its booking back into the list.
      final cancelled = await _cancellations.pendingBookingIds();
      return [
        for (final json in payload)
          if (_bookingFromJson(json) case final booking
              when !cancelled.contains(booking.id))
            booking,
      ];
    } on FormatException catch (error) {
      throw BookingException('Malformed bookings response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not load the bookings', cause: error);
    }
  }

  @override
  Future<CancelOutcome> cancel(String bookingId) async {
    try {
      // Kept first and sent second, so the cancellation survives whatever
      // happens to the request.
      await _cancellations.add(bookingId);
      await _cancellations.flush();
      final waiting = await _cancellations.pendingBookingIds();
      return waiting.contains(bookingId) ? .waitingForConnection : .confirmed;
    } on Exception catch (error) {
      throw BookingException('Could not cancel the booking', cause: error);
    }
  }

  @override
  Future<int> sendUnsentCancellations() async {
    try {
      await _cancellations.flush();
      return (await _cancellations.pendingBookingIds()).length;
    } on Exception {
      // The store could not be read. Nothing can be said or sent now; the
      // next call tries again.
      return 0;
    }
  }

  @override
  Future<Booking> reschedule(String bookingId, DateTime start) async {
    try {
      return _bookingFromJson(
        await _dataSource.rescheduleBooking(bookingId, start),
      );
    } on SlotConflict {
      throw const SlotUnavailableException();
    } on BookingMissing {
      throw const BookingNotFoundException();
    } on FormatException catch (error) {
      throw BookingException('Malformed booking response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not move the booking', cause: error);
    }
  }

  static Booking _bookingFromJson(Map<String, Object?> json) {
    if (json case {
      'id': final String id,
      'service_id': final String serviceId,
      'start': final String start,
    }) {
      return Booking(
        id: id,
        serviceId: serviceId,
        start: DateTime.parse(start).toLocal(),
      );
    }
    throw FormatException('Unexpected booking payload', json);
  }

  /// A slot is two fields, so it is parsed here instead of through a DTO
  /// class. Start times are shown in the device's time zone, whichever zone
  /// the backend sends.
  static TimeSlot _slotFromJson(Map<String, Object?> json) {
    if (json case {'start': final String start}) {
      final isTaken = json['is_taken'];
      if (isTaken is bool?) {
        return TimeSlot(
          start: DateTime.parse(start).toLocal(),
          isTaken: isTaken ?? false,
        );
      }
    }
    throw FormatException('Unexpected slot payload', json);
  }
}
