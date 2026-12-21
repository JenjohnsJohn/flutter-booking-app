import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';
import 'core/di/service_locator.dart';
import 'features/booking/data/local/bookings_cache.dart';
import 'features/booking/data/local/slots_cache.dart';
import 'features/booking/data/sync/cancellation_store.dart';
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
    ),
    bookingsCache: await openBookingsCache(getApplicationCacheDirectory),
    catalogueCache: await openCatalogueCache(getApplicationCacheDirectory),
    slotsCache: await openSlotsCache(getApplicationCacheDirectory),
  );
  runApp(BookingApp(config: config));
}
