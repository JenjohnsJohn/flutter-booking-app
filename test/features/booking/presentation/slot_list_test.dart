import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/presentation/widgets/slot_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/localized_app.dart';

/// Two days, 40 times: more than a screen holds.
final _slots = [
  for (var i = 0; i < 20; i++)
    TimeSlot(start: DateTime(2026, 12, 8, 8).add(Duration(minutes: 30 * i))),
  for (var i = 0; i < 20; i++)
    TimeSlot(start: DateTime(2026, 12, 9, 8).add(Duration(minutes: 30 * i))),
];

void main() {
  Future<void> pump(WidgetTester tester, Widget list) =>
      tester.pumpWidget(localizedApp(home: Scaffold(body: list)));

  testWidgets('a heading stands above the first time of each day', (
    tester,
  ) async {
    await pump(
      tester,
      SlotList(slots: [_slots[0], _slots[1], _slots[20]], onSlotSelected: null),
    );

    expect(find.text('Tuesday, December 8, 2026'), findsOneWidget);
    expect(find.text('Wednesday, December 9, 2026'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(3));
  });

  testWidgets('reports the time that was tapped', (tester) async {
    final tapped = <TimeSlot>[];
    await pump(tester, SlotList(slots: _slots, onSlotSelected: tapped.add));

    await tester.tap(find.text('8:30\u202fAM'));

    expect(tapped, [_slots[1]]);
  });

  testWidgets('the header scrolls away with the times', (tester) async {
    await pump(
      tester,
      SlotList(
        slots: _slots,
        onSlotSelected: (_) {},
        header: const Text('Above the times'),
      ),
    );
    expect(find.text('Above the times'), findsOneWidget);

    await tester.drag(find.byType(SlotList), const Offset(0, -2000));
    await tester.pump();

    expect(find.text('Above the times'), findsNothing);
  });

  testWidgets('without times it shows the header and the empty message', (
    tester,
  ) async {
    await pump(
      tester,
      const SlotList(
        slots: [],
        onSlotSelected: null,
        header: Text('Above the times'),
        empty: Center(child: Text('No free times')),
      ),
    );

    expect(find.text('Above the times'), findsOneWidget);
    expect(find.text('No free times'), findsOneWidget);
    // In the space below the header, not on top of it.
    expect(
      tester.getTopLeft(find.text('No free times')).dy,
      greaterThan(tester.getBottomLeft(find.text('Above the times')).dy),
    );
  });

  testWidgets('a header taller than the screen still leaves the message '
      'reachable', (tester) async {
    await pump(
      tester,
      const SlotList(
        slots: [],
        onSlotSelected: null,
        header: SizedBox(height: 900, child: Text('Above the times')),
        empty: Center(child: Text('No free times')),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(SlotList), const Offset(0, -900));
    await tester.pump();

    expect(find.text('No free times').hitTestable(), findsOneWidget);
  });
}
