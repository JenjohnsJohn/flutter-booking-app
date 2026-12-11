import 'package:booking_app/app/router/app_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builds the details location for a service id', () {
    expect(
      AppRoutes.serviceDetails('svc-wash-basic'),
      '/services/svc-wash-basic',
    );
  });

  test('encodes ids so they stay a single path segment', () {
    expect(AppRoutes.serviceDetails('a/b c'), '/services/a%2Fb%20c');
  });

  test('builds the free-times location below the service', () {
    expect(
      AppRoutes.availableSlots('svc-wash-basic'),
      '/services/svc-wash-basic/times',
    );
  });

  group('the confirm-booking location', () {
    test('carries the start time as a UTC timestamp', () {
      expect(
        AppRoutes.confirmBooking('svc-1', DateTime.utc(2026, 12, 8, 13, 30)),
        '/services/svc-1/times/confirm?start=2026-12-08T13%3A30%3A00.000Z',
      );
    });

    test('gives back the same instant in local time', () {
      final start = DateTime(2026, 12, 8, 14, 30);
      final location = Uri.parse(AppRoutes.confirmBooking('svc-1', start));

      final parsed = AppRoutes.parseStart(
        location.queryParameters[AppRoutes.startParam],
      );

      expect(parsed, start);
      expect(parsed!.isUtc, isFalse);
    });

    test('reads a missing or unreadable start time as null', () {
      expect(AppRoutes.parseStart(null), isNull);
      expect(AppRoutes.parseStart('tomorrow'), isNull);
    });
  });

  test('the bookings location is fixed', () {
    expect(AppRoutes.bookings, '/bookings');
  });

  test('builds the reschedule location below the bookings', () {
    expect(AppRoutes.rescheduleBooking('bkg-7'), '/bookings/bkg-7/reschedule');
    expect(AppRoutes.rescheduleBooking('a/b'), '/bookings/a%2Fb/reschedule');
  });
}
