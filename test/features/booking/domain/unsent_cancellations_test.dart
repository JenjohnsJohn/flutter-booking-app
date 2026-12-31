import 'package:booking_app/features/booking/domain/entities/unsent_cancellations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('says how many wait and for what', () {
    const forConnection = UnsentCancellations(2);
    const forBackend = UnsentCancellations(2, backendBusy: true);

    expect(forConnection.count, 2);
    expect(forConnection.backendBusy, isFalse);
    expect(forBackend.count, 2);
    expect(forBackend.backendBusy, isTrue);
  });

  test('a busy backend holds nothing back when nothing waits', () {
    const nothing = UnsentCancellations(0, backendBusy: true);

    expect(nothing.backendBusy, isFalse);
    expect(nothing, UnsentCancellations.none);
  });

  test('none is a count of zero', () {
    expect(UnsentCancellations.none.count, 0);
    expect(UnsentCancellations.none.backendBusy, isFalse);
  });

  test('two are equal when count and reason are', () {
    expect(const UnsentCancellations(1), const UnsentCancellations(1));
    expect(const UnsentCancellations(1), isNot(const UnsentCancellations(2)));
    expect(
      const UnsentCancellations(1),
      isNot(const UnsentCancellations(1, backendBusy: true)),
    );
  });

  test('names the bookings whose cancellation was given up, apart from '
      'the ones that wait', () {
    const afterGivingUp = UnsentCancellations(1, gaveUp: {'bkg-7'});

    expect(afterGivingUp.gaveUp, {'bkg-7'});
    expect(afterGivingUp.count, 1);
    expect(const UnsentCancellations(1).gaveUp, isEmpty);
    expect(UnsentCancellations.none.gaveUp, isEmpty);
  });

  test('one that gave up is not equal to one that did not, or to one '
      'that gave up another booking', () {
    const gaveUp = UnsentCancellations(0, gaveUp: {'bkg-7'});

    expect(gaveUp, const UnsentCancellations(0, gaveUp: {'bkg-7'}));
    expect(gaveUp, isNot(UnsentCancellations.none));
    expect(gaveUp, isNot(const UnsentCancellations(0, gaveUp: {'bkg-8'})));
    expect(
      const UnsentCancellations(0, gaveUp: {'bkg-7', 'bkg-8'}),
      const UnsentCancellations(0, gaveUp: {'bkg-8', 'bkg-7'}),
    );
  });

  test('refuses a negative count', () {
    expect(() => UnsentCancellations(-1), throwsA(isA<AssertionError>()));
  });
}
