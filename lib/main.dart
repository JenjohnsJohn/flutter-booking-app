import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';

void main() {
  runApp(BookingApp(config: AppConfig.fromEnvironment()));
}
