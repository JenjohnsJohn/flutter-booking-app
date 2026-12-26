import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/catalogue/domain/entities/catalogue_snapshot.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:booking_app/features/catalogue/domain/usecases/get_bookable_services.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:booking_app/features/catalogue/presentation/pages/catalogue_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockGetBookableServices extends Mock implements GetBookableServices {}

class _MockCatalogueCubit extends MockCubit<CatalogueState>
    implements CatalogueCubit {}

const _wash = Service(
  id: 'svc-1',
  name: 'Wash',
  duration: Duration(minutes: 30),
  priceCents: 1900,
);

const _valet = Service(
  id: 'svc-2',
  name: 'Valet',
  duration: Duration(minutes: 120),
  priceCents: 8900,
);

const _wax = Service(
  id: 'svc-3',
  name: 'Wax',
  duration: Duration(minutes: 45),
  priceCents: 3900,
);

void main() {
  group('CatalogueCubit.refresh', () {
    late _MockGetBookableServices getBookableServices;
    // What the use case answers, one after the other.
    late List<Future<CatalogueSnapshot> Function()> answers;
    // A Monday evening.
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    setUp(() {
      getBookableServices = _MockGetBookableServices();
      answers = [];
      when(getBookableServices.call).thenAnswer((_) => answers.removeAt(0)());
    });

    Future<CatalogueCubit> loaded(List<Service> services) async {
      answers.add(() async => CatalogueSnapshot(services));
      final cubit = CatalogueCubit(getBookableServices);
      await cubit.load();
      return cubit;
    }

    test('does nothing before the catalogue is loaded', () async {
      final cubit = CatalogueCubit(getBookableServices);

      await cubit.refresh();

      expect(cubit.state, const CatalogueLoading());
      verifyNever(getBookableServices.call);
    });

    test('does nothing after a load that failed', () async {
      answers.add(() async => throw const CatalogueException('boom'));
      final cubit = CatalogueCubit(getBookableServices);
      await cubit.load();
      clearInteractions(getBookableServices);

      await cubit.refresh();

      expect(cubit.state, const CatalogueFailure());
      verifyNever(getBookableServices.call);
    });

    test('replaces the services without a loading state between', () async {
      final cubit = await loaded(const [_wash]);
      final states = <CatalogueState>[];
      final sub = cubit.stream.listen(states.add);
      answers.add(() async => const CatalogueSnapshot([_wash, _valet]));

      await cubit.refresh();
      await pumpEventQueue();

      expect(states, const [
        CatalogueLoaded([_wash, _valet]),
      ]);
      await sub.cancel();
    });

    test('emits nothing when the services are the same', () async {
      final cubit = await loaded(const [_wash]);
      final states = <CatalogueState>[];
      final sub = cubit.stream.listen(states.add);
      answers.add(() async => const CatalogueSnapshot([_wash]));

      await cubit.refresh();
      await pumpEventQueue();

      expect(states, isEmpty);
      await sub.cancel();
    });

    test('keeps the search and narrows the new services by it', () async {
      final cubit = await loaded(const [_wash, _valet]);
      cubit.search('wa');
      answers.add(() async => const CatalogueSnapshot([_wash, _valet, _wax]));

      await cubit.refresh();

      expect(
        cubit.state,
        const CatalogueLoaded(
          [_wash, _valet, _wax],
          query: 'wa',
          matches: [_wash, _wax],
        ),
      );
    });

    test('uses what was typed while the request was out', () async {
      final cubit = await loaded(const [_wash, _valet]);
      final answer = Completer<CatalogueSnapshot>();
      answers.add(() => answer.future);

      final refreshed = cubit.refresh();
      cubit.search('val');
      answer.complete(const CatalogueSnapshot([_wash, _valet, _wax]));
      await refreshed;

      expect(
        cubit.state,
        const CatalogueLoaded(
          [_wash, _valet, _wax],
          query: 'val',
          matches: [_valet],
        ),
      );
    });

    test('a search that matched nothing can match afterwards', () async {
      final cubit = await loaded(const [_wash]);
      cubit.search('wax');
      answers.add(() async => const CatalogueSnapshot([_wash, _wax]));

      await cubit.refresh();

      expect(
        cubit.state,
        const CatalogueLoaded([_wash, _wax], query: 'wax', matches: [_wax]),
      );
    });

    test('shows the copy on the device when the connection is gone', () async {
      final cubit = await loaded(const [_wash, _valet]);
      answers.add(
        () async => CatalogueSnapshot(const [_wash, _valet], savedAt: savedAt),
      );

      await cubit.refresh();

      expect(
        cubit.state,
        CatalogueLoaded(const [_wash, _valet], savedAt: savedAt),
      );
    });

    test(
      'takes the note about the copy away when the connection is back',
      () async {
        answers.add(
          () async => CatalogueSnapshot(const [_wash], savedAt: savedAt),
        );
        final cubit = CatalogueCubit(getBookableServices);
        await cubit.load();
        answers.add(() async => const CatalogueSnapshot([_wash, _valet]));

        await cubit.refresh();

        expect(cubit.state, const CatalogueLoaded([_wash, _valet]));
      },
    );

    test('keeps what is on screen when the request fails', () async {
      final cubit = await loaded(const [_wash, _valet]);
      cubit.search('wa');
      final shown = cubit.state;
      final states = <CatalogueState>[];
      final sub = cubit.stream.listen(states.add);
      answers.add(() async => throw const CatalogueException('boom'));

      await cubit.refresh();
      await pumpEventQueue();

      expect(cubit.state, same(shown));
      expect(states, isEmpty);
      await sub.cancel();
    });

    test('fills an empty catalogue', () async {
      final cubit = await loaded(const []);
      answers.add(() async => const CatalogueSnapshot([_wash]));

      await cubit.refresh();

      expect(cubit.state, const CatalogueLoaded([_wash]));
    });

    test('drops its result when load ran meanwhile', () async {
      final cubit = await loaded(const [_wash]);
      final answer = Completer<CatalogueSnapshot>();
      answers
        ..add(() => answer.future)
        ..add(() async => const CatalogueSnapshot([_valet]));

      final refreshed = cubit.refresh();
      await cubit.load();
      answer.complete(const CatalogueSnapshot([_wax]));
      await refreshed;

      expect(cubit.state, const CatalogueLoaded([_valet]));
    });

    test('drops its result while load is still running', () async {
      final cubit = await loaded(const [_wash]);
      final first = Completer<CatalogueSnapshot>();
      final second = Completer<CatalogueSnapshot>();
      answers
        ..add(() => first.future)
        ..add(() => second.future);

      final refreshed = cubit.refresh();
      final loading = cubit.load();
      first.complete(const CatalogueSnapshot([_wax]));
      await refreshed;

      expect(cubit.state, const CatalogueLoading());
      second.complete(const CatalogueSnapshot([_valet]));
      await loading;
      expect(cubit.state, const CatalogueLoaded([_valet]));
    });

    test('of two pulls the one that answers first wins', () async {
      final cubit = await loaded(const [_wash]);
      final first = Completer<CatalogueSnapshot>();
      final second = Completer<CatalogueSnapshot>();
      answers
        ..add(() => first.future)
        ..add(() => second.future);

      final one = cubit.refresh();
      final two = cubit.refresh();
      second.complete(const CatalogueSnapshot([_valet]));
      await two;
      first.complete(const CatalogueSnapshot([_wax]));
      await one;

      expect(cubit.state, const CatalogueLoaded([_valet]));
    });

    test('does not emit after the cubit was closed', () async {
      final cubit = await loaded(const [_wash]);
      final answer = Completer<CatalogueSnapshot>();
      answers.add(() => answer.future);

      final refreshed = cubit.refresh();
      await cubit.close();
      answer.complete(const CatalogueSnapshot([_valet]));

      await expectLater(refreshed, completes);
    });
  });

  group('CataloguePage', () {
    late _MockCatalogueCubit cubit;
    late Completer<void> refreshed;
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    setUp(() {
      cubit = _MockCatalogueCubit();
      when(() => cubit.load()).thenAnswer((_) async {});
    });

    Future<void> pumpPage(WidgetTester tester, CatalogueState state) {
      // Made here and not in setUp: a future completes in the zone it was
      // made in, and only the test body runs in the zone the tester pumps.
      refreshed = Completer<void>();
      when(() => cubit.refresh()).thenAnswer((_) => refreshed.future);
      when(() => cubit.state).thenReturn(state);
      return tester.pumpWidget(
        localizedApp(
          home: BlocProvider<CatalogueCubit>.value(
            value: cubit,
            child: CataloguePage(
              title: 'Booking',
              onServiceSelected: (_) {},
              onShowBookings: () {},
            ),
          ),
        ),
      );
    }

    /// Pulls down and lets the indicator arrive; it turns until
    /// [refreshed] completes, so no pumpAndSettle here.
    Future<void> pull(WidgetTester tester, Finder what) async {
      await tester.drag(what, const Offset(0, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('a pull on the list asks the cubit and shows the indicator '
        'until it is done', (tester) async {
      await pumpPage(tester, const CatalogueLoaded([_wash, _valet]));

      await pull(tester, find.text('Wash'));

      verify(() => cubit.refresh()).called(1);
      verifyNever(() => cubit.load());
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      // The list stays.
      expect(find.text('Wash'), findsOneWidget);
      expect(find.text('Valet'), findsOneWidget);

      refreshed.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('a short pull does nothing', (tester) async {
      await pumpPage(tester, const CatalogueLoaded([_wash]));

      await tester.drag(find.text('Wash'), const Offset(0, 20));
      await tester.pumpAndSettle();

      verifyNever(() => cubit.refresh());
    });

    testWidgets('one service that does not fill the screen can be pulled', (
      tester,
    ) async {
      await pumpPage(tester, const CatalogueLoaded([_wash]));

      // Below the only row.
      final list = tester.getRect(find.byType(CustomScrollView));
      await tester.dragFrom(
        Offset(list.center.dx, list.bottom - 40),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh()).called(1);
    });

    testWidgets('the search field stays in place during a pull', (
      tester,
    ) async {
      await pumpPage(tester, const CatalogueLoaded([_wash, _valet]));
      final before = tester.getTopLeft(find.byType(TextField));

      await pull(tester, find.text('Wash'));

      expect(tester.getTopLeft(find.byType(TextField)), before);
    });

    testWidgets('a pull on the search field is not a pull on the list', (
      tester,
    ) async {
      await pumpPage(tester, const CatalogueLoaded([_wash, _valet]));

      await tester.drag(find.byType(TextField), const Offset(0, 300));
      await tester.pumpAndSettle();

      verifyNever(() => cubit.refresh());
    });

    testWidgets('"No services match" can be pulled', (tester) async {
      await pumpPage(
        tester,
        const CatalogueLoaded([_wash], query: 'wax', matches: []),
      );

      await pull(tester, find.textContaining('wax'));

      verify(() => cubit.refresh()).called(1);
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    });

    testWidgets('a saved copy can be pulled, and "Try again" still loads', (
      tester,
    ) async {
      await pumpPage(
        tester,
        CatalogueLoaded(const [_wash, _valet], savedAt: savedAt),
      );

      await pull(tester, find.text('Valet'));
      verify(() => cubit.refresh()).called(1);
      refreshed.complete();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Try again'));
      verify(() => cubit.load()).called(1);
      verifyNever(() => cubit.refresh());
    });

    testWidgets('an empty saved copy can be pulled', (tester) async {
      await pumpPage(tester, CatalogueLoaded(const [], savedAt: savedAt));

      final list = tester.getRect(find.byType(CustomScrollView));
      await tester.dragFrom(
        Offset(list.center.dx, list.bottom - 40),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh()).called(1);
    });

    testWidgets('the empty catalogue can be pulled, below the sentence too', (
      tester,
    ) async {
      await pumpPage(tester, const CatalogueLoaded([]));
      final sentence = find.text('No services are available right now.');
      expect(sentence, findsOneWidget);
      final page = tester.getRect(find.byType(RefreshIndicator));

      await tester.dragFrom(
        Offset(page.center.dx, tester.getRect(sentence).bottom + 60),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh()).called(1);
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      expect(sentence, findsOneWidget);

      refreshed.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('the page that says the load failed is not pulled', (
      tester,
    ) async {
      await pumpPage(tester, const CatalogueFailure());

      await tester.drag(find.text('Try again'), const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(find.byType(RefreshIndicator), findsNothing);
      verifyNever(() => cubit.refresh());
    });

    testWidgets('nothing is pulled while the catalogue loads', (tester) async {
      await pumpPage(tester, const CatalogueLoading());

      expect(find.byType(RefreshIndicator), findsNothing);
    });
  });
}
