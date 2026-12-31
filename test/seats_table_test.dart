import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/l10n.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/seats_table.dart';

import 'portraits.dart';

void main() {
  testWidgets('the menu shows a table until opponent types are on',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    final game = Game(random: Random(1));
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: RekrabApp(game: game)));
    await tester.pumpAndSettle();

    Future<void> shot(String name) async {
      expect(tester.takeException(), isNull);
      final shots = Platform.environment['REKRAB_SHOTS'];
      if (shots == null) return;
      await loadPortraits(tester);
      final view = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final png = await (await view.toImage())
            .toByteData(format: ui.ImageByteFormat.png);
        File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    expect(find.byType(SeatsTable), findsOneWidget);
    expect(find.byType(SegmentedButton<PlayerType>), findsNothing);
    await tester.tap(find.text(game.nameOf(3)));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'WWWWWWWWWWWW');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(game.nameOf(3), 'WWWWWWWWWWWW');
    await shot('60_seats');

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(game.useTypes, isTrue);
    expect(find.byType(SeatsTable), findsNothing);
    expect(find.byType(SegmentedButton<PlayerType>), findsNWidgets(5));
    game
      ..setType(1, PlayerType.reg)
      ..setLanguage(Language.cs);
    await tester.pumpAndSettle();
    await shot('61_types');
  });
}
