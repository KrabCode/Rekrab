import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/crab_button.dart';
import 'package:rekrab/ui/table_screen.dart';

void main() {
  testWidgets('the crab fades in and out at the table', (tester) async {
    final game = Game();
    await tester.pumpWidget(MaterialApp(home: TableScreen(game: game)));
    double opacity() => tester
        .widget<Opacity>(find.ancestor(
            of: find.byType(CrabButton), matching: find.byType(Opacity)))
        .opacity;
    expect(find.byType(CrabButton), findsNothing);

    game
      ..stack = 640
      ..setVolume(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(opacity(), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(opacity(), 1);

    await tester.tap(find.byType(CrabButton));
    expect(game.stack, 1000);
    await tester.pumpAndSettle();
    expect(find.byType(CrabButton), findsNothing);
  });
}
