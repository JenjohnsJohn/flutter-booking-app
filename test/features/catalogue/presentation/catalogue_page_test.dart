import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:booking_app/features/catalogue/presentation/pages/catalogue_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockCatalogueCubit extends MockCubit<CatalogueState>
    implements CatalogueCubit {}

void main() {
  late _MockCatalogueCubit cubit;
  late List<Service> selected;

  setUp(() {
    cubit = _MockCatalogueCubit();
    selected = [];
  });

  Future<void> pumpPage(WidgetTester tester, CatalogueState state) {
    when(() => cubit.state).thenReturn(state);
    return tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<CatalogueCubit>.value(
          value: cubit,
          child: CataloguePage(
            title: 'Booking',
            onServiceSelected: selected.add,
          ),
        ),
      ),
    );
  }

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
  });

  testWidgets('offers a retry after a failure', (tester) async {
    when(() => cubit.load()).thenAnswer((_) async {});
    await pumpPage(tester, const CatalogueFailure());

    await tester.tap(find.text('Try again'));

    verify(() => cubit.load()).called(1);
  });
}
