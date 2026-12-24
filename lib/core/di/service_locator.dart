import 'package:get_it/get_it.dart';
import 'package:write_outbox/write_outbox.dart';

import '../../app/config/app_config.dart';
import '../../features/booking/data/datasources/booking_data_source.dart';
import '../../features/booking/data/local/bookings_cache.dart';
import '../../features/booking/data/local/slots_cache.dart';
import '../../features/booking/data/repositories/booking_repository_impl.dart';
import '../../features/booking/data/sync/backend_pause.dart';
import '../../features/booking/data/sync/cancellation_outbox.dart';
import '../../features/booking/domain/repositories/booking_repository.dart';
import '../../features/booking/domain/usecases/book_slot.dart';
import '../../features/booking/domain/usecases/cancel_booking.dart';
import '../../features/booking/domain/usecases/get_available_slots.dart';
import '../../features/booking/domain/usecases/get_upcoming_bookings.dart';
import '../../features/booking/domain/usecases/reschedule_booking.dart';
import '../../features/booking/domain/usecases/send_unsent_cancellations.dart';
import '../../features/booking/domain/usecases/watch_unsent_cancellations.dart';
import '../../features/booking/presentation/cubit/available_slots_cubit.dart';
import '../../features/booking/presentation/cubit/confirm_booking_cubit.dart';
import '../../features/booking/presentation/cubit/my_bookings_cubit.dart';
import '../../features/booking/presentation/cubit/reschedule_booking_cubit.dart';
import '../../features/catalogue/data/datasources/catalogue_data_source.dart';
import '../../features/catalogue/data/local/catalogue_cache.dart';
import '../../features/catalogue/data/repositories/catalogue_repository_impl.dart';
import '../../features/catalogue/domain/repositories/catalogue_repository.dart';
import '../../features/catalogue/domain/usecases/get_bookable_services.dart';
import '../../features/catalogue/domain/usecases/get_service_by_id.dart';
import '../../features/catalogue/presentation/cubit/catalogue_cubit.dart';
import '../../features/catalogue/presentation/cubit/service_details_cubit.dart';

/// The app's service locator. Only the composition root (this file,
/// `main.dart` and the router) may read from it; everything else gets
/// its dependencies through constructors.
final GetIt sl = GetIt.instance;

/// Registers the object graph. Called once from `main` before `runApp`.
///
/// Dependencies point inwards: presentation -> domain <- data.
///
/// [cancellationStore] is where unsent cancellations are kept. `main` passes
/// a file store so they survive a restart; without one they live in memory,
/// which is what tests want. The same goes for [bookingsCache],
/// [catalogueCache] and [slotsCache], the copies of the bookings, of the
/// catalogue and of the free times for the time without a connection.
void configureDependencies(
  AppConfig config, {
  OutboxStore? cancellationStore,
  BookingsCache? bookingsCache,
  CatalogueCache? catalogueCache,
  SlotsCache? slotsCache,
}) {
  sl
    ..registerSingleton<AppConfig>(config)
    // Data
    ..registerLazySingleton<CatalogueDataSource>(
      InMemoryCatalogueDataSource.new,
    )
    ..registerSingleton<CatalogueCache>(
      catalogueCache ?? InMemoryCatalogueCache(),
    )
    ..registerLazySingleton<CatalogueRepository>(
      () => CatalogueRepositoryImpl(sl(), sl()),
    )
    ..registerLazySingleton<BookingDataSource>(InMemoryBookingDataSource.new)
    ..registerSingleton<OutboxStore>(cancellationStore ?? InMemoryOutboxStore())
    // One pause for the outbox and the repository: a busy answer to either
    // holds both back.
    ..registerLazySingleton(BackendPause.new)
    ..registerLazySingleton(
      () => CancellationOutbox(sl(), store: sl(), pause: sl()),
    )
    ..registerSingleton<BookingsCache>(bookingsCache ?? InMemoryBookingsCache())
    ..registerSingleton<SlotsCache>(slotsCache ?? InMemorySlotsCache())
    ..registerLazySingleton<BookingRepository>(
      () => BookingRepositoryImpl(sl(), sl(), sl(), sl(), sl()),
    )
    // Domain
    ..registerFactory(() => GetBookableServices(sl()))
    ..registerFactory(() => GetServiceById(sl()))
    ..registerFactory(() => GetAvailableSlots(sl()))
    ..registerFactory(() => BookSlot(sl()))
    ..registerFactory(() => GetUpcomingBookings(sl(), sl()))
    ..registerFactory(() => CancelBooking(sl()))
    ..registerFactory(() => SendUnsentCancellations(sl()))
    ..registerFactory(() => WatchUnsentCancellations(sl()))
    ..registerFactory(() => RescheduleBooking(sl()))
    // Presentation
    ..registerFactory(() => CatalogueCubit(sl()))
    ..registerFactory(() => ServiceDetailsCubit(sl()))
    ..registerFactory(() => AvailableSlotsCubit(sl()))
    ..registerFactory(() => ConfirmBookingCubit(sl()))
    ..registerFactory(() => MyBookingsCubit(sl(), sl(), sl(), sl()))
    ..registerFactory(() => RescheduleBookingCubit(sl(), sl(), sl()));
}
