import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/offline_note.dart';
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
    return OfflineNote.withRetry(
      text: context.l10n.slotsSaved(savedAt, savedAt),
      onRetry: onRetry,
    );
  }
}
