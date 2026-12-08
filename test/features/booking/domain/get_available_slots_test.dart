import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/get_available_slots.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

/// A Tuesday, 08:45. With 30 minutes of notice the first bookable start is
/// 09:15, and the window ends at 09:15 one week later.
final _now = DateTime(2026, 12, 8, 8, 45);
final _earliest = DateTime(2026, 12, 8, 9, 15);
final _latest = DateTime(2026, 12, 15, 9, 15);

void main() {
  late _MockBookingRepository repository;
  late GetAvailableSlots getAvailableSlots;

  setUp(() {
    repository = _MockBookingRepository();
    getAvailableSlots = GetAvailableSlots(repository, now: () => _now);
  });

  void givenSlots(List<TimeSlot> slots) {
    when(
      () => repository.getSlots(
        any(),
        from: any(named: 'from'),
        to: any(named: 'to'),
      ),
    ).thenAnswer((_) async => slots);
  }

  test('asks for one week, starting after the lead time', () async {
    givenSlots(const []);

    await getAvailableSlots('svc-1');

    verify(() => repository.getSlots('svc-1', from: _earliest, to: _latest))
        .called(1);
  });

  test('returns free slots, earliest first', () async {
    final tuesdayTen = TimeSlot(start: DateTime(2026, 12, 8, 10));
    final wednesdayNine = TimeSlot(start: DateTime(2026, 12, 9, 9));
    givenSlots([wednesdayNine, tuesdayTen]);

    expect(await getAvailableSlots('svc-1'), [tuesdayTen, wednesdayNine]);
  });

  test('leaves out taken slots', () async {
    givenSlots([TimeSlot(start: DateTime(2026, 12, 8, 10), isTaken: true)]);

    expect(await getAvailableSlots('svc-1'), isEmpty);
  });

  test('leaves out slots that start within the lead time', () async {
    final tooSoon = TimeSlot(start: DateTime(2026, 12, 8, 9));
    final justInTime = TimeSlot(start: _earliest);
    givenSlots([tooSoon, justInTime]);

    expect(await getAvailableSlots('svc-1'), [justInTime]);
  });

  test('leaves out slots after the booking window', () async {
    final lastInWindow = TimeSlot(start: DateTime(2026, 12, 15, 9));
    final firstOutside = TimeSlot(start: _latest);
    givenSlots([lastInWindow, firstOutside]);

    expect(await getAvailableSlots('svc-1'), [lastInWindow]);
  });

  test('passes a schedule failure on', () {
    when(
      () => repository.getSlots(
        any(),
        from: any(named: 'from'),
        to: any(named: 'to'),
      ),
    ).thenThrow(const BookingException('boom'));

    expect(getAvailableSlots('svc-1'), throwsA(isA<BookingException>()));
  });
}
