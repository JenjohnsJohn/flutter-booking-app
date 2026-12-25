import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';
import 'core/di/service_locator.dart';
import 'features/booking/data/local/bookings_cache.dart';
import 'features/booking/data/local/slots_cache.dart';
import 'features/booking/data/sync/cancellation_store.dart';
import 'features/booking/domain/usecases/send_unsent_cancellations.dart';
import 'features/catalogue/data/local/catalogue_cache.dart';

Future<void> main() async {
  // The directories of the outbox file and of the copies of the bookings,
  // the catalogue and the free times come from a plugin.
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();
  configureDependencies(
    config,
    cancellationStore: await openCancellationStore(
      getApplicationSupportDirectory,
      // Numbers and a path only; the lines themselves are in the copy.
      onDamaged: (recovery) => debugPrint(
        'Outbox file: ${recovery.unreadable.length} line(s) could not be '
        'read, ${recovery.kept} cancellation(s) kept. '
        'Copy: ${recovery.copy?.path}',
      ),
    ),
    bookingsCache: await openBookingsCache(getApplicationCacheDirectory),
    catalogueCache: await openCatalogueCache(getApplicationCacheDirectory),
    slotsCache: await openSlotsCache(getApplicationCacheDirectory),
  );
  runApp(
    BookingApp(
      config: config,
      // Does not throw, and nobody waits for it: a screen that shows the
      // number of unsent cancellations hears about the result by itself.
      // The customer may have left to switch the connection on, so a
      // cancellation that failed a moment ago does not wait for its turn.
      onResumed: () => unawaited(sl<SendUnsentCancellations>()(retryNow: true)),
    ),
  );
}
