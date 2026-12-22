import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/watch_unsent_cancellations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

void main() {
  test('passes on how many cancellations are waiting', () async {
    final repository = _MockBookingRepository();
    when(repository.watchUnsentCancellations)
        .thenAnswer((_) => Stream.fromIterable([2, 1, 0]));

    expect(await WatchUnsentCancellations(repository)().toList(), [2, 1, 0]);
  });
}
