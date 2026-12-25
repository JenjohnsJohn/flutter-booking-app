import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:booking_app/features/catalogue/presentation/pages/catalogue_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockCatalogueCubit extends MockCubit<CatalogueState>
    implements CatalogueCubit {}

void main() {
  late _MockCatalogueCubit cubit;
  late List<Service> selected;
  late int showBookingsCalls;

  setUp(() {
    cubit = _MockCatalogueCubit();
    selected = [];
    showBookingsCalls = 0;
  });

  Future<void> pumpPage(
    WidgetTester tester,
    CatalogueState state, {
    Locale locale = const Locale('en'),
  }) {
    when(() => cubit.state).thenReturn(state);
    return tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: BlocProvider<CatalogueCubit>.value(
          value: cubit,
          child: CataloguePage(
            title: 'Booking',
            onServiceSelected: selected.add,
            onShowBookings: () => showBookingsCalls++,
          ),
        ),
      ),
    );
  }

  testWidgets('reports a tap on the bookings button', (tester) async {
    await pumpPage(tester, const CatalogueLoading());

    await tester.tap(find.byTooltip('My bookings'));

    expect(showBookingsCalls, 1);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpPage(tester, const CatalogueLoading());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows name, duration and price of each service', (tester) async {
    await pumpPage(
      tester,
      const CatalogueLoaded([
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1950,
        ),
      ]),
    );

    expect(find.text('Wash'), findsOneWidget);
    expect(find.text('30 min'), findsOneWidget);
    expect(find.text('€19.50'), findsOneWidget);
  });

  testWidgets('formats duration and price for German customers', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const CatalogueLoaded([
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1950,
        ),
      ]),
      locale: const Locale('de'),
    );

    expect(find.text('30 Min.'), findsOneWidget);
    // intl separates amount and symbol with a no-break space.
    expect(find.text('19,50\u00A0€'), findsOneWidget);
  });

  testWidgets('reports the service the customer tapped', (tester) async {
    const wash = Service(
      id: 'svc-1',
      name: 'Wash',
      duration: Duration(minutes: 30),
      priceCents: 1950,
    );
    await pumpPage(tester, const CatalogueLoaded([wash]));

    await tester.tap(find.text('Wash'));

    expect(selected, [wash]);
  });

  testWidgets('explains an empty catalogue', (tester) async {
    await pumpPage(tester, const CatalogueLoaded([]));

    expect(find.text('No services are available right now.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('says nothing about a copy when the services are current', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const CatalogueLoaded([
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1950,
        ),
      ]),
    );

    expect(find.byIcon(Icons.cloud_off), findsNothing);
  });

  group('without a connection', () {
    const wash = Service(
      id: 'svc-1',
      name: 'Wash',
      duration: Duration(minutes: 30),
      priceCents: 1950,
    );
    // A Monday evening.
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    testWidgets('says from when the services are', (tester) async {
      await pumpPage(tester, CatalogueLoaded(const [wash], savedAt: savedAt));

      expect(
        find.text(
          'No connection. These are the services as of Mon, Dec 7, 6:05\u202fPM.',
        ),
        findsOneWidget,
      );
      expect(find.text('Wash'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('says so in German', (tester) async {
      await pumpPage(
        tester,
        CatalogueLoaded(const [wash], savedAt: savedAt),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          'Keine Verbindung. Stand der Leistungen: Mo., 7. Dez., 18:05 Uhr.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('loads again on "Try again"', (tester) async {
      when(() => cubit.load()).thenAnswer((_) async {});
      await pumpPage(tester, CatalogueLoaded(const [wash], savedAt: savedAt));

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      verify(() => cubit.load()).called(1);
    });

    testWidgets('keeps the note while nothing matches the search', (
      tester,
    ) async {
      await pumpPage(
        tester,
        CatalogueLoaded(
          const [wash],
          query: 'polish',
          matches: const [],
          savedAt: savedAt,
        ),
      );

      expect(find.textContaining('No connection.'), findsOneWidget);
      expect(find.text('No services match “polish”.'), findsOneWidget);
    });

    testWidgets('does not claim there are no services when the copy is empty', (
      tester,
    ) async {
      await pumpPage(tester, CatalogueLoaded(const [], savedAt: savedAt));

      expect(find.textContaining('No connection.'), findsOneWidget);
      expect(find.text('No services are available right now.'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('search', () {
    const wash = Service(
      id: 'svc-1',
      name: 'Wash',
      duration: Duration(minutes: 30),
      priceCents: 1950,
    );
    const valet = Service(
      id: 'svc-2',
      name: 'Valet',
      duration: Duration(minutes: 120),
      priceCents: 8900,
    );

    testWidgets('passes what the customer types to the cubit', (tester) async {
      await pumpPage(tester, const CatalogueLoaded([valet, wash]));

      await tester.enterText(find.byType(TextField), 'wa');

      verify(() => cubit.search('wa')).called(1);
    });

    testWidgets('lists only the matches', (tester) async {
      await pumpPage(
        tester,
        const CatalogueLoaded([valet, wash], query: 'wa', matches: [wash]),
      );

      expect(find.text('Wash'), findsOneWidget);
      expect(find.text('Valet'), findsNothing);
    });

    testWidgets('says so when nothing matches and keeps the field', (
      tester,
    ) async {
      await pumpPage(
        tester,
        const CatalogueLoaded([valet, wash], query: ' polish ', matches: []),
      );

      expect(find.text('No services match “polish”.'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('offers to clear the field once it has text', (tester) async {
      await pumpPage(tester, const CatalogueLoaded([valet, wash]));
      expect(find.byTooltip('Clear search'), findsNothing);

      await tester.enterText(find.byType(TextField), 'wa');
      await tester.pump();
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();

      verify(() => cubit.search('')).called(1);
      expect(find.text('wa'), findsNothing);
      expect(find.byTooltip('Clear search'), findsNothing);
    });

    testWidgets('is in German on a German device', (tester) async {
      await pumpPage(
        tester,
        const CatalogueLoaded([valet, wash], query: 'Politur', matches: []),
        locale: const Locale('de'),
      );

      expect(find.text('Leistungen suchen'), findsOneWidget);
      expect(
        find.text('Keine Leistungen für „Politur“ gefunden.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('offers a retry after a failure', (tester) async {
    when(() => cubit.load()).thenAnswer((_) async {});
    await pumpPage(tester, const CatalogueFailure());

    await tester.tap(find.text('Try again'));

    verify(() => cubit.load()).called(1);
  });

  testWidgets('offers the retry in German', (tester) async {
    await pumpPage(
      tester,
      const CatalogueFailure(),
      locale: const Locale('de'),
    );

    expect(
      find.text('Die Leistungen konnten nicht geladen werden.'),
      findsOneWidget,
    );
    expect(find.text('Erneut versuchen'), findsOneWidget);
  });

  testWidgets('the note about a saved copy scrolls away, the search field '
      'stays', (tester) async {
    await pumpPage(
      tester,
      CatalogueLoaded([
        for (var i = 0; i < 30; i++)
          Service(
            id: 'svc-$i',
            name: 'Service $i',
            duration: const Duration(minutes: 30),
            priceCents: 1000,
          ),
      ], savedAt: DateTime(2026, 12, 7, 18, 5)),
    );
    expect(find.text('Try again'), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pump();

    expect(find.text('Try again'), findsNothing);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });

  group('the price of a service', () {
    const service = Service(
      id: 'svc-2',
      name: 'Colour, cut and blow-dry with a long consultation',
      duration: Duration(hours: 2, minutes: 30),
      priceCents: 14900,
    );

    /// Pumps the list with [service] on a small phone, the text [scale]
    /// times as large as the customer's system would have it.
    Future<void> pumpScaled(WidgetTester tester, double scale) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      when(() => cubit.state).thenReturn(const CatalogueLoaded([service]));
      await tester.pumpWidget(
        MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: localizedApp(
            home: BlocProvider<CatalogueCubit>.value(
              value: cubit,
              child: CataloguePage(
                title: 'Booking',
                onServiceSelected: selected.add,
                onShowBookings: () {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('stands beside the name in the usual font', (tester) async {
      await pumpScaled(tester, 1);

      final name = tester.getRect(find.text(service.name));
      final duration = tester.getRect(find.text('150 min'));
      final price = tester.getRect(find.text('€149.00'));
      expect(price.left, greaterThanOrEqualTo(name.right));
      expect(price.left, greaterThanOrEqualTo(duration.right));
      // Beside the two lines, not under them.
      expect(price.top, lessThan(duration.bottom));
    });

    for (final scale in const [2.0, 3.0]) {
      testWidgets('goes under the duration when the text is $scale times as '
          'large', (tester) async {
        await pumpScaled(tester, scale);

        // A row that cannot be laid out is reported as an error.
        expect(tester.takeException(), isNull);
        final name = tester.getRect(find.text(service.name));
        final duration = tester.getRect(find.text('150 min'));
        final price = tester.getRect(find.text('€149.00'));
        expect(price.top, greaterThanOrEqualTo(duration.bottom));
        expect(price.left, duration.left);
        expect(price.left, name.left);
        expect(price.right, lessThanOrEqualTo(320));
      });
    }

    testWidgets('belongs to the row that opens the service when it stands '
        'under the duration', (tester) async {
      await pumpScaled(tester, 3);

      // The row is taller than what is left of the small screen.
      await tester.ensureVisible(find.text('€149.00'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('€149.00'));

      expect(selected, [service]);
    });

    testWidgets('keeps a price of five digits beside the name on a tablet', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpPage(
        tester,
        const CatalogueLoaded([
          Service(
            id: 'svc-3',
            name: 'Wedding day',
            duration: Duration(hours: 8),
            priceCents: 1234500,
          ),
        ]),
      );

      final duration = tester.getRect(find.text('480 min'));
      final price = tester.getRect(find.text('€12,345.00'));
      expect(price.top, lessThan(duration.bottom));
      expect(price.left, greaterThan(duration.right));
    });
  });
}
