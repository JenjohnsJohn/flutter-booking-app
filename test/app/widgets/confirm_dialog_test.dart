import 'package:booking_app/app/widgets/confirm_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// Pumps a page with one button that asks and keeps every answer.
  Future<List<bool>> pump(
    WidgetTester tester, {
    String detail = 'Wash and cut\nTuesday, 2:30 PM',
  }) async {
    final answers = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => answers.add(
                await askToConfirm(
                  context,
                  question: 'Cancel this booking?',
                  detail: detail,
                  confirmLabel: 'Cancel booking',
                  cancelLabel: 'Keep booking',
                ),
              ),
              child: const Text('Ask'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    return answers;
  }

  testWidgets('shows the question, what it is about and both answers', (
    tester,
  ) async {
    final answers = await pump(tester);

    expect(find.text('Cancel this booking?'), findsOneWidget);
    expect(find.text('Wash and cut\nTuesday, 2:30 PM'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Cancel booking'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Keep booking'), findsOneWidget);
    expect(answers, isEmpty);
  });

  testWidgets('answers true for the confirming button', (tester) async {
    final answers = await pump(tester);

    await tester.tap(find.text('Cancel booking'));
    await tester.pumpAndSettle();

    expect(answers, [true]);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('answers false for the other button', (tester) async {
    final answers = await pump(tester);

    await tester.tap(find.text('Keep booking'));
    await tester.pumpAndSettle();

    expect(answers, [false]);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a tap beside the dialog is a no', (tester) async {
    final answers = await pump(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(answers, [false]);
  });

  testWidgets('the back button is a no', (tester) async {
    final answers = await pump(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(answers, [false]);
  });

  testWidgets('a detail taller than the screen scrolls and the buttons stay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final answers = await pump(
      tester,
      detail: List.filled(40, 'A line about the booking.').join('\n'),
    );

    // An overflow would have been reported as an error.
    expect(tester.takeException(), isNull);
    final dialog = tester.getRect(find.byType(AlertDialog));
    final confirm = tester.getRect(
      find.widgetWithText(FilledButton, 'Cancel booking'),
    );
    expect(confirm.bottom, lessThanOrEqualTo(dialog.bottom));
    expect(confirm.bottom, lessThanOrEqualTo(568));

    await tester.drag(find.text('Cancel this booking?'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Cancel this booking?')).top, lessThan(0));

    await tester.tap(find.text('Cancel booking'));
    await tester.pumpAndSettle();
    expect(answers, [true]);
  });

  group('two long labels in a very large font on a small phone', () {
    /// Pumps a page that asks at once, in German-sized words and with the
    /// text three times as large.
    Future<List<bool>> pumpLarge(WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final answers = <bool>[];
      await tester.pumpWidget(
        MediaQuery.withClampedTextScaling(
          minScaleFactor: 3,
          maxScaleFactor: 3,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async => answers.add(
                    await askToConfirm(
                      context,
                      question: 'Diese Buchung stornieren?',
                      detail: 'Waschen und Schneiden\nDienstag, 14:30',
                      confirmLabel: 'Buchung stornieren',
                      cancelLabel: 'Buchung behalten',
                    ),
                  ),
                  child: const Text('?'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('?'));
      await tester.pumpAndSettle();
      return answers;
    }

    testWidgets('the dialog stays on the screen', (tester) async {
      await pumpLarge(tester);

      // An overflow would have been reported as an error.
      expect(tester.takeException(), isNull);
      final dialog = tester.getRect(find.byType(AlertDialog));
      expect(dialog.top, greaterThanOrEqualTo(0));
      expect(dialog.bottom, lessThanOrEqualTo(568));
    });

    testWidgets('the buttons take two fifths of the screen at most', (
      tester,
    ) async {
      await pumpLarge(tester);

      final buttons = tester.getRect(
        find.ancestor(
          of: find.byType(FilledButton),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(buttons.height, lessThan(568 * 0.4 + 0.01));
      // So the question keeps some room above them.
      final question = find.text('Diese Buchung stornieren?');
      expect(tester.getRect(question).top, lessThan(buttons.top));
    });

    testWidgets('the confirming button can be scrolled to and tapped', (
      tester,
    ) async {
      final answers = await pumpLarge(tester);

      final confirm = find.widgetWithText(FilledButton, 'Buchung stornieren');
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      expect(answers, [true]);
    });

    testWidgets('the other button is a no', (tester) async {
      final answers = await pumpLarge(tester);

      final keep = find.widgetWithText(TextButton, 'Buchung behalten');
      await tester.ensureVisible(keep);
      await tester.pumpAndSettle();
      await tester.tap(keep);
      await tester.pumpAndSettle();

      expect(answers, [false]);
    });
  });

  testWidgets('in the usual font the buttons are not cut and do not scroll', (
    tester,
  ) async {
    await pump(tester);

    final buttons = find.ancestor(
      of: find.byType(FilledButton),
      matching: find.byType(SingleChildScrollView),
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: buttons, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.maxScrollExtent, 0);
    // Side by side, the confirming one last.
    final keep = tester.getRect(
      find.widgetWithText(TextButton, 'Keep booking'),
    );
    final confirm = tester.getRect(
      find.widgetWithText(FilledButton, 'Cancel booking'),
    );
    expect(keep.right, lessThanOrEqualTo(confirm.left));
    expect(keep.center.dy, confirm.center.dy);
  });
}
