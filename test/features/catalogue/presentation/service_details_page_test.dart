import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/service_details_cubit.dart';
import 'package:booking_app/features/catalogue/presentation/pages/service_details_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockServiceDetailsCubit extends MockCubit<ServiceDetailsState>
    implements ServiceDetailsCubit {}

void main() {
  late _MockServiceDetailsCubit cubit;
  late int showAvailableSlotsCalls;
  late int backToCatalogueCalls;

  setUp(() {
    cubit = _MockServiceDetailsCubit();
    showAvailableSlotsCalls = 0;
    backToCatalogueCalls = 0;
  });

  Future<void> pumpPage(
    WidgetTester tester,
    ServiceDetailsState state, {
    Locale locale = const Locale('en'),
  }) {
    when(() => cubit.state).thenReturn(state);
    return tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: BlocProvider<ServiceDetailsCubit>.value(
          value: cubit,
          child: ServiceDetailsPage(
            serviceId: 'svc-1',
            onShowAvailableSlots: () => showAvailableSlotsCalls++,
            onBackToCatalogue: () => backToCatalogueCalls++,
          ),
        ),
      ),
    );
  }

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpPage(tester, const ServiceDetailsLoading());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows name, duration and price of the service', (tester) async {
    await pumpPage(
      tester,
      const ServiceDetailsLoaded(
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1950,
        ),
      ),
    );

    expect(find.widgetWithText(AppBar, 'Wash'), findsOneWidget);
    expect(find.text('30 min'), findsOneWidget);
    expect(find.text('€19.50'), findsOneWidget);
  });

  testWidgets('asks for the free times of the service', (tester) async {
    await pumpPage(
      tester,
      const ServiceDetailsLoaded(
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1950,
        ),
      ),
    );

    await tester.tap(find.text('See available times'));

    expect(showAvailableSlotsCalls, 1);
  });

  testWidgets('says nothing about a copy when the service is current', (
    tester,
  ) async {
    await pumpPage(
      tester,
      const ServiceDetailsLoaded(
        Service(
          id: 'svc-1',
          name: 'Wash',
          duration: Duration(minutes: 30),
          priceCents: 1950,
        ),
      ),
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

    testWidgets('says from when the details are', (tester) async {
      await pumpPage(tester, ServiceDetailsLoaded(wash, savedAt: savedAt));

      expect(
        find.text(
          'No connection. Price and duration are as of Mon, Dec 7, 6:05\u202fPM.',
        ),
        findsOneWidget,
      );
      expect(find.text('€19.50'), findsOneWidget);
      expect(find.text('See available times'), findsOneWidget);
    });

    testWidgets('says so in German', (tester) async {
      await pumpPage(
        tester,
        ServiceDetailsLoaded(wash, savedAt: savedAt),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          'Keine Verbindung. Stand von Preis und Dauer: Mo., 7. Dez., 18:05 Uhr.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('loads the same service again on "Try again"', (tester) async {
      when(() => cubit.load('svc-1')).thenAnswer((_) async {});
      await pumpPage(tester, ServiceDetailsLoaded(wash, savedAt: savedAt));

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      verify(() => cubit.load('svc-1')).called(1);
    });
  });

  testWidgets('leads back to the catalogue when the service is gone', (
    tester,
  ) async {
    await pumpPage(tester, const ServiceDetailsNotFound());

    expect(find.text('This service is no longer available.'), findsOneWidget);
    await tester.tap(find.text('Browse services'));

    expect(backToCatalogueCalls, 1);
  });

  testWidgets('explains a retired service in German', (tester) async {
    await pumpPage(
      tester,
      const ServiceDetailsNotFound(),
      locale: const Locale('de'),
    );

    expect(find.widgetWithText(AppBar, 'Leistung'), findsOneWidget);
    expect(
      find.text('Diese Leistung ist nicht mehr verfügbar.'),
      findsOneWidget,
    );
    expect(find.text('Leistungen ansehen'), findsOneWidget);
  });

  testWidgets('retries the same service after a failure', (tester) async {
    when(() => cubit.load('svc-1')).thenAnswer((_) async {});
    await pumpPage(tester, const ServiceDetailsFailure());

    await tester.tap(find.text('Try again'));

    verify(() => cubit.load('svc-1')).called(1);
  });
}
