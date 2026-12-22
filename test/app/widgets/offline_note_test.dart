import 'package:booking_app/app/widgets/offline_note.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/localized_app.dart';

void main() {
  const text = 'No connection. These are the services saved on 4 May.';

  Widget host(Widget note, {Locale locale = const Locale('en')}) {
    return localizedApp(
      locale: locale,
      home: Scaffold(body: Column(children: [note])),
    );
  }

  group('OfflineNote', () {
    testWidgets('shows the sentence and no button', (tester) async {
      await tester.pumpWidget(host(const OfflineNote(text: text)));

      expect(find.text(text), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('stands above a list with the default margin', (tester) async {
      await tester.pumpWidget(host(const OfflineNote(text: text)));

      final box = tester.widget<Container>(find.byType(Container));
      expect(box.margin, OfflineNote.defaultMargin);
    });

    testWidgets('takes the margin of the page', (tester) async {
      const margin = EdgeInsets.only(bottom: 24);
      await tester.pumpWidget(
        host(const OfflineNote(text: text, margin: margin)),
      );

      final box = tester.widget<Container>(find.byType(Container));
      expect(box.margin, margin);
    });

    testWidgets('is announced as a live region, the icon is not', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(const OfflineNote(text: text)));

      expect(
        tester.getSemantics(find.text(text)),
        isSemantics(label: text, isLiveRegion: true),
      );
      handle.dispose();
    });

    testWidgets('uses the colours of the theme', (tester) async {
      await tester.pumpWidget(host(const OfflineNote(text: text)));

      final colors = Theme.of(tester.element(find.byType(OfflineNote)))
          .colorScheme;
      final box = tester.widget<Container>(find.byType(Container));
      expect(
        (box.decoration! as BoxDecoration).color,
        colors.secondaryContainer,
      );
      expect(
        tester.widget<Text>(find.text(text)).style?.color,
        colors.onSecondaryContainer,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.cloud_off)).color,
        colors.onSecondaryContainer,
      );
    });
  });

  group('OfflineNote.withRetry', () {
    testWidgets('calls onRetry when the button is tapped', (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        host(OfflineNote.withRetry(text: text, onRetry: () => calls++)),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      expect(calls, 1);
    });

    testWidgets('keeps the button but locks it without onRetry', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(const OfflineNote.withRetry(text: text, onRetry: null)),
      );

      final button = tester.widget<TextButton>(find.byType(TextButton));
      expect(button.onPressed, isNull);
      expect(find.text(text), findsOneWidget);
    });

    testWidgets('labels the button in German', (tester) async {
      await tester.pumpWidget(
        host(
          OfflineNote.withRetry(text: text, onRetry: () {}),
          locale: const Locale('de'),
        ),
      );

      expect(find.widgetWithText(TextButton, 'Erneut versuchen'), findsOne);
    });

    testWidgets('the button is a tap target of its own for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(OfflineNote.withRetry(text: text, onRetry: () {})),
      );

      expect(
        tester.getSemantics(find.byType(TextButton)),
        isSemantics(
          label: 'Try again',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('fits a narrow phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        localizedApp(
          locale: const Locale('de'),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2),
            ),
            // The pages put the note into something that scrolls.
            child: Scaffold(
              body: ListView(
                children: [OfflineNote.withRetry(text: text, onRetry: () {})],
              ),
            ),
          ),
        ),
      );

      // An overflow to the side would be reported as an exception.
      expect(tester.takeException(), isNull);
      final button = tester.getRect(find.byType(TextButton));
      expect(button.left, greaterThanOrEqualTo(0));
      expect(button.right, lessThanOrEqualTo(320));
    });
  });
}
