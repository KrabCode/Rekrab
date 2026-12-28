import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/keybinds.dart';
import 'package:rekrab/ui/action_bar.dart';

void main() {
  testWidgets('scrolling changes the raise by a big blind', (tester) async {
    final hand = HoldemHand(
        stacks: List.filled(6, 1000), button: 3, smallBlind: 2, bigBlind: 5);
    PlayerAction? taken;
    double? opened;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
              width: 780,
              height: 160,
              child: ActionBar(
              keys: Keybinds(),
                  hand: hand,
                  onAction: (a) => taken = a,
                  openSize: 3,
                  onOpenSize: (size) => opened = size)),
        ),
      ),
    ));
    expect(find.text('Raise to 15 (R)'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);

    final mouse = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(find.byType(Slider)));
    Future<void> scroll(double dy) async {
      await tester.sendEventToBinding(mouse.scroll(Offset(0, dy)));
      await tester.pump();
    }

    await scroll(-100);
    await scroll(-100);
    expect(find.text('Raise to 25 (R)'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    for (var i = 0; i < 10; i++) {
      await scroll(100);
    }
    expect(find.text('Raise to 10 (R)'), findsOneWidget);
    for (var i = 0; i < 250; i++) {
      await scroll(-100);
    }
    await tester.tap(find.text('All in 1000 (R)'));
    expect(taken!.to, 1000);
    expect(opened, isNull);
  });

  testWidgets('the last opening size is remembered', (tester) async {
    var size = 3.0;
    Future<void> show(HoldemHand hand) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: ActionBar(
              keys: Keybinds(),
                key: ValueKey(hand),
                hand: hand,
                onAction: (_) {},
                openSize: size,
                onOpenSize: (s) => size = s),
          ),
        ));
    HoldemHand hand(int bb, {int button = 3}) => HoldemHand(
        stacks: List.filled(6, 2000),
        button: button,
        smallBlind: bb ~/ 2,
        bigBlind: bb);

    await show(hand(5));
    await tester.tap(find.text('2.5 BB'));
    await tester.pump();
    await tester.tap(find.text('Raise to 13 (R)'));
    expect(size, 2.5);
    await show(hand(20));
    expect(find.text('Raise to 50 (R)'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.remove));
    await tester.tap(find.byIcon(Icons.add));
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    await tester.tap(find.text('Raise to 80 (R)'));
    expect(size, 4);

    // A raise over a limper neither uses nor changes it.
    await show(hand(20, button: 2)..act(const PlayerAction.call()));
    expect(find.text('Raise to 60 (R)'), findsOneWidget);
    await tester.tap(find.text('Raise to 60 (R)'));
    expect(size, 4);
  });
}
