import 'package:material_ui/material_ui.dart';

/// What a page shows in place of its content: nothing to list, a load that
/// failed, or how an action ended. A sentence in the middle of the page,
/// with at most one button for the one thing the customer can do next.
///
/// One widget for every such message, so they look the same and all of
/// them cope with large text: when the message is taller than the space it
/// has, it scrolls instead of being cut off.
class PageMessage extends StatelessWidget {
  const PageMessage({
    required this.text,
    this.icon,
    this.detail,
    this.actionLabel,
    this.onAction,
    this.scrolls = true,
    this.onRefresh,
    super.key,
  }) : assert(
         onRefresh == null || scrolls,
         'A message that can be pulled down does the scrolling itself.',
       );

  /// The whole sentence, already in the language of the app.
  final String text;

  /// Shown above the sentence. Decoration: a screen reader skips it.
  final IconData? icon;

  /// A second line that stands out, for example the time of a booking.
  final String? detail;

  /// The text of the button; without it there is no button.
  final String? actionLabel;

  final VoidCallback? onAction;

  /// False where the message already sits inside something that scrolls,
  /// for example below a note in a list. It then takes the height it needs.
  final bool scrolls;

  /// With it the message can be pulled down like a list, and the indicator
  /// turns until the future completes. For a page whose content may have
  /// arrived meanwhile ("nothing to list"), not for one that reports how
  /// an action ended.
  ///
  /// The message then fills the space it has, so that a pull works
  /// anywhere on the page and not only on the sentence.
  final RefreshCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Column(
      mainAxisSize: .min,
      children: [
        if (icon case final icon?) ...[
          ExcludeSemantics(
            child: Icon(icon, size: 48, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 16),
        ],
        Text(text, textAlign: .center),
        if (detail case final detail?) ...[
          const SizedBox(height: 8),
          Text(detail, textAlign: .center, style: theme.textTheme.titleMedium),
        ],
        if (actionLabel case final label?) ...[
          const SizedBox(height: 16),
          FilledButton(onPressed: onAction, child: Text(label)),
        ],
      ],
    );
    const padding = EdgeInsets.all(24);
    final onRefresh = this.onRefresh;
    if (onRefresh == null) {
      return Center(
        child: scrolls
            ? SingleChildScrollView(padding: padding, child: content)
            : Padding(padding: padding, child: content),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          // A short message does not scroll by itself, and what does not
          // scroll cannot be pulled.
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            // At least as tall as the page: the sentence stays in the
            // middle, and a long one still scrolls.
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(padding: padding, child: content),
            ),
          ),
        ),
      ),
    );
  }
}
