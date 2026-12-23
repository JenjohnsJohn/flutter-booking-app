import 'package:material_ui/material_ui.dart';

/// The note a page shows when something the customer just tried did not go
/// through: a cancellation that came too late, a slot that was taken in the
/// meantime. The page stays usable below it.
///
/// One widget for every such note, so they look the same on each page and a
/// screen reader announces each of them once, as a live region. What is
/// merely saved or waiting is an `OfflineNote`, not this.
class ProblemNote extends StatelessWidget {
  const ProblemNote({
    required this.text,
    this.margin = defaultMargin,
    super.key,
  });

  /// The space around a note that stands above a list.
  static const EdgeInsets defaultMargin = .fromLTRB(16, 8, 16, 8);

  /// The whole sentence, already in the language of the app.
  final String text;

  /// The space around the note; pages with their own spacing pass theirs.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: margin,
        padding: const .all(12),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: .circular(8),
        ),
        child: Row(
          crossAxisAlignment: .start,
          children: [
            // So the note does not differ from an offline note by its
            // colour alone. The sentence says what went wrong, so the icon
            // is not announced.
            ExcludeSemantics(
              child: Icon(Icons.error_outline, color: colors.onErrorContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
