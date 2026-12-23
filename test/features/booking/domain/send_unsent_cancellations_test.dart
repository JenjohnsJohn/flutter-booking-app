import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/send_unsent_cancellations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

void main() {
  test('returns how many cancellations are still waiting', () async {
    final repository = _MockBookingRepository();
    when(repository.sendUnsentCancellations).thenAnswer((_) async => 2);

    expect(await SendUnsentCancellations(repository)(), 2);
    verify(repository.sendUnsentCancellations).called(1);
  });

  test('asks for the waiting time to be skipped only when told to', () async {
    final repository = _MockBookingRepository();
    when(
      () =>
          repository.sendUnsentCancellations(retryNow: any(named: 'retryNow')),
    ).thenAnswer((_) async => 0);

    await SendUnsentCancellations(repository)();
    await SendUnsentCancellations(repository)(retryNow: true);

    verifyInOrder([
      () => repository.sendUnsentCancellations(),
      () => repository.sendUnsentCancellations(retryNow: true),
    ]);
  });
}
