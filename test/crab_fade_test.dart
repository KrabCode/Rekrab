import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/crab_button.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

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

  testWidgets('a re-buy is offered above 1000, without the crab',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    final game = Game(random: Random(1))
      ..stack = 1400
      ..sitDown()
      ..tableStack = 320;
    await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: TableScreen(game: game)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CrabButton), findsNothing);
    expect(find.text('Up to 500 after this hand'), findsOneWidget);
    await tester.tap(find.text('Re-buy'));
    await tester.pump();
    expect(game.rebuyQueued, isTrue);
    expect(find.text('After this hand (undo)'), findsOneWidget);
    if (Platform.environment['REKRAB_SHOTS'] case final shots?) {
      await tester.runAsync(() async {
        final view = tester.renderObject<RenderRepaintBoundary>(
            find.byType(RepaintBoundary).first);
        final png = await (await view.toImage())
            .toByteData(format: ImageByteFormat.png);
        File('$shots/13_rebuy.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    game.leave();
    await tester.pump(const Duration(seconds: 5));
  });
}
