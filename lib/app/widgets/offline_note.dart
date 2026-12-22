import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

/// The note a page shows when what is on screen comes from the device and
/// not from the backend just now: a saved copy of a list, or changes that
/// wait to be sent. Information, not an error - the content is there and
/// can be used.
///
/// One widget for every such note, so they look and behave the same and a
/// screen reader announces each of them once, as a live region.
class OfflineNote extends StatelessWidget {
  /// A note without an action, for things that settle by themselves.
  const OfflineNote({
    required this.text,
    this.margin = defaultMargin,
    super.key,
  }) : _hasRetry = false,
       onRetry = null;

  /// A note with a "Try again" button below the text. A null [onRetry]
  /// keeps the button in place but locks it, for example while another
  /// request runs whose result a reload would drop.
  const OfflineNote.withRetry({
    required this.text,
    required this.onRetry,
    this.margin = defaultMargin,
    super.key,
  }) : _hasRetry = true;

  /// The space around a note that stands above a list.
  static const EdgeInsets defaultMargin = .fromLTRB(16, 12, 16, 0);

  /// The whole sentence, already in the language of the app.
  final String text;

  /// Only read by [OfflineNote.withRetry].
  final VoidCallback? onRetry;

  /// The space around the note; pages with their own padding pass less.
  final EdgeInsets margin;

  final bool _hasRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final message = Row(
      crossAxisAlignment: .start,
      children: [
        // Decoration: the sentence says the same, so it is not announced.
        ExcludeSemantics(
          child: Icon(Icons.cloud_off, color: colors.onSecondaryContainer),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: colors.onSecondaryContainer),
          ),
        ),
      ],
    );
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: margin,
        // The button brings its own space below the text.
        padding: _hasRetry ? const .fromLTRB(12, 12, 12, 4) : const .all(12),
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: .circular(8),
        ),
        child: _hasRetry
            ? Column(
                crossAxisAlignment: .end,
                children: [
                  message,
                  TextButton(
                    onPressed: onRetry,
                    child: Text(context.l10n.actionRetry),
                  ),
                ],
              )
            : message,
      ),
    );
  }
}
