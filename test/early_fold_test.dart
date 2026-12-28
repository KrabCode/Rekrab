import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/ui/table_screen.dart';
import 'package:rekrab/ui/theme.dart';

void main() {
  testWidgets('a fold can be queued before the flop', (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = Game(random: Random(5))..setGradeLive(false);
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(theme: buildTheme(), home: TableScreen(game: game))));
    game.sitDown();
    await tester.pump();
    expect(game.canQueueFold, isTrue);
    final early = tester.getRect(find.text('Fold (F)'));

    await tester.tap(find.text('Fold (F)'));
    await tester.pump();
    expect(game.foldQueued, isTrue);
    expect(game.heroFolded, isFalse);
    final shots = Platform.environment['REKRAB_SHOTS'];
    if (shots != null) {
      await tester.pump(const Duration(milliseconds: 250));
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final png = await (await view.toImage())
            .toByteData(format: ui.ImageByteFormat.png);
        File('$shots/22_early_fold.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.tap(find.text('Folding (undo)'));
    await tester.pump();
    expect(game.foldQueued, isFalse);

    while (!game.heroToAct) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    expect(tester.getRect(find.text('Fold (F)')).center.dx,
        closeTo(early.center.dx, 1));
    expect(tester.getRect(find.text('Fold (F)')).center.dy,
        closeTo(early.center.dy, 1));
    game.leave();
    await tester.pump(const Duration(seconds: 5));

    game.sitDown();
    while (!game.canQueueFold) {
      expect(game.heroToAct, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    expect(game.foldQueued, isTrue);
    while (!game.heroFolded) {
      expect(game.heroToAct, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(game.hand!.events.where((e) => e.seat == hero).last.kind,
        EventKind.fold);
    game.leave();
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(() => game.graded);
  });
}
