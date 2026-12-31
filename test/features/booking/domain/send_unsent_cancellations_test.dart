import 'package:booking_app/features/booking/domain/entities/unsent_cancellations.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/send_unsent_cancellations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

void main() {
  test(
    'returns how many cancellations are still waiting, and for what',
    () async {
      final repository = _MockBookingRepository();
      const waiting = UnsentCancellations(2, backendBusy: true);
      when(repository.sendUnsentCancellations).thenAnswer((_) async => waiting);

      expect(await SendUnsentCancellations(repository)(), waiting);
      verify(repository.sendUnsentCancellations).called(1);
    },
  );

  test('hands on which cancellations the attempt gave up', () async {
    final repository = _MockBookingRepository();
    const gaveUp = UnsentCancellations(1, gaveUp: {'bkg-7'});
    when(repository.sendUnsentCancellations).thenAnswer((_) async => gaveUp);

    final answer = await SendUnsentCancellations(repository)();

    expect(answer.gaveUp, {'bkg-7'});
    expect(answer.count, 1);
  });

  test('asks for the waiting time to be skipped only when told to', () async {
    final repository = _MockBookingRepository();
    when(
      () =>
          repository.sendUnsentCancellations(retryNow: any(named: 'retryNow')),
    ).thenAnswer((_) async => UnsentCancellations.none);

    await SendUnsentCancellations(repository)();
    await SendUnsentCancellations(repository)(retryNow: true);

    verifyInOrder([
      () => repository.sendUnsentCancellations(),
      () => repository.sendUnsentCancellations(retryNow: true),
    ]);
  });
}
