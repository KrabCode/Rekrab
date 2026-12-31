import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/keybinds.dart';
import 'package:rekrab/ui/action_bar.dart';

void main() {
  testWidgets('scrolling goes from one round raise to the next', (tester) async {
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

  testWidgets('round sizes are further apart in bigger pots', (tester) async {
    Future<List<int>> sizes(int bb, int start, int notches) async {
      final hand = HoldemHand(
          stacks: List.filled(6, 2000),
          button: 3,
          smallBlind: bb ~/ 2,
          bigBlind: bb);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ActionBar(
              key: ValueKey(hand),
              keys: Keybinds(),
              hand: hand,
              onAction: (_) {},
              openSize: start / bb,
              onOpenSize: (_) {}),
        ),
      ));
      final mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(tester.getCenter(find.byType(Slider)));
      final seen = <int>[];
      for (var i = 0; i < notches.abs(); i++) {
        await tester.sendEventToBinding(
            mouse.scroll(Offset(0, notches > 0 ? -100 : 100)));
        await tester.pump();
        final label = tester
            .widgetList<Text>(find.textContaining('Raise to '))
            .single
            .data!;
        seen.add(int.parse(RegExp(r'\d+').firstMatch(label)![0]!));
      }
      return seen;
    }

    expect(await sizes(2, 5, 3), [6, 7, 8]);
    expect(await sizes(2, 18, 4), [19, 20, 25, 30]);
    expect(await sizes(2, 25, -3), [20, 19, 18]);
    expect(await sizes(5, 13, 3), [15, 20, 25]);
    expect(await sizes(5, 13, -2), [10, 10]);
    expect(await sizes(10, 93, 4), [95, 100, 110, 120]);
    expect(await sizes(20, 50, 2), [60, 70]);
    expect(await sizes(10, 480, 3), [500, 550, 600]);
    expect(await sizes(10, 210, -3), [200, 190, 180]);
  });

  testWidgets('dragging the slider lands on round sizes', (tester) async {
    final hand = HoldemHand(
        stacks: List.filled(6, 487), button: 3, smallBlind: 2, bigBlind: 5);
    PlayerAction? taken;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ActionBar(
            keys: Keybinds(),
            hand: hand,
            onAction: (a) => taken = a,
            openSize: 3,
            onOpenSize: (_) {}),
      ),
    ));
    final slider = tester.getRect(find.byType(Slider));
    for (var part = .15; part < .9; part += .07) {
      await tester.tapAt(
          Offset(slider.left + slider.width * part, slider.center.dy));
      await tester.pump();
      await tester.tap(find.textContaining('Raise to '));
      expect(taken!.to % 5, 0);
    }
    await tester.tapAt(slider.centerRight - const Offset(2, 0));
    await tester.pump();
    await tester.tap(find.textContaining('All in '));
    expect(taken!.to, 487);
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

  testWidgets('a bet is remembered as a part of the pot', (tester) async {
    var size = .5;
    Future<void> show(HoldemHand hand) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: ActionBar(
                key: ValueKey(hand),
                keys: Keybinds(),
                hand: hand,
                onAction: (_) {},
                openSize: 3,
                onOpenSize: (_) => fail('not an open'),
                betSize: size,
                onBetSize: (s) => size = s),
          ),
        ));

    /// On the flop against the big blind, with the hero on the button.
    HoldemHand flop(int raise) {
      final hand = HoldemHand(
          stacks: List.filled(6, 2000),
          button: 0,
          smallBlind: 2,
          bigBlind: 5);
      while (hand.toAct != 0) {
        hand.act(const PlayerAction.fold());
      }
      hand
        ..act(PlayerAction.raise(raise))
        ..act(const PlayerAction.fold())
        ..act(const PlayerAction.call())
        ..advance()
        ..act(const PlayerAction.call());
      expect(hand.street, Street.flop);
      expect(hand.toAct, 0);
      return hand;
    }

    // The pot is 42, and then 122.
    await show(flop(20));
    await tester.tap(find.text('Bet 21 (R)'));
    expect(size, .5);
    await tester.tap(find.text('¾ pot'));
    await tester.pump();
    await tester.tap(find.text('Bet 32 (R)'));
    expect(size, .75);
    await show(flop(60));
    expect(find.text('Bet 92 (R)'), findsOneWidget);
    await tester.tap(find.text('All in'));
    await tester.pump();
    await tester.tap(find.textContaining('All in 1940'));
    expect(size, .75);
  });
}
