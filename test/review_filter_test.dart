import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/hand_record.dart';
import 'package:rekrab/ui/review_screen.dart';

HandRecord _hand(int number, String stakes, int net, Grade grade,
        [double cost = 0]) => HandRecord(
      number: number,
      date: DateTime(2026),
      stakes: stakes,
      position: 'BTN',
      hole: const [51, 50],
      board: const [],
      net: net,
      log: const [],
      decisions: [
        Decision(
            street: Street.preflop,
            pot: 15,
            toCall: 10,
            board: const [],
            chosen: 'Call 10',
            best: 'Fold',
            grade: grade,
            cost: cost,
            reason: ''),
      ],
    );

void main() {
  testWidgets('the review can show only big hands, or only costly mistakes',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1600, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hands = [
      _hand(5, '5/10', -199, Grade.mistake, 50),
      _hand(4, '5/10', 200, Grade.good),
      _hand(3, '5/10', -201, Grade.blunder, 49),
      _hand(2, '1/2', 41, Grade.good),
      _hand(1, '10/20', 390, Grade.good),
    ];
    await tester.pumpWidget(
        MaterialApp(home: ReviewScreen(game: Game(), hands: hands)));
    List<String> shown() => [
          for (final net in ['-199', '+200', '-201', '+41', '+390'])
            if (find
                .descendant(
                    of: find.byType(ListView).first, matching: find.text(net))
                .evaluate()
                .isNotEmpty)
              net
        ];
    expect(shown(), hasLength(5));
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(shown(), ['+200', '-201', '+41']);
    expect(find.text('Hand 4'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    // It counts what the mistake cost, not how the hand ended.
    expect(shown(), ['-199']);
    expect(find.text('Hand 5'), findsOneWidget);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(shown(), ['-199', '-201']);
  });
}
