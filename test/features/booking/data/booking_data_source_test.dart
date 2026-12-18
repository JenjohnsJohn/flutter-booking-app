import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
import 'package:flutter_test/flutter_test.dart';

/// A time on the sample schedule that is free whatever today's date is:
/// next Monday at 10:00, or at 11:00 on the dates where the fixed pattern
/// has 10:00 taken.
DateTime _freeTime() {
  final tomorrow = DateTime.now().add(const Duration(days: 1));
  var day = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
  while (day.weekday != DateTime.monday) {
    day = DateTime(day.year, day.month, day.day + 1);
  }
  final hour = (day.day + 10) % 3 == 0 ? 11 : 10;
  return DateTime(day.year, day.month, day.day, hour);
}

void main() {
  group('booking ids of the sample backend', () {
    test('are not reused after a cancellation', () async {
      final dataSource = InMemoryBookingDataSource();

      final first = await dataSource.createBooking('svc-1', _freeTime());
      await dataSource.cancelBooking(first['id']! as String);
      final second = await dataSource.createBooking('svc-1', _freeTime());

      expect(second['id'], isNot(first['id']));
    });

    test('differ from one start of the app to the next', () async {
      final beforeRestart = InMemoryBookingDataSource(run: 'a');
      final afterRestart = InMemoryBookingDataSource(run: 'b');

      final old = await beforeRestart.createBooking('svc-1', _freeTime());
      final fresh = await afterRestart.createBooking('svc-1', _freeTime());

      expect(fresh['id'], isNot(old['id']));
    });

    test(
      'a cancellation from before a restart leaves new bookings alone',
      () async {
        final beforeRestart = InMemoryBookingDataSource(run: 'a');
        final old = await beforeRestart.createBooking('svc-1', _freeTime());

        final afterRestart = InMemoryBookingDataSource(run: 'b');
        await afterRestart.createBooking('svc-1', _freeTime());
        await afterRestart.cancelBooking(old['id']! as String);

        expect(await afterRestart.fetchBookings(), hasLength(1));
      },
    );
  });
}
