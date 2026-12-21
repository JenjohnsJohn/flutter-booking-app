import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';

/// Says above a list of free times that it is the copy kept on the device,
/// from when, and offers to ask the backend again. Information, not an
/// error: the times are there, and a time can still be picked - the
/// connection may be back by then, and the backend has the last word on a
/// booking either way.
class SavedSlotsNote extends StatelessWidget {
  const SavedSlotsNote({
    required this.savedAt,
    required this.onRetry,
    super.key,
  });

  /// When the times were last loaded from the backend.
  final DateTime savedAt;

  /// Null locks the button, for example while a request is running.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const .fromLTRB(16, 12, 16, 0),
        padding: const .fromLTRB(12, 12, 12, 4),
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: .circular(8),
        ),
        child: Column(
          crossAxisAlignment: .end,
          children: [
            Row(
              crossAxisAlignment: .start,
              children: [
                Icon(Icons.cloud_off, color: colors.onSecondaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.slotsSaved(savedAt, savedAt),
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                ),
              ],
            ),
            TextButton(onPressed: onRetry, child: Text(l10n.actionRetry)),
          ],
        ),
      ),
    );
  }
}
