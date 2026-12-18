import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';
import 'core/di/service_locator.dart';
import 'features/booking/data/sync/cancellation_store.dart';

Future<void> main() async {
  // The directory of the outbox file comes from a plugin.
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();
  configureDependencies(
    config,
    cancellationStore: await openCancellationStore(
      getApplicationSupportDirectory,
    ),
  );
  runApp(BookingApp(config: config));
}
