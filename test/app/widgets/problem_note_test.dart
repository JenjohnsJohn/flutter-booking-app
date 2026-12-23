import 'package:booking_app/app/widgets/problem_note.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/localized_app.dart';

void main() {
  const text = 'Bookings can be cancelled up to 2 hours before they start.';

  Widget host(Widget note, {ThemeData? theme}) {
    return localizedApp(
      theme: theme,
      home: Scaffold(body: Column(children: [note])),
    );
  }

  testWidgets('shows the sentence, an icon and no button', (tester) async {
    await tester.pumpWidget(host(const ProblemNote(text: text)));

    expect(find.text(text), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('stands above a list with the default margin', (tester) async {
    await tester.pumpWidget(host(const ProblemNote(text: text)));

    final box = tester.widget<Container>(find.byType(Container));
    expect(box.margin, ProblemNote.defaultMargin);
  });

  testWidgets('takes the margin of the page', (tester) async {
    const margin = EdgeInsets.fromLTRB(16, 0, 16, 12);
    await tester.pumpWidget(
      host(const ProblemNote(text: text, margin: margin)),
    );

    final box = tester.widget<Container>(find.byType(Container));
    expect(box.margin, margin);
  });

  testWidgets('is announced as a live region, the icon is not', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(const ProblemNote(text: text)));

    expect(
      tester.getSemantics(find.text(text)),
      isSemantics(label: text, isLiveRegion: true),
    );
    expect(
      find.descendant(
        of: find.byType(ExcludeSemantics),
        matching: find.byIcon(Icons.error_outline),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  for (final brightness in Brightness.values) {
    testWidgets('uses the error colours of the ${brightness.name} theme', (
      tester,
    ) async {
      final theme = ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: brightness,
        ),
      );
      await tester.pumpWidget(
        host(const ProblemNote(text: text), theme: theme),
      );

      final colors = theme.colorScheme;
      final box = tester.widget<Container>(find.byType(Container));
      expect((box.decoration! as BoxDecoration).color, colors.errorContainer);
      expect(
        tester.widget<Text>(find.text(text)).style?.color,
        colors.onErrorContainer,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.error_outline)).color,
        colors.onErrorContainer,
      );
    });
  }

  testWidgets('meets the contrast and tap target guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(const ProblemNote(text: text)));

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('wraps a long sentence on a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      localizedApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(2),
          ),
          // The pages put the note into something that scrolls.
          child: Scaffold(
            body: ListView(children: const [ProblemNote(text: '$text $text')]),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.textContaining(text)).right, lessThan(320));
    // Two lines would be the sentence cut off; it takes as many as it needs.
    expect(tester.getSize(find.textContaining(text)).height, greaterThan(200));
  });
}
