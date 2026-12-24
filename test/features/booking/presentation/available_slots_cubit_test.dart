import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/slots_snapshot.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/get_available_slots.dart';
import 'package:booking_app/features/booking/presentation/cubit/available_slots_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetAvailableSlots extends Mock implements GetAvailableSlots {}

final _slots = [TimeSlot(start: DateTime(2026, 12, 8, 10))];

void main() {
  late _MockGetAvailableSlots getAvailableSlots;

  setUp(() => getAvailableSlots = _MockGetAvailableSlots());

  test('starts in the loading state', () {
    expect(
      AvailableSlotsCubit(getAvailableSlots).state,
      const AvailableSlotsLoading(),
    );
  });

  blocTest<AvailableSlotsCubit, AvailableSlotsState>(
    'emits the free slots of the service',
    setUp: () =>
        when(() => getAvailableSlots('svc-1'))
            .thenAnswer((_) async => SlotsSnapshot(_slots)),
    build: () => AvailableSlotsCubit(getAvailableSlots),
    act: (cubit) => cubit.load('svc-1'),
    expect: () => [const AvailableSlotsLoading(), AvailableSlotsLoaded(_slots)],
  );

  blocTest<AvailableSlotsCubit, AvailableSlotsState>(
    'passes on from when the times are when there was no connection',
    setUp: () => when(() => getAvailableSlots('svc-1')).thenAnswer(
      (_) async => SlotsSnapshot(_slots, savedAt: DateTime(2026, 12, 7, 18, 5)),
    ),
    build: () => AvailableSlotsCubit(getAvailableSlots),
    act: (cubit) => cubit.load('svc-1'),
    expect: () => [
      const AvailableSlotsLoading(),
      AvailableSlotsLoaded(_slots, savedAt: DateTime(2026, 12, 7, 18, 5)),
    ],
  );

  blocTest<AvailableSlotsCubit, AvailableSlotsState>(
    'passes on that the times are a copy because the backend is busy',
    setUp: () => when(() => getAvailableSlots('svc-1')).thenAnswer(
      (_) async => SlotsSnapshot(
        _slots,
        savedAt: DateTime(2026, 12, 7, 18, 5),
        backendBusy: true,
      ),
    ),
    build: () => AvailableSlotsCubit(getAvailableSlots),
    act: (cubit) => cubit.load('svc-1'),
    expect: () => [
      const AvailableSlotsLoading(),
      AvailableSlotsLoaded(
        _slots,
        savedAt: DateTime(2026, 12, 7, 18, 5),
        backendBusy: true,
      ),
    ],
  );

  test('two loaded states that differ only in the reason are not equal', () {
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    expect(
      AvailableSlotsLoaded(_slots, savedAt: savedAt, backendBusy: true),
      isNot(AvailableSlotsLoaded(_slots, savedAt: savedAt)),
    );
  });

  blocTest<AvailableSlotsCubit, AvailableSlotsState>(
    'emits a failure when the schedule cannot be loaded',
    setUp: () =>
        when(() => getAvailableSlots('svc-1'))
            .thenThrow(const BookingException('boom')),
    build: () => AvailableSlotsCubit(getAvailableSlots),
    act: (cubit) => cubit.load('svc-1'),
    expect: () => const [AvailableSlotsLoading(), AvailableSlotsFailure()],
  );

  blocTest<AvailableSlotsCubit, AvailableSlotsState>(
    'recovers when load is called again after a failure',
    setUp: () {
      var calls = 0;
      when(() => getAvailableSlots('svc-1')).thenAnswer((_) async {
        if (calls++ == 0) throw const BookingException('boom');
        return SlotsSnapshot(_slots);
      });
    },
    build: () => AvailableSlotsCubit(getAvailableSlots),
    act: (cubit) async {
      await cubit.load('svc-1');
      await cubit.load('svc-1');
    },
    expect: () => [
      const AvailableSlotsLoading(),
      const AvailableSlotsFailure(),
      const AvailableSlotsLoading(),
      AvailableSlotsLoaded(_slots),
    ],
  );
}
