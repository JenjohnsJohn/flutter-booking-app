import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';
import 'core/di/service_locator.dart';

void main() {
  final config = AppConfig.fromEnvironment();
  configureDependencies(config);
  runApp(BookingApp(config: config));
}
