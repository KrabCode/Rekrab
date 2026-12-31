import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/hand_record.dart';
import 'package:rekrab/ui/mini_table.dart';
import 'package:rekrab/ui/playing_card.dart';
import 'package:rekrab/ui/review_screen.dart';
import 'package:rekrab/ui/theme.dart';

HandRecord _hand(List<String> log) => HandRecord(
      number: 1,
      date: DateTime(2026),
      stakes: '2/5',
      position: 'BTN',
      hole: parseCards('Ac As'),
      board: parseCards('9d 5c 7s 5s 5h'),
      net: -500,
      log: log,
      decisions: const [],
    );

void main() {
  testWidgets('the review ends with the showdown, winning cards bright',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hand = _hand(const [
      'Hero shows A♣ A♠, a full house, fives over aces',
      'Finn shows 9♥ 9♠, a full house, nines over fives',
      'Finn wins 1015',
    ]);
    await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: ReviewScreen(game: Game(), hands: [hand])));
    expect(find.text('Showdown'), findsOneWidget);
    final cards = tester.widgetList<PlayingCard>(find.descendant(
        of: find.byType(MiniShowdown), matching: find.byType(PlayingCard)));
    final bright = {for (final c in cards) if (!c.dim) cardText(c.card!)};
    expect(cards, hasLength(9));
    expect(bright, hasLength(5));
    expect(bright, containsAll(['9♥', '9♠', '9♦']));
    expect(bright, isNot(contains('A♣')));
  });

  testWidgets('a hand without a showdown has no picture of one',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: ReviewScreen(
            game: Game(), hands: [_hand(const ['Finn wins 20'])])));
    expect(find.text('Showdown'), findsNothing);
  });
}
