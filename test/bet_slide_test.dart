import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/chips.dart';
import 'package:rekrab/ui/table_screen.dart';

void main() {
  const from = Offset(100, 100), to = Offset(400, 300);

  Widget bet(int amount, {bool still = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: BetSlide(amount: amount, from: from, to: to, speed: 1),
        ),
      );

  testWidgets('a bet slides in from the seat', (tester) async {
    await tester.pumpWidget(bet(5));
    expect(tester.getCenter(find.byType(ChipPiles)).dx, from.dx);
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byType(ChipPiles)).dx, to.dx);
  });

  testWidgets('a raise adds to the chips already there', (tester) async {
    await tester.pumpWidget(bet(5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(bet(20));
    expect(tester.getCenter(find.text('5')).dy, closeTo(to.dy, 12));
    expect(tester.getCenter(find.text('15')).dy, closeTo(from.dy, 12));
    await tester.pumpAndSettle();
    expect(find.text('20'), findsOneWidget);
    expect(find.byType(ChipPiles), findsOneWidget);
  });

  testWidgets('without animations it is there at once', (tester) async {
    await tester.pumpWidget(bet(5, still: true));
    expect(tester.getCenter(find.byType(ChipPiles)).dx, to.dx);
  });
}
