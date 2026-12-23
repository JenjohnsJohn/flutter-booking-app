import 'package:material_ui/material_ui.dart';

/// Asks the customer before something is done that cannot be taken back
/// with one tap, and answers true only when they chose [confirmLabel].
///
/// [question] is the title, [detail] says what the answer is about (which
/// booking, which time). Leaving the dialog any other way - the other
/// button, a tap beside it, the back button - is a no.
///
/// One function for every such question, so they look the same and all of
/// them cope with large text: question and detail scroll when they are
/// taller than the screen, and the two buttons stay where they are.
Future<bool> askToConfirm(
  BuildContext context, {
  required String question,
  required String detail,
  required String confirmLabel,
  required String cancelLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      // Without this a detail of a few lines in a large font is cut off
      // on a small phone.
      scrollable: true,
      title: Text(question),
      content: Text(detail),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
