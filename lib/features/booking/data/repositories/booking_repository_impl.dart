import '../../domain/entities/booking.dart';
import '../../domain/entities/time_slot.dart';
import '../../domain/repositories/booking_repository.dart';
import '../datasources/booking_data_source.dart';

class BookingRepositoryImpl implements BookingRepository {
  const BookingRepositoryImpl(this._dataSource);

  final BookingDataSource _dataSource;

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
      return [for (final json in payload) _bookingFromJson(json)];
    } on FormatException catch (error) {
      throw BookingException('Malformed bookings response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not load the bookings', cause: error);
    }
  }

  @override
  Future<void> cancel(String bookingId) async {
    try {
      await _dataSource.cancelBooking(bookingId);
    } on Exception catch (error) {
      throw BookingException('Could not cancel the booking', cause: error);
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
