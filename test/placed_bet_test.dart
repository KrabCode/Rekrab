import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/chips.dart';
import 'package:rekrab/ui/table_screen.dart';

void main() {
  const at = Offset(400, 300);

  Widget bet(int amount, {bool still = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Stack(children: [
            Positioned.fill(child: PlacedBet(amount: amount, at: at, speed: 1)),
          ]),
        ),
      );

  double opacity(WidgetTester tester) => tester
      .widget<Opacity>(find
          .ancestor(of: find.byType(ChipPiles), matching: find.byType(Opacity))
          .first)
      .opacity;

  testWidgets('a bet fades in where it stays', (tester) async {
    await tester.pumpWidget(bet(5));
    expect(opacity(tester), 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(tester), inExclusiveRange(0, 1));
    expect(tester.getCenter(find.byType(ChipPiles)), at);
    await tester.pumpAndSettle();
    expect(opacity(tester), 1);
    expect(tester.getCenter(find.byType(ChipPiles)), at);
  });

  testWidgets('a raise replaces the amount at once', (tester) async {
    await tester.pumpWidget(bet(5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(bet(20));
    expect(find.text('5'), findsNothing);
    expect(find.text('20'), findsOneWidget);
    expect(opacity(tester), 1);
  });

  testWidgets('without animations it is there at once', (tester) async {
    await tester.pumpWidget(bet(5, still: true));
    expect(opacity(tester), 1);
  });
}
