import 'dart:async';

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

  group('with onRefresh', () {
    late Completer<void> refreshed;
    late int refreshes;

    Future<void> pumpMessage(
      WidgetTester tester, {
      String text = 'Nothing here.',
      double? height,
      VoidCallback? onAction,
    }) {
      // Made here and not in setUp: a future completes in the zone it was
      // made in, and only the test body runs in the zone the tester pumps.
      refreshed = Completer<void>();
      refreshes = 0;
      return pump(
        tester,
        SizedBox(
          height: height,
          child: PageMessage(
            text: text,
            actionLabel: 'Browse',
            onAction: onAction ?? () {},
            onRefresh: () {
              refreshes++;
              return refreshed.future;
            },
          ),
        ),
      );
    }

    Future<void> pullAt(WidgetTester tester, Offset start) async {
      await tester.dragFrom(start, const Offset(0, 300));
      // Not pumpAndSettle: the indicator turns until the future completes.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('a pull on the sentence asks once, and the indicator turns '
        'until the answer is there', (tester) async {
      await pumpMessage(tester);

      await pullAt(tester, tester.getCenter(find.text('Nothing here.')));

      expect(refreshes, 1);
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      expect(find.text('Nothing here.'), findsOneWidget);

      refreshed.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('a pull on the empty part of the page asks too', (
      tester,
    ) async {
      await pumpMessage(tester);
      final page = tester.getRect(find.byType(PageMessage));
      final sentence = tester.getRect(find.text('Nothing here.'));
      // Well above the sentence, where nothing is drawn.
      final start = Offset(page.center.dx, page.top + 40);
      expect(start.dy, lessThan(sentence.top - 40));

      await pullAt(tester, start);

      expect(refreshes, 1);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('a short pull does not ask', (tester) async {
      await pumpMessage(tester);

      await tester.drag(find.text('Nothing here.'), const Offset(0, 20));
      await tester.pumpAndSettle();

      expect(refreshes, 0);
    });

    testWidgets('a pull upwards does not ask', (tester) async {
      await pumpMessage(tester);

      await tester.drag(find.text('Nothing here.'), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(refreshes, 0);
    });

    testWidgets('still sits in the middle while it fits', (tester) async {
      await pumpMessage(tester);

      final page = tester.getRect(find.byType(PageMessage));
      final sentence = tester.getRect(find.text('Nothing here.'));
      final button = tester.getRect(find.byType(FilledButton));
      expect(sentence.center.dx, moreOrLessEquals(page.center.dx, epsilon: 1));
      // Sentence and button together are the block that is centred.
      expect(
        (sentence.top + button.bottom) / 2,
        moreOrLessEquals(page.center.dy, epsilon: 1),
      );
    });

    testWidgets('sits where the message without onRefresh sits', (
      tester,
    ) async {
      await pump(
        tester,
        PageMessage(
          text: 'Nothing here.',
          actionLabel: 'Browse',
          onAction: () {},
        ),
      );
      final plain = tester.getRect(find.text('Nothing here.'));

      await pumpMessage(tester);

      expect(tester.getRect(find.text('Nothing here.')), plain);
    });

    testWidgets('keeps the same distance from the edges, so a long sentence '
        'breaks where it breaks without onRefresh', (tester) async {
      const long =
          'A sentence that is long enough to need more than one line on a '
          'phone, and then some more words so that it certainly does.';
      await pump(
        tester,
        PageMessage(text: long, actionLabel: 'Browse', onAction: () {}),
      );
      final plain = tester.getRect(find.text(long));

      await pumpMessage(tester, text: long);

      expect(tester.getRect(find.text(long)), plain);
    });

    testWidgets('scrolls to its button when it is taller than the space, '
        'and the button reports the tap', (tester) async {
      var taps = 0;
      await pumpMessage(
        tester,
        text: 'A sentence\nover\nmany\nlines\nthat\ndoes\nnot\nfit.',
        height: 120,
        onAction: () => taps++,
      );
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Browse'));
      await tester.pump();
      await tester.tap(find.text('Browse'));

      expect(taps, 1);
      expect(refreshes, 0);
    });

    testWidgets('a tall message can be pulled from its top', (tester) async {
      await pumpMessage(
        tester,
        text: 'A sentence\nover\nmany\nlines\nthat\ndoes\nnot\nfit.',
        height: 120,
      );

      await pullAt(tester, tester.getCenter(find.byType(PageMessage)));

      expect(refreshes, 1);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('the button still reports the tap', (tester) async {
      var taps = 0;
      await pumpMessage(tester, onAction: () => taps++);

      await tester.tap(find.widgetWithText(FilledButton, 'Browse'));

      expect(taps, 1);
      expect(refreshes, 0);
    });

    test('is refused together with scrolls: false', () {
      expect(
        () => PageMessage(
          text: 'Nothing here.',
          scrolls: false,
          onRefresh: () async {},
        ),
        throwsAssertionError,
      );
    });
  });

  testWidgets('cannot be pulled without onRefresh', (tester) async {
    await pump(tester, const PageMessage(text: 'Nothing here.'));

    await tester.drag(find.text('Nothing here.'), const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
  });
}
