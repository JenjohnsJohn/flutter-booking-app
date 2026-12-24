import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/offline_note.dart';
import '../../../../l10n/l10n.dart';

/// Says above a list of free times that it is the copy kept on the device,
/// from when and why, and offers to ask the backend again. Information, not an
/// error: the times are there, and a time can still be picked - the
/// connection may be back by then, and the backend has the last word on a
/// booking either way.
class SavedSlotsNote extends StatelessWidget {
  const SavedSlotsNote({
    required this.savedAt,
    required this.onRetry,
    this.backendBusy = false,
    super.key,
  });

  /// When the times were last loaded from the backend.
  final DateTime savedAt;

  /// True when the copy is shown because the backend asked to be left
  /// alone; the note then says so instead of "No connection".
  final bool backendBusy;

  /// Null locks the button, for example while a request is running.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return OfflineNote.withRetry(
      text: backendBusy
          ? l10n.slotsSavedBusy(savedAt, savedAt)
          : l10n.slotsSaved(savedAt, savedAt),
      onRetry: onRetry,
    );
  }
}
