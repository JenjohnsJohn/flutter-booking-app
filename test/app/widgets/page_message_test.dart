import 'package:booking_app/app/widgets/page_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

  testWidgets('shows the sentence alone when nothing else is given', (
    tester,
  ) async {
    await pump(tester, const PageMessage(text: 'Nothing here.'));

    expect(find.text('Nothing here.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('shows detail and a button that reports the tap', (tester) async {
    var taps = 0;
    await pump(
      tester,
      PageMessage(
        text: 'Moved.',
        detail: 'Tuesday, 2:30 PM',
        actionLabel: 'Done',
        onAction: () => taps++,
      ),
    );

    expect(find.text('Tuesday, 2:30 PM'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    expect(taps, 1);
  });

  testWidgets('a screen reader hears the sentence, not the icon', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      const PageMessage(text: 'Moved.', icon: Icons.check_circle_outline),
    );

    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(find.bySemanticsLabel('Moved.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ExcludeSemantics),
        matching: find.byIcon(Icons.check_circle_outline),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('sits in the middle while it fits', (tester) async {
    await pump(tester, const PageMessage(text: 'Nothing here.'));

    final page = tester.getCenter(find.byType(PageMessage));
    final text = tester.getCenter(find.text('Nothing here.'));
    expect(text.dx, moreOrLessEquals(page.dx, epsilon: 1));
    expect(text.dy, moreOrLessEquals(page.dy, epsilon: 1));
  });

  testWidgets('scrolls to its button when it is taller than the space', (
    tester,
  ) async {
    var taps = 0;
    await pump(
      tester,
      SizedBox(
        height: 120,
        child: PageMessage(
          text: 'A sentence\nover\nmany\nlines\nthat\ndoes\nnot\nfit.',
          actionLabel: 'Try again',
          onAction: () => taps++,
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Try again'));
    await tester.pump();
    await tester.tap(find.text('Try again'));
    expect(taps, 1);
  });

  testWidgets('does not scroll by itself inside something that scrolls', (
    tester,
  ) async {
    await pump(
      tester,
      const CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: PageMessage(text: 'Nothing here.', scrolls: false),
          ),
        ],
      ),
    );

    expect(
      find.descendant(
        of: find.byType(PageMessage),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    expect(find.text('Nothing here.'), findsOneWidget);
  });
}
