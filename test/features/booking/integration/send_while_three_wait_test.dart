import 'dart:async';

import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
import 'package:booking_app/features/booking/data/local/bookings_cache.dart';
import 'package:booking_app/features/booking/data/local/slots_cache.dart';
import 'package:booking_app/features/booking/data/repositories/booking_repository_impl.dart';
import 'package:booking_app/features/booking/data/sync/backend_pause.dart';
import 'package:booking_app/features/booking/data/sync/cancellation_outbox.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/usecases/cancel_booking.dart';
import 'package:booking_app/features/booking/domain/usecases/get_upcoming_bookings.dart';
import 'package:booking_app/features/booking/domain/usecases/send_unsent_cancellations.dart';
import 'package:booking_app/features/booking/domain/usecases/watch_unsent_cancellations.dart';
import 'package:booking_app/features/booking/presentation/cubit/my_bookings_cubit.dart';
import 'package:booking_app/features/catalogue/domain/entities/catalogue_snapshot.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:write_outbox/write_outbox.dart';

// Three cancellations wait on the device, and then they are sent: by
// "Try again" in the note about them, or because the app came back to
// the foreground. From the cubit down to the outbox, as in
// `cancel_while_others_wait_test.dart`: the real use cases,
// `BookingRepositoryImpl` and `CancellationOutbox` over a store in
// memory. Only the backend is a stand-in.

/// The backend: four bookings, and for each one what a request to cancel
/// it is answered with.
class _Backend implements BookingDataSource {
  final Map<String, Map<String, Object?>> bookings = {
    for (final booking in [_wash, _valet, _polish, _tyres])
      booking.id: {
        'id': booking.id,
        'service_id': booking.serviceId,
        'start': booking.start.toIso8601String(),
      },
  };

  /// What a request to cancel the booking with that id throws. Without an
  /// entry the booking is cancelled.
  final Map<String, Exception> refuses = {};

  /// Ids of the bookings a cancellation was sent for, in that order.
  final List<String> asked = [];

  /// How often the bookings were asked for.
  int lists = 0;

  /// Completed by the test to let the requests go on, while it is set.
  Completer<void>? hold;

  @override
  Future<List<Map<String, Object?>>> fetchBookings() async {
    lists++;
    return [...bookings.values];
  }

  @override
  Future<void> cancelBooking(String bookingId) async {
    asked.add(bookingId);
    await hold?.future;
    if (refuses[bookingId] case final refusal?) throw refusal;
    bookings.remove(bookingId);
  }

  @override
  Future<Map<String, Object?>> createBooking(
    String serviceId,
    DateTime start,
  ) => throw UnimplementedError();

  @override
  Future<List<Map<String, Object?>>> fetchSlots(
    String serviceId, {
    required DateTime from,
    required DateTime to,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, Object?>> rescheduleBooking(
    String bookingId,
    DateTime start,
  ) => throw UnimplementedError();
}

/// The names of the services are an extra these tests do without.
class _NoCatalogue implements CatalogueRepository {
  @override
  Future<CatalogueSnapshot> getServices() =>
      throw const CatalogueException('Not part of these tests');
}

final _wash = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 9, 10),
);
final _valet = Booking(
  id: 'bkg-2',
  serviceId: 'svc-2',
  start: DateTime(2026, 12, 10, 14),
);
final _polish = Booking(
  id: 'bkg-3',
  serviceId: 'svc-3',
  start: DateTime(2026, 12, 11, 9),
);
final _tyres = Booking(
  id: 'bkg-4',
  serviceId: 'svc-4',
  start: DateTime(2026, 12, 12, 16),
);

/// The one booking the customer keeps.
const _tyresOnly = ['bkg-4'];

const _offline = BackendUnreachable();

