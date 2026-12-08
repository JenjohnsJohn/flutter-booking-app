import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
import 'package:booking_app/features/booking/data/repositories/booking_repository_impl.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingDataSource extends Mock implements BookingDataSource {}

final _from = DateTime(2026, 12, 8, 9, 15);
final _to = DateTime(2026, 12, 15, 9, 15);

void main() {
  late _MockBookingDataSource dataSource;
  late BookingRepositoryImpl repository;

  setUp(() {
    dataSource = _MockBookingDataSource();
    repository = BookingRepositoryImpl(dataSource);
  });

  void givenPayload(List<Map<String, Object?>> payload) {
    when(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
        .thenAnswer((_) async => payload);
  }

  Future<List<TimeSlot>> getSlots() =>
      repository.getSlots('svc-1', from: _from, to: _to);

  test('maps the payload to time slots', () async {
    givenPayload([
      {'start': '2026-12-08T10:00:00', 'is_taken': true},
    ]);

    expect(await getSlots(), [
      TimeSlot(start: DateTime(2026, 12, 8, 10), isTaken: true),
    ]);
  });

  test('treats a slot without is_taken as free', () async {
    givenPayload([
      {'start': '2026-12-08T10:00:00'},
    ]);

    expect((await getSlots()).single.isTaken, isFalse);
  });

  test('converts a UTC start to the same instant in local time', () async {
    givenPayload([
      {'start': '2026-12-08T10:00:00Z'},
    ]);

    final start = (await getSlots()).single.start;

    expect(start.isUtc, isFalse);
    expect(start.isAtSameMomentAs(DateTime.utc(2026, 12, 8, 10)), isTrue);
  });

  test('reports a malformed payload as a BookingException', () {
    givenPayload([
      {'start': 'tomorrow morning'},
    ]);

    expect(
      getSlots(),
      throwsA(
        isA<BookingException>().having(
          (e) => e.cause,
          'cause',
          isA<FormatException>(),
        ),
      ),
    );
  });

  test('reports a wrongly typed field as a BookingException', () {
    givenPayload([
      {'start': '2026-12-08T10:00:00', 'is_taken': 'no'},
    ]);

    expect(getSlots(), throwsA(isA<BookingException>()));
  });

  test('reports a data source failure as a BookingException', () {
    when(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
        .thenThrow(Exception('offline'));

    expect(getSlots(), throwsA(isA<BookingException>()));
  });

  group('the sample data source', () {
    const sample = BookingRepositoryImpl(InMemoryBookingDataSource());

    test('matches the wire format and stays inside the range', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);

      expect(slots, isNotEmpty);
      expect(slots.any((slot) => !slot.isTaken), isTrue);
      for (final slot in slots) {
        expect(slot.start.isBefore(_from), isFalse);
        expect(slot.start.isBefore(_to), isTrue);
      }
    });

    test('is closed on Sundays', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);

      expect(
        slots.where((slot) => slot.start.weekday == DateTime.sunday),
        isEmpty,
      );
    });
  });
}
