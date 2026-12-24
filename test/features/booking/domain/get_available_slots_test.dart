import 'package:booking_app/features/booking/domain/entities/slots_snapshot.dart';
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

  void givenSlots(
    List<TimeSlot> slots, {
    DateTime? savedAt,
    bool backendBusy = false,
  }) {
    when(
      () => repository.getSlots(
        any(),
        from: any(named: 'from'),
        to: any(named: 'to'),
      ),
    ).thenAnswer(
      (_) async =>
          SlotsSnapshot(slots, savedAt: savedAt, backendBusy: backendBusy),
    );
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

    expect((await getAvailableSlots('svc-1')).slots, [
      tuesdayTen,
      wednesdayNine,
    ]);
  });

  test('leaves out taken slots', () async {
    givenSlots([TimeSlot(start: DateTime(2026, 12, 8, 10), isTaken: true)]);

    expect((await getAvailableSlots('svc-1')).slots, isEmpty);
  });

  test('leaves out slots that start within the lead time', () async {
    final tooSoon = TimeSlot(start: DateTime(2026, 12, 8, 9));
    final justInTime = TimeSlot(start: _earliest);
    givenSlots([tooSoon, justInTime]);

    expect((await getAvailableSlots('svc-1')).slots, [justInTime]);
  });

  test('leaves out slots after the booking window', () async {
    final lastInWindow = TimeSlot(start: DateTime(2026, 12, 15, 9));
    final firstOutside = TimeSlot(start: _latest);
    givenSlots([lastInWindow, firstOutside]);

    expect((await getAvailableSlots('svc-1')).slots, [lastInWindow]);
  });

  test('says so when the times are fresh', () async {
    givenSlots([TimeSlot(start: DateTime(2026, 12, 8, 10))]);

    expect((await getAvailableSlots('svc-1')).savedAt, isNull);
  });

  test('applies the same rule to a copy and says from when it is', () async {
    // Loaded on Monday evening and shown on Tuesday morning without a
    // connection: Monday's times and the one at 09:00 have passed.
    final savedAt = DateTime(2026, 12, 7, 18, 5);
    final tuesdayTen = TimeSlot(start: DateTime(2026, 12, 8, 10));
    givenSlots([
      TimeSlot(start: DateTime(2026, 12, 7, 19)),
      TimeSlot(start: DateTime(2026, 12, 8, 9)),
      TimeSlot(start: DateTime(2026, 12, 8, 11), isTaken: true),
      tuesdayTen,
    ], savedAt: savedAt);

    expect(
      await getAvailableSlots('svc-1'),
      SlotsSnapshot([tuesdayTen], savedAt: savedAt),
    );
  });

  test(
    'passes on that the copy is shown because the backend is busy',
    () async {
      final savedAt = DateTime(2026, 12, 7, 18, 5);
      final tuesdayTen = TimeSlot(start: DateTime(2026, 12, 8, 10));
      givenSlots([tuesdayTen], savedAt: savedAt, backendBusy: true);

      expect(
        await getAvailableSlots('svc-1'),
        SlotsSnapshot([tuesdayTen], savedAt: savedAt, backendBusy: true),
      );
    },
  );

  test('a snapshot cannot say "busy" without a copy', () {
    expect(
      () => SlotsSnapshot(const [], backendBusy: true),
      throwsA(isA<AssertionError>()),
    );
  });

  test('two snapshots that differ only in the reason are not equal', () {
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    expect(
      SlotsSnapshot(const [], savedAt: savedAt, backendBusy: true),
      isNot(SlotsSnapshot(const [], savedAt: savedAt)),
    );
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
