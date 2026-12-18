import 'dart:io';

import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
import 'package:booking_app/features/booking/data/sync/cancellation_outbox.dart';
import 'package:booking_app/features/booking/data/sync/cancellation_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:write_outbox/write_outbox.dart';

class _MockBookingDataSource extends Mock implements BookingDataSource {}

void main() {
  late Directory directory;
  late _MockBookingDataSource dataSource;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('cancellation_store_test');
    addTearDown(() => directory.deleteSync(recursive: true));
    dataSource = _MockBookingDataSource();
  });

  File outboxFile() => File('${directory.path}/outbox/cancellations.jsonl');

  /// What the app does at every start: open the store, build the outbox.
  Future<CancellationOutbox> startApp() async => CancellationOutbox(
    dataSource,
    store: await openCancellationStore(() async => directory),
  );

  void givenNoConnection() {
    when(() => dataSource.cancelBooking(any()))
        .thenThrow(const SocketException('offline'));
  }

  void givenConnection() {
    when(() => dataSource.cancelBooking(any())).thenAnswer((_) async {});
  }

  test(
    'starts empty and writes nothing before the first cancellation',
    () async {
      final outbox = await startApp();

      expect(await outbox.pendingBookingIds(), isEmpty);
      expect(directory.listSync(), isEmpty);
    },
  );

  test('an unsent cancellation is still waiting after a restart', () async {
    givenNoConnection();
    final beforeRestart = await startApp();
    await beforeRestart.add('bkg-7');
    await beforeRestart.flush();

    final afterRestart = await startApp();

    expect(await afterRestart.pendingBookingIds(), {'bkg-7'});
    expect(outboxFile().existsSync(), isTrue);
  });

  test('a cancellation kept before a restart is sent after it', () async {
    givenNoConnection();
    final beforeRestart = await startApp();
    await beforeRestart.add('bkg-7');
    await beforeRestart.flush();

    givenConnection();
    // The first attempt failed a moment ago; a little later it is due again.
    final afterRestart = CancellationOutbox(
      dataSource,
      store: await openCancellationStore(() async => directory),
      now: () => DateTime.now().add(const Duration(days: 1)),
    );
    await afterRestart.flush();

    expect(await afterRestart.pendingBookingIds(), isEmpty);
    verify(() => dataSource.cancelBooking('bkg-7')).called(2);
  });

  test('a cancellation that was sent is not there after a restart', () async {
    givenConnection();
    final beforeRestart = await startApp();
    await beforeRestart.add('bkg-7');
    await beforeRestart.flush();

    final afterRestart = await startApp();
    await afterRestart.flush();

    expect(await afterRestart.pendingBookingIds(), isEmpty);
    verify(() => dataSource.cancelBooking('bkg-7')).called(1);
  });

  group('a file that cannot be read', () {
    const damaged = 'not an outbox\n';

    setUp(() {
      outboxFile()
        ..createSync(recursive: true)
        ..writeAsStringSync(damaged);
    });

    test('is moved aside and kept', () async {
      await startApp();

      final aside = File('${outboxFile().path}.damaged');
      expect(aside.readAsStringSync(), damaged);
      expect(outboxFile().existsSync(), isFalse);
    });

    test('does not stand in the way of new cancellations', () async {
      givenNoConnection();
      final outbox = await startApp();
      expect(await outbox.pendingBookingIds(), isEmpty);

      await outbox.add('bkg-8');
      await outbox.flush();

      expect(await (await startApp()).pendingBookingIds(), {'bkg-8'});
    });
  });

  test('keeps cancellations in memory when there is no directory', () async {
    givenNoConnection();
    final store = await openCancellationStore(
      () => throw Exception('no directory on this device'),
    );
    final outbox = CancellationOutbox(dataSource, store: store);

    await outbox.add('bkg-7');
    await outbox.flush();

    expect(store, isA<InMemoryOutboxStore>());
    expect(await outbox.pendingBookingIds(), {'bkg-7'});
  });
}
