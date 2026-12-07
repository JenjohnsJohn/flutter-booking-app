import 'package:material_ui/material_ui.dart';

import '../../../app/config/app_config.dart';

/// Placeholder landing screen until the services catalogue is built.
class HomePage extends StatelessWidget {
  const HomePage({required this.config, super.key});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(config.appName)),
      body: Center(
        child: Padding(
          padding: const .all(24),
          child: Column(
            mainAxisSize: .min,
            children: [
              Icon(
                Icons.event_available,
                size: 64,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Book a service',
                style: theme.textTheme.headlineSmall,
                textAlign: .center,
              ),
              const SizedBox(height: 8),
              Text(
                'The services catalogue is on its way.',
                style: theme.textTheme.bodyMedium,
                textAlign: .center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