void main() {
  late _Backend backend;
  late BookingRepositoryImpl repository;
  late SendUnsentCancellations sendUnsentCancellations;
  late MyBookingsCubit cubit;
  late List<MyBookingsState> states;
  late DateTime now;

  Future<void> settled() async {
    // The number the outbox tells comes through two streams and a read
    // of the store; a quiet reload is a request behind that.
    for (var turn = 0; turn < 5; turn++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  MyBookingsLoaded shown() => states.last as MyBookingsLoaded;

  List<String> listed(MyBookingsState state) => [
    for (final upcoming in (state as MyBookingsLoaded).bookings)
      upcoming.booking.id,
  ];

  /// The number of waiting cancellations in every state since the three
  /// began to wait.
  List<int> numbers() => [
    for (final state in states) (state as MyBookingsLoaded).unsentCancellations,
  ];

  setUp(() {
    now = DateTime(2026, 12, 7, 9);
    backend = _Backend();
    // One pause for both, as the service locator wires it.
    final pause = BackendPause(now: () => now);
    repository = BookingRepositoryImpl(
      backend,
      CancellationOutbox(
        backend,
        store: InMemoryOutboxStore(),
        pause: pause,
        now: () => now,
      ),
      InMemoryBookingsCache(),
      InMemorySlotsCache(),
      pause,
      now: () => now,
    );
    sendUnsentCancellations = SendUnsentCancellations(repository);
    cubit = MyBookingsCubit(
      GetUpcomingBookings(repository, _NoCatalogue(), now: () => now),
      CancelBooking(repository, now: () => now),
      sendUnsentCancellations,
      WatchUnsentCancellations(repository),
    );
    states = [];
    final subscription = cubit.stream.listen(states.add);
    addTearDown(() async {
      await subscription.cancel();
      await cubit.close();
    });
  });

  /// What `main.dart` does when the app comes back to the foreground.
  /// Nobody waits for the answer there; the tests do, to know when to
  /// look.
  Future<void> comeBack() async {
    await sendUnsentCancellations(retryNow: true);
    await settled();
  }

  Future<void> tryAgain() async {
    await cubit.sendUnsent();
    await settled();
  }

  /// Opens "My bookings" and cancels the wash, the valet and the polish,
  /// in that order, without a connection. Ten minutes pass afterwards.
  ///
  /// With [valetFailed] the cancellation of the valet has reached the
  /// backend that many times before and was answered with an error each
  /// time, ten minutes apart; it is cancelled first then, so that nothing
  /// stands in front of it.
  ///
  /// What was asked and listed so far is forgotten: the tests count from
  /// here. The backend is reachable again and refuses nothing.
  Future<void> threeWait({int valetFailed = 0}) async {
    await cubit.load();
    if (valetFailed > 0) {
      backend.refuses['bkg-2'] = Exception('500');
      await cubit.cancel(_valet);
      await settled();
      for (var attempt = 2; attempt <= valetFailed; attempt++) {
        now = now.add(const Duration(minutes: 10));
        await repository.sendUnsentCancellations();
        await settled();
      }
    }
    for (final booking in [_wash, _valet, _polish]) {
      backend.refuses[booking.id] ??= _offline;
    }
    for (final booking in [_wash, if (valetFailed == 0) _valet, _polish]) {
      await cubit.cancel(booking);
      await settled();
    }
    now = now.add(const Duration(minutes: 10));
    expect(listed(states.last), _tyresOnly);
    expect(shown().unsentCancellations, 3);
    expect(shown().unsentBackendBusy, isFalse);
    states.clear();
    backend.asked.clear();
    backend.lists = 0;
    backend.refuses.clear();
  }

  group('"Try again" with three waiting', () {
    test('back online: all three are sent in the order they were '
        'cancelled, and the list is asked for once', () async {
      await threeWait();

      await tryAgain();

      expect(backend.asked, ['bkg-1', 'bkg-2', 'bkg-3']);
      expect(backend.bookings.keys, _tyresOnly);
      // "Sending", then the result. No number in between.
      expect(numbers(), [3, 0]);
      expect((states.first as MyBookingsLoaded).isSendingUnsent, isTrue);
      expect(shown().isSendingUnsent, isFalse);
      expect(listed(shown()), _tyresOnly);
      expect(shown().savedAt, isNull);
      expect(backend.lists, 1);
    });

    test('still offline: the first request ends the attempt, the other '
        'two are not sent and the list is not asked for', () async {
      await threeWait();
      backend.refuses['bkg-1'] = _offline;

      await tryAgain();

      expect(backend.asked, ['bkg-1']);
      expect(numbers(), [3, 3]);
      expect(shown().isSendingUnsent, isFalse);
      expect(shown().unsentBackendBusy, isFalse);
      expect(backend.lists, 0);
    });

    test('the connection goes after the first: one is sent, two wait, '
        'and a second tap sends those two', () async {
      await threeWait();
      backend.refuses['bkg-2'] = _offline;

      await tryAgain();

      expect(backend.asked, ['bkg-1', 'bkg-2']);
      expect(numbers(), [3, 2]);
      expect(listed(shown()), _tyresOnly);
      expect(backend.lists, 1);

      backend.refuses.clear();
      backend.asked.clear();
      await tryAgain();

      expect(backend.asked, ['bkg-2', 'bkg-3']);
      expect(shown().unsentCancellations, 0);
      expect(backend.bookings.keys, _tyresOnly);
    });

    test('the backend answers the second with "busy": the third is not '
        'sent, the note says busy, and the list is the copy', () async {
      await threeWait();
      backend.refuses['bkg-2'] = const BackendBusy(Duration(minutes: 2));

      await tryAgain();

      expect(backend.asked, ['bkg-1', 'bkg-2']);
      expect(numbers(), [3, 2]);
      expect(shown().unsentBackendBusy, isTrue);
      // One fewer waits, so the list is loaded again; the backend has
      // just asked to be left alone, so it is the copy on the device.
      expect(backend.lists, 0);
      expect(shown().savedAt, isNotNull);
      expect(shown().backendBusy, isTrue);
      expect(listed(shown()), _tyresOnly);
    });

    test('the second fails with an error: the third is sent all the '
        'same, and the one that failed waits for its turn', () async {
      await threeWait();
      backend.refuses['bkg-2'] = Exception('500');

      await tryAgain();

      expect(backend.asked, ['bkg-1', 'bkg-2', 'bkg-3']);
      expect(numbers(), [3, 1]);
      expect(shown().unsentBackendBusy, isFalse);
      expect(backend.bookings.keys, ['bkg-2', 'bkg-4']);

      // A second tap within the minute is an ordinary attempt, and the
      // waiting time of the one that failed is not over.
      backend.refuses.clear();
      backend.asked.clear();
      await tryAgain();

      expect(backend.asked, isEmpty);
      expect(shown().unsentCancellations, 1);

      now = now.add(CancellationOutbox.retryNowEvery);
      await tryAgain();

      expect(backend.asked, ['bkg-2']);
      expect(shown().unsentCancellations, 0);
      expect(backend.bookings.keys, _tyresOnly);
    });

    test('one of the three fails for the last time: the other two are '
        'sent, and its booking is back with the note', () async {
      await threeWait(valetFailed: CancellationOutbox.maxAttempts - 1);
      backend.refuses['bkg-2'] = Exception('500');

      await tryAgain();

      expect(backend.asked, ['bkg-2', 'bkg-1', 'bkg-3']);
      expect(numbers(), [3, 0]);
      expect(listed(shown()), ['bkg-2', 'bkg-4']);
      expect(shown().notCancelled, {'bkg-2'});
      expect(backend.lists, 1);
    });
  });

  group('coming back to the app with three waiting', () {
    test('back online: all three are sent, the number only goes down, '
        'and the list is asked for', () async {
      await threeWait();

      await comeBack();

      expect(backend.asked, ['bkg-1', 'bkg-2', 'bkg-3']);
      expect(backend.bookings.keys, _tyresOnly);
      final told = numbers();
      expect(told.last, 0);
      expect(told, [...told]..sort((a, b) => b.compareTo(a)));
      expect(listed(shown()), _tyresOnly);
      expect(shown().savedAt, isNull);
      expect(backend.lists, greaterThanOrEqualTo(1));
    });

    test('still offline: nothing on the screen changes', () async {
      await threeWait();
      backend.refuses['bkg-1'] = _offline;

      await comeBack();

      expect(backend.asked, ['bkg-1']);
      expect(states, isEmpty);
      expect(backend.lists, 0);
    });

    test('the backend answers the second with "busy": two wait and the '
        'third is not sent. The note does not say busy yet: the list was '
        'asked for when the first went through, before that '
        'answer', () async {
      await threeWait();
      backend.refuses['bkg-2'] = const BackendBusy(Duration(minutes: 2));

      await comeBack();

      expect(backend.asked, ['bkg-1', 'bkg-2']);
      expect(numbers(), [2]);
      expect(listed(shown()), _tyresOnly);
      expect(backend.lists, 1);
      // What is missing: the number is all the outbox tells the screen,
      // and it was 2 before the busy answer and is 2 after it.
      expect(shown().unsentBackendBusy, isFalse);

      // "Try again" finds out: nothing is sent while the pause runs.
      backend.asked.clear();
      await tryAgain();

      expect(backend.asked, isEmpty);
      expect(shown().unsentCancellations, 2);
      expect(shown().unsentBackendBusy, isTrue);
    });

    test('a second return within the minute does not skip the waiting '
        'time again', () async {
      await threeWait();
      backend.refuses['bkg-2'] = Exception('500');
      await comeBack();
      expect(shown().unsentCancellations, 1);
      backend.refuses.clear();
      backend.asked.clear();

      await comeBack();

      expect(backend.asked, isEmpty);
      expect(shown().unsentCancellations, 1);

      now = now.add(CancellationOutbox.retryNowEvery);
      await comeBack();

      expect(backend.asked, ['bkg-2']);
      expect(shown().unsentCancellations, 0);
    });

    test('one of the three fails for the last time: its booking is back, '
        'without a note yet, since nobody reads what that attempt gave '
        'up', () async {
      await threeWait(valetFailed: CancellationOutbox.maxAttempts - 1);
      backend.refuses['bkg-2'] = Exception('500');

      await comeBack();

      expect(shown().unsentCancellations, 0);
      expect(listed(shown()), ['bkg-2', 'bkg-4']);
      expect(shown().notCancelled, isEmpty);
    });
  });

  group('both at once', () {
    test('the app comes back while "Try again" is sending: no '
        'cancellation is sent twice', () async {
      await threeWait();
      backend.hold = Completer<void>();

      final tapped = cubit.sendUnsent();
      await settled();
      final back = sendUnsentCancellations(retryNow: true);
      await settled();
      expect(backend.asked, ['bkg-1']);
      backend.hold!.complete();
      backend.hold = null;
      await tapped;
      await back;
      await settled();

      expect(backend.asked, ['bkg-1', 'bkg-2', 'bkg-3']);
      expect(shown().unsentCancellations, 0);
      expect(shown().isSendingUnsent, isFalse);
      expect(listed(shown()), _tyresOnly);
    });

    test('"Try again" is tapped while the return to the app is sending: '
        'no cancellation is sent twice', () async {
      await threeWait();
      backend.hold = Completer<void>();

      final back = sendUnsentCancellations(retryNow: true);
      await settled();
      final tapped = cubit.sendUnsent();
      await settled();
      expect(backend.asked, ['bkg-1']);
      backend.hold!.complete();
      backend.hold = null;
      await back;
      await tapped;
      await settled();

      expect(backend.asked, ['bkg-1', 'bkg-2', 'bkg-3']);
      expect(shown().unsentCancellations, 0);
      expect(shown().isSendingUnsent, isFalse);
      expect(listed(shown()), _tyresOnly);
    });
  });
}
