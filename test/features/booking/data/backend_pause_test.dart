import 'package:booking_app/features/booking/data/sync/backend_pause.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late BackendPause pause;

  setUp(() {
    now = DateTime(2026, 12, 24, 9);
    pause = BackendPause(now: () => now);
  });

  test('is off until a backend asks for it', () {
    expect(pause.remaining, isNull);
  });

  test('lasts as long as the backend asked, and says how much is left', () {
    expect(
      pause.start(const Duration(seconds: 30)),
      const Duration(seconds: 30),
    );
    expect(pause.remaining, const Duration(seconds: 30));

    now = now.add(const Duration(seconds: 29));
    expect(pause.remaining, const Duration(seconds: 1));

    now = now.add(const Duration(seconds: 1));
    expect(pause.remaining, isNull);
  });

  test('stays off once it is over', () {
    pause.start(const Duration(seconds: 30));
    now = now.add(const Duration(minutes: 1));
    expect(pause.remaining, isNull);

    // The clock goes back to a moment inside the old pause.
    now = now.subtract(const Duration(seconds: 50));
    expect(pause.remaining, isNull);
  });

  test('is cut at the longest pause', () {
    expect(pause.start(const Duration(days: 1)), BackendPause.longest);
    expect(pause.remaining, BackendPause.longest);

    now = now.add(BackendPause.longest);
    expect(pause.remaining, isNull);
  });

  test('a time of nothing, or less, is no pause', () {
    expect(pause.start(Duration.zero), Duration.zero);
    expect(pause.remaining, isNull);

    expect(pause.start(const Duration(seconds: -5)), Duration.zero);
    expect(pause.remaining, isNull);
  });

  test('the newest answer counts, a shorter one too', () {
    pause.start(const Duration(minutes: 10));
    now = now.add(const Duration(minutes: 1));

    pause.start(const Duration(seconds: 5));
    expect(pause.remaining, const Duration(seconds: 5));

    pause.start(const Duration(minutes: 3));
    expect(pause.remaining, const Duration(minutes: 3));
  });

  test('a clock that was set back does not make it longer than the '
      'longest pause', () {
    pause.start(const Duration(minutes: 10));

    now = now.subtract(const Duration(hours: 1));

    expect(pause.remaining, isNull);
    // And not on again when the clock is put right.
    now = now.add(const Duration(hours: 1));
    expect(pause.remaining, isNull);
  });

  test('the default clock is the real one', () {
    final real = BackendPause()..start(const Duration(minutes: 1));

    expect(real.remaining, isNotNull);
    expect(real.remaining, lessThanOrEqualTo(const Duration(minutes: 1)));
  });
}
