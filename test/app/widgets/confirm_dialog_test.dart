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
}
