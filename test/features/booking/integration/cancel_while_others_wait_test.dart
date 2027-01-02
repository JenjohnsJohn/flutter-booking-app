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

// "My bookings" from the cubit down to the outbox: the real use cases,
// `BookingRepositoryImpl` and `CancellationOutbox` over a store in memory.
// Only the backend is a stand-in. The tests next door
// (`presentation/my_bookings_cancel_count_test.dart`) tell the cubit by
// hand what the outbox would say; here the outbox says it.

/// The backend: three bookings, and for each one what a request to cancel
/// it is answered with.
class _Backend implements BookingDataSource {
  final Map<String, Map<String, Object?>> bookings = {
    for (final booking in [_wash, _valet, _polish])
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

  @override
  Future<List<Map<String, Object?>>> fetchBookings() async {
    lists++;
    return [...bookings.values];
  }

  @override
  Future<void> cancelBooking(String bookingId) async {
    asked.add(bookingId);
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

/// The bookings that are left when the wash and the polish are gone.
const _valetOnly = ['bkg-2'];

void main() {
  late _Backend backend;
  late BookingRepositoryImpl repository;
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
    cubit = MyBookingsCubit(
      GetUpcomingBookings(repository, _NoCatalogue(), now: () => now),
      CancelBooking(repository, now: () => now),
      SendUnsentCancellations(repository),
      WatchUnsentCancellations(repository),
    );
    states = [];
    final subscription = cubit.stream.listen(states.add);
    addTearDown(() async {
      await subscription.cancel();
      await cubit.close();
    });
  });

  /// Opens "My bookings" and cancels the polish, which the backend
  /// answers with [why], [attempts] times in all, ten minutes apart. Ten
  /// more minutes pass afterwards unless [later] says otherwise, so the
  /// cancellation is due again. What was asked and listed so far is
  /// forgotten: the tests count from here.
  Future<void> polishWaits(
    Exception why, {
    int attempts = 1,
    Duration later = const Duration(minutes: 10),
  }) async {
    backend.refuses['bkg-3'] = why;
    await cubit.load();
    await cubit.cancel(_polish);
    await settled();
    for (var attempt = 2; attempt <= attempts; attempt++) {
      now = now.add(const Duration(minutes: 10));
      await repository.sendUnsentCancellations();
      await settled();
    }
    now = now.add(later);
    expect(listed(states.last), ['bkg-1', 'bkg-2']);
    expect(shown().unsentCancellations, 1);
    states.clear();
    backend.asked.clear();
    backend.lists = 0;
  }

  Future<void> cancelWash() async {
    await cubit.cancel(_wash);
    await settled();
  }

  group('without a connection', () {
    test('the second cancellation waits with the first, and the flush '
        'ends at the first request that does not get through', () async {
      await polishWaits(const BackendUnreachable());
      backend.refuses['bkg-1'] = const BackendUnreachable();

      await cancelWash();

      expect(states, hasLength(2));
      expect(listed(shown()), _valetOnly);
      expect(shown().unsentCancellations, 2);
      expect(shown().unsentBackendBusy, isFalse);
      expect(backend.asked, ['bkg-3']);
      expect(backend.lists, 0);
    });

    test('back online, the next cancellation takes the one that waited '
        'with it: nothing waits, in one state', () async {
      await polishWaits(const BackendUnreachable());
      backend.refuses.clear();

      await cancelWash();

      expect(backend.asked, ['bkg-3', 'bkg-1']);
      expect(backend.bookings.keys, _valetOnly);
      // No state in between says that something waits.
      expect([
        for (final state in states.skip(1))
          (state as MyBookingsLoaded).unsentCancellations,
      ], everyElement(0));
      expect(listed(shown()), _valetOnly);
      // The number went down, so the list was asked for once more.
      expect(backend.lists, 1);
    });
  });

  group('the one that waited fails for the last time', () {
    const lastButOne = CancellationOutbox.maxAttempts - 1;

    test('and the new one goes through: nothing waits and the booking '
        'is back', () async {
      await polishWaits(Exception('500'), attempts: lastButOne);

      await cancelWash();

      expect(backend.asked, ['bkg-3', 'bkg-1']);
      expect(listed(shown()), ['bkg-2', 'bkg-3']);
      expect(shown().unsentCancellations, 0);
      expect(backend.lists, 1);
      expect(backend.bookings.keys, ['bkg-2', 'bkg-3']);
    });

    test('and the new one fails too: one waits, not two', () async {
      await polishWaits(Exception('500'), attempts: lastButOne);
      backend.refuses['bkg-1'] = Exception('500');

      await cancelWash();

      expect([
        for (final state in states)
          (state as MyBookingsLoaded).unsentCancellations,
      ], everyElement(1));
      expect(listed(shown()), ['bkg-2', 'bkg-3']);
      expect(shown().unsentBackendBusy, isFalse);
    });

    test('and the new one does not reach the backend: one waits', () async {
      await polishWaits(Exception('500'), attempts: lastButOne);
      backend.refuses['bkg-1'] = const BackendUnreachable();

      await cancelWash();

      expect(listed(shown()), ['bkg-2', 'bkg-3']);
      expect(shown().unsentCancellations, 1);
    });

    test('the booking that is back has no note yet: the attempt inside '
        'a cancellation does not say which one it gave up', () async {
      await polishWaits(Exception('500'), attempts: lastButOne);

      await cancelWash();

      expect(listed(shown()), contains('bkg-3'));
      expect(shown().notCancelled, isEmpty);
    });

    test('it can be cancelled once more', () async {
      await polishWaits(Exception('500'), attempts: lastButOne);
      await cancelWash();
      backend.refuses.clear();

      await cubit.cancel(_polish);
      await settled();

      expect(listed(shown()), _valetOnly);
      expect(shown().unsentCancellations, 0);
      expect(backend.bookings.keys, _valetOnly);
    });
  });

  test('the one that waited fails again, not for the last time: it goes '
      'on waiting and the list is not asked for', () async {
    await polishWaits(Exception('500'), attempts: 3);

    await cancelWash();

    expect(backend.asked, ['bkg-3', 'bkg-1']);
    expect(states, hasLength(2));
    expect(listed(shown()), _valetOnly);
    expect(shown().unsentCancellations, 1);
    expect(backend.lists, 0);
  });

  group('a busy backend', () {
    const twoMinutes = Duration(minutes: 2);

    test('that sends the waiting cancellation away again is not asked '
        'for the new one in the same attempt', () async {
      await polishWaits(const BackendBusy(twoMinutes));

      await cancelWash();

      expect(backend.asked, ['bkg-3']);
      expect(listed(shown()), _valetOnly);
      expect(shown().unsentCancellations, 2);
      expect(shown().unsentBackendBusy, isTrue);
      expect(backend.bookings.keys, ['bkg-1', 'bkg-2', 'bkg-3']);
    });

    test('whose pause still runs is not asked at all', () async {
      await polishWaits(
        const BackendBusy(twoMinutes),
        later: const Duration(minutes: 1),
      );

      await cancelWash();

      expect(backend.asked, isEmpty);
      expect(shown().unsentCancellations, 2);
      expect(shown().unsentBackendBusy, isTrue);
    });

    test('gets both when the pause is over and "Try again" is '
        'tapped', () async {
      await polishWaits(const BackendBusy(twoMinutes));
      await cancelWash();
      backend.asked.clear();
      backend.refuses.clear();
      now = now.add(twoMinutes);

      await cubit.sendUnsent();
      await settled();

      expect(backend.asked, unorderedEquals(['bkg-3', 'bkg-1']));
      expect(listed(shown()), _valetOnly);
      expect(shown().unsentCancellations, 0);
      expect(shown().unsentBackendBusy, isFalse);
      expect(backend.bookings.keys, _valetOnly);
    });
  });
}
