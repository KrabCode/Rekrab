import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/ui/action_bar.dart';

void main() {
  testWidgets('scrolling changes the raise by a big blind', (tester) async {
    final hand = HoldemHand(
        stacks: List.filled(6, 1000), button: 3, smallBlind: 2, bigBlind: 5);
    PlayerAction? taken;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
              width: 780,
              height: 160,
              child: ActionBar(hand: hand, onAction: (a) => taken = a)),
        ),
      ),
    ));
    expect(find.text('Raise to 15 (R)'), findsOneWidget);

    final mouse = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(find.byType(Slider)));
    Future<void> scroll(double dy) async {
      await tester.sendEventToBinding(mouse.scroll(Offset(0, dy)));
      await tester.pump();
    }

    await scroll(-100);
    await scroll(-100);
    expect(find.text('Raise to 25 (R)'), findsOneWidget);
    for (var i = 0; i < 10; i++) {
      await scroll(100);
    }
    expect(find.text('Raise to 10 (R)'), findsOneWidget);
    for (var i = 0; i < 250; i++) {
      await scroll(-100);
    }
    await tester.tap(find.text('All in 1000 (R)'));
    expect(taken!.to, 1000);
  });
}
