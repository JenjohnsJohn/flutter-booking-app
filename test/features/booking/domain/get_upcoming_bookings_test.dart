import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/bookings_snapshot.dart';
import 'package:booking_app/features/booking/domain/entities/upcoming_booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/get_upcoming_bookings.dart';
import 'package:booking_app/features/catalogue/domain/entities/catalogue_snapshot.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

class _MockCatalogueRepository extends Mock implements CatalogueRepository {}

/// A Tuesday morning.
final _now = DateTime(2026, 12, 8, 8, 45);

Booking _booking(String id, DateTime start, {String serviceId = 'svc-1'}) =>
    Booking(id: id, serviceId: serviceId, start: start);

void main() {
  late _MockBookingRepository bookings;
  late _MockCatalogueRepository catalogue;
  late GetUpcomingBookings getUpcomingBookings;

  setUp(() {
    bookings = _MockBookingRepository();
    catalogue = _MockCatalogueRepository();
    getUpcomingBookings = GetUpcomingBookings(
      bookings,
      catalogue,
      now: () => _now,
    );
    when(catalogue.getServices).thenAnswer(
      (_) async => const CatalogueSnapshot([
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1900,
        ),
        Service(
          id: 'svc-old',
          name: 'Hand wax',
          duration: Duration(minutes: 45),
          priceCents: 3500,
          isActive: false,
        ),
      ]),
    );
  });

  void givenBookings(
    List<Booking> list, {
    DateTime? savedAt,
    bool backendBusy = false,
  }) {
    when(bookings.getBookings).thenAnswer(
      (_) async =>
          BookingsSnapshot(list, savedAt: savedAt, backendBusy: backendBusy),
    );
  }

  test('returns bookings soonest first', () async {
    final thursday = _booking('bkg-1', DateTime(2026, 12, 10, 9));
    final wednesday = _booking('bkg-2', DateTime(2026, 12, 9, 14));
    givenBookings([thursday, wednesday]);

    final upcoming = await getUpcomingBookings();

    expect(upcoming.bookings.map((u) => u.booking), [wednesday, thursday]);
  });

  test('leaves out bookings that have started', () async {
    final later = _booking('bkg-3', _now.add(const Duration(minutes: 1)));
    givenBookings([
      _booking('bkg-1', DateTime(2026, 12, 7, 9)),
      _booking('bkg-2', _now),
      later,
    ]);

    final upcoming = await getUpcomingBookings();

    expect(upcoming.bookings.map((u) => u.booking), [later]);
  });

  test('adds the service name, also for a retired service', () async {
    final wash = _booking('bkg-1', DateTime(2026, 12, 9, 9));
    final wax = _booking(
      'bkg-2',
      DateTime(2026, 12, 9, 10),
      serviceId: 'svc-old',
    );
    givenBookings([wash, wax]);

    expect((await getUpcomingBookings()).bookings, [
      UpcomingBooking(booking: wash, serviceName: 'Wash'),
      UpcomingBooking(booking: wax, serviceName: 'Hand wax'),
    ]);
  });

  test(
    'leaves the name empty for a service the catalogue does not know',
    () async {
      final booking = _booking(
        'bkg-1',
        DateTime(2026, 12, 9, 9),
        serviceId: 'svc-gone',
      );
      givenBookings([booking]);

      expect((await getUpcomingBookings()).bookings, [
        UpcomingBooking(booking: booking),
      ]);
    },
  );

  test('still returns the bookings when the catalogue fails', () async {
    final booking = _booking('bkg-1', DateTime(2026, 12, 9, 9));
    givenBookings([booking]);
    when(catalogue.getServices).thenThrow(const CatalogueException('offline'));

    expect((await getUpcomingBookings()).bookings, [
      UpcomingBooking(booking: booking),
    ]);
  });

  test('takes the names from a copy of the catalogue as well', () async {
    final booking = _booking('bkg-1', DateTime(2026, 12, 9, 9));
    givenBookings([booking]);
    when(catalogue.getServices).thenAnswer(
      (_) async => CatalogueSnapshot(const [
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1900,
        ),
      ], savedAt: DateTime(2026, 12, 7, 18, 5)),
    );

    final upcoming = await getUpcomingBookings();

    expect(upcoming.bookings, [
      UpcomingBooking(booking: booking, serviceName: 'Wash'),
    ]);
    // The bookings themselves are current.
    expect(upcoming.savedAt, isNull);
  });

  test('says nothing about a copy when the bookings are current', () async {
    givenBookings([_booking('bkg-1', DateTime(2026, 12, 9, 9))]);

    expect((await getUpcomingBookings()).savedAt, isNull);
  });

  test('says from when the bookings are when they are a copy', () async {
    final savedAt = DateTime(2026, 12, 7, 18, 5);
    givenBookings([
      _booking('bkg-1', DateTime(2026, 12, 9, 9)),
    ], savedAt: savedAt);

    final upcoming = await getUpcomingBookings();

    expect(upcoming.savedAt, savedAt);
    expect(upcoming.backendBusy, isFalse);
  });

  test('says that the copy is shown because the backend is busy', () async {
    final savedAt = DateTime(2026, 12, 7, 18, 5);
    givenBookings(
      [_booking('bkg-1', DateTime(2026, 12, 9, 9))],
      savedAt: savedAt,
      backendBusy: true,
    );

    final upcoming = await getUpcomingBookings();

    expect(upcoming.savedAt, savedAt);
    expect(upcoming.backendBusy, isTrue);
  });

  test('a snapshot cannot say "busy" without a copy', () {
    expect(
      () => BookingsSnapshot(const [], backendBusy: true),
      throwsA(isA<AssertionError>()),
    );
  });

  test('passes a failure to load the bookings on', () {
    when(bookings.getBookings).thenThrow(const BookingException('offline'));

    expect(getUpcomingBookings(), throwsA(isA<BookingException>()));
  });
}
