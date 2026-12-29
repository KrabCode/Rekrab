import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/keybinds.dart';
import 'package:rekrab/game/save_file.dart';
import 'package:rekrab/main.dart';

void main() {
  const x = KeyBind(PhysicalKeyboardKey.keyX, LogicalKeyboardKey.keyX);

  test('a key in use moves, and no action is left without one', () {
    final keys = Keybinds()
      ..set(KeyAction.fold,
          const KeyBind(PhysicalKeyboardKey.keyC, LogicalKeyboardKey.keyC));
    expect(keys.label(KeyAction.fold), 'C');
    expect(keys.label(KeyAction.call), 'F');
    // Full screen has another key left.
    keys.set(KeyAction.raise,
        const KeyBind(PhysicalKeyboardKey.f11, LogicalKeyboardKey.f11));
    expect(keys.label(KeyAction.fullscreen), 'Alt+Enter');
    keys.reset();
    expect(keys.toJson(), isEmpty);
    expect(keys.label(KeyAction.fullscreen), 'F11');
    expect(keys.label(KeyAction.zoomIn), 'Ctrl++');
  });

  test('a second key works next to the first', () {
    const c = KeyBind(PhysicalKeyboardKey.keyC, LogicalKeyboardKey.keyC);
    const f = KeyBind(PhysicalKeyboardKey.keyF, LogicalKeyboardKey.keyF);
    final keys = Keybinds();
    String both(KeyAction a) => '${keys.label(a)} ${keys.secondLabel(a)}';
    expect(keys.set(KeyAction.fold, c, 1), isFalse);
    expect(keys.set(KeyAction.fold, f, 1), isFalse);
    expect(keys.toJson(), isEmpty);
    expect(keys.set(KeyAction.fold, x, 1), isTrue);
    expect(both(KeyAction.fold), 'F X');
    expect(keys.set(KeyAction.fold, x), isTrue);
    expect(both(KeyAction.fold), 'X F');
    expect(keys.set(KeyAction.call, f, 1), isTrue);
    expect(both(KeyAction.call), 'C F');
    expect(both(KeyAction.fold), 'X ');
    final again = Keybinds()..load(keys.toJson());
    expect(again.secondLabel(KeyAction.call), 'F');
  });

  test('changed keys are saved', () {
    final dir = Directory.systemTemp.createTempSync('rekrab');
    addTearDown(() => dir.deleteSync(recursive: true));
    final save = SaveFile('${dir.path}/save.json');
    Game(save: save).setKey(KeyAction.fold, x);
    final game = Game(save: save);
    expect(game.keys.label(KeyAction.fold), 'X');
    expect(game.keys.label(KeyAction.call), 'C');
    game.resetKeys();
    expect(Game(save: save).keys.label(KeyAction.fold), 'F');
  });

  testWidgets('keys can be changed in the settings', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var toggled = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('rekrab/window'), (call) async {
      if (call.method == 'toggleFullscreen') toggled++;
      return null;
    });
    final game = Game(random: Random(5))..setGradeLive(false);
    await tester.pumpWidget(RekrabApp(game: game));
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(toggled, 2);

    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keys'));
    await tester.pumpAndSettle();
    Future<void> press(KeyAction action, LogicalKeyboardKey key,
        [int slot = 0]) async {
      await tester.tap(find.byKey(ValueKey((action, slot))));
      await tester.pump();
      expect(find.text('Press a key'), findsOneWidget);
      await tester.sendKeyEvent(key);
      await tester.pump();
      expect(find.text('Press a key'), findsNothing);
    }

    // Escape only stops waiting, and a key does nothing else while waiting.
    await press(KeyAction.fold, LogicalKeyboardKey.escape);
    expect(game.keys.label(KeyAction.fold), 'F');
    await press(KeyAction.fold, LogicalKeyboardKey.space);
    expect(game.keys.label(KeyAction.fold), 'Space');
    expect(game.keys.label(KeyAction.next), 'F');
    await press(KeyAction.raise, LogicalKeyboardKey.f11);
    expect(toggled, 2);
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(game.keys.toJson(), isEmpty);

    await press(KeyAction.fold, LogicalKeyboardKey.keyX);
    await press(KeyAction.raise, LogicalKeyboardKey.keyT);
    await press(KeyAction.fold, LogicalKeyboardKey.keyQ, 1);
    expect(game.keys.label(KeyAction.fold), 'X');
    expect(game.keys.secondLabel(KeyAction.fold), 'Q');
    // The only key of another action cannot be taken for nothing.
    await tester.tap(find.byKey(const ValueKey((KeyAction.raise, 1))));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.pump();
    expect(find.text('Press a key'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey((KeyAction.zoomIn, 0))));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    expect(find.text('Press a key'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(find.text('Ctrl+B'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(game.zoom, 1.1);
    game.setZoom(1);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Sit down'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    while (!game.canQueue || game.hand!.toCall(hero) == 0) {
      if (game.heroToAct) game.act(const PlayerAction.call());
      if (!game.handRunning) game.deal();
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    expect(find.text('Fold (X)'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    expect(game.queued, isNull);
    // Another layout prints something else on the same key.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyY,
        physicalKey: PhysicalKeyboardKey.keyX);
    expect(game.queued?.move, Move.fold);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    expect(game.queued, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    expect(game.queued?.move, Move.raise);
    game.leave();
    await tester.pump(const Duration(seconds: 6));
  });
}
