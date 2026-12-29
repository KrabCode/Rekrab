import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/hand_record.dart';
import 'package:rekrab/ui/mini_table.dart';
import 'package:rekrab/ui/tag_chip.dart';

void main() {
  testWidgets('the review only shows players who are still involved',
      (tester) async {
    final table = TableSnapshot.fromJson({
      'button': 1,
      'stacks': [470, 500, 495, 440, 470, 500],
      'bets': [30, 0, 5, 0, 30, 0],
      'live': [true, false, false, false, true, false],
      'pfr': 3,
    });
    const decision = Decision(
        street: Street.flop,
        pot: 65,
        toCall: 0,
        board: [],
        chosen: 'Check',
        best: 'Check',
        grade: Grade.good,
        reason: '');
    final hand = HandRecord(
        number: 1,
        date: DateTime(2026),
        stakes: '2/5',
        position: 'UTG',
        hole: const [51, 50],
        board: const [],
        net: 0,
        log: const [],
        decisions: const [decision]);
    await tester.pumpWidget(MaterialApp(
        home: Center(child: MiniTable(Game(), hand, decision, table))));
    // Coral folded, but the chips are still in front.
    for (final name in ['Hero', 'Coral', 'Pearl']) {
      expect(find.text(name), findsOneWidget);
    }
    for (final name in ['Finn', 'Marlow', 'Oyster']) {
      expect(find.text(name), findsNothing);
    }
    expect(find.byType(PfrChip), findsNothing);
    expect(find.text('D'), findsOneWidget);
  });
}
