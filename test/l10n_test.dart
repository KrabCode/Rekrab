import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/engine/evaluator.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/keybinds.dart';
import 'package:rekrab/game/save_file.dart';
import 'package:rekrab/game/patch_notes.dart';
import 'package:rekrab/game/stats.dart';
import 'package:rekrab/game/updater.dart';
import 'package:rekrab/l10n.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/review_screen.dart';
import 'package:rekrab/ui/stats_screen.dart';
import 'package:rekrab/ui/types_dialog.dart';

import 'lineup.dart';

/// English words that are not poker terms, so none may be left over.
final _english = RegExp(
    r'\b(the|is|from|facing|over|and|around|enough|needed|free|wins?|shows?|'
    r'posts?|folds|raises|calls|checks|bets|with|left|of|good|big|board suits|small)\b',
    caseSensitive: false);

void main() {
  tearDown(() => language = Language.en);

  test('every text is translated', () {
    final used = RegExp(r"\bt\(\s*'((?:[^'\\]|\\.)*)'");
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || file.path.endsWith('l10n.dart')) continue;
      for (final m in used.allMatches(file.readAsStringSync())) {
        expect(words.keys, contains(m[1]!.replaceAll(r'\n', '\n')), reason: file.path);
      }
    }
    expect(words.keys, containsAll(Leak.values.map((l) => l.label)));
    for (final (_, lines) in patchNotes) {
      expect(words.keys, containsAll(lines));
    }
    for (final a in KeyAction.values.skip(3)) {
      expect(words.keys, contains(a.label));
    }
    for (final MapEntry(:key, value: (cs, uk)) in words.entries) {
      int gaps(String s) => '{}'.allMatches(s).length;
      expect(gaps(cs), gaps(key), reason: cs);
      expect(gaps(uk), gaps(key), reason: uk);
    }
  });

  test('numbers follow the rules of the language', () {
    language = Language.cs;
    expect([1, 3, 5, 22].map(handCount),
        ['1 handa', '3 handy', '5 hand', '22 hand']);
    expect(netIn('+18', 1), '+18 za 1 handu');
    language = Language.uk;
    expect([1, 3, 5, 12, 21, 22].map(handCount), [
      '1 роздача', '3 роздачі', '5 роздач', '12 роздач', '21 роздача', //
      '22 роздачі',
    ]);
  });

  test('notes, logs and hands leave no English behind', () async {
    final notes = <String>{}, logs = <String>{}, made = <String>{};
    for (var seed = 0; seed < 4; seed++) {
      final random = Random(seed);
      final game = Game(
          random: random,
          pace: 0,
          grader: (view, action, types, random) async =>
              review(view, action, types, random,
                  rollouts: 24, depth: Depth.quick))
        ..setUseTypes(true)
        ..setAllTypes(PlayerType.values[seed])
        ..sitDown();
      for (var n = 0; n < 25; n++) {
        while (game.handRunning) {
          if (game.heroToAct) {
            final h = game.hand!;
            final roll = random.nextInt(10);
            game.act(roll == 0
                ? const PlayerAction.fold()
                : roll < 4 && h.canRaise(hero)
                    ? PlayerAction.raise((h.currentBet * 3 + 5 * roll * roll)
                        .clamp(h.minRaiseTo(hero), h.maxRaiseTo(hero)))
                    : const PlayerAction.call());
          }
          await Future<void>.delayed(Duration.zero);
        }
        await game.graded;
        game
          ..rekrab()
          ..rebuy()
          ..deal();
      }
      game.leave();
      for (final h in game.history) {
        notes.addAll(h.decisions.map((d) => d.reason));
        logs.addAll(h.log.where((l) => !l.contains(':')));
      }
    }
    for (var i = 0; i < 20000; i++) {
      final deck = List.generate(52, (c) => c)..shuffle(Random(i));
      made.add(describe(evaluate(deck.take(7).toList())));
    }
    expect(notes.length, greaterThan(50));
    notes.addAll([
      'Dry board, bet small.', 'Wet board, bet big.', //
      'Stations call too much.', 'Nits fold too much.', //
      'Nits rarely bluff.', 'LAGs bluff a lot.', //
      'A smaller bluff risks less.',
      'This board suits the raiser.', 'This board suits the caller.',
    ]);
    for (final l in [Language.cs, Language.uk]) {
      language = l;
      for (final note in notes) {
        expect(reasonText(note), isNot(matches(_english)), reason: note);
      }
      for (final line in logs) {
        final rest = line.substring(line.indexOf(' ') + 1);
        expect(logText(rest), isNot(matches(_english)), reason: line);
      }
      for (final hand in made) {
        expect(madeHandText(hand), isNot(matches(_english)), reason: hand);
      }
    }
    language = Language.cs;
    expect(madeHandText('two pair, sixes and fives'), 'two pair, 6 a 5');
    expect(madeHandText('three threes'), 'trips 3');
    expect(reasonText('AQs from UTG is a fold facing a tight BTN re-raise.'),
        'AQs z UTG je fold proti tight re-raise z BTN.');
    language = Language.uk;
    expect(logText('raises to 15, all in'), 'raise до 15, all in');
    expect(logText('win 30'), 'забирає 30');
    language = Language.en;
    expect(logText('raise to 15'), 'raises to 15');
    expect(logText('raises to 15'), 'raises to 15');
    expect(logText('left the table'), 'left the table');
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('the language is saved', () {
    final dir = Directory.systemTemp.createTempSync('rekrab');
    addTearDown(() => dir.deleteSync(recursive: true));
    final save = SaveFile('${dir.path}/save.json');
    Game(save: save).setLanguage(Language.uk);
    language = Language.en;
    Game(save: save);
    expect(language, Language.uk);
  });

  for (final l in Language.values) {
    testWidgets('the screens fit ${l.name}', (tester) async {
      final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
      await tester.runAsync(() => (FontLoader('Bahnschrift')
            ..addFont(Future.value(ByteData.sublistView(font))))
          .load());
      tester.view
        ..physicalSize = const Size(1280, 720)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> shot(String name) async {
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        // Buttons cut text off without an error.
        for (final e in find.byType(RichText).evaluate()) {
          final box = e.renderObject! as RenderParagraph;
          if (box.maxLines == 1 || box.size.width < box.getMinIntrinsicWidth(99) - 1) {
            expect(box.didExceedMaxLines, isFalse,
                reason: box.text.toPlainText());
          }
        }
        final shots = Platform.environment['REKRAB_SHOTS'];
        if (shots == null) return;
        final view = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('shot')));
        await tester.runAsync(() async {
          final png = await (await view.toImage())
              .toByteData(format: ui.ImageByteFormat.png);
          File('$shots/40_${l.name}_$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      final game = Game(
          random: Random(5),
          grader: (view, action, types, random) async =>
              review(view, action, types, random, rollouts: 60));
      final updater = Updater(version: '1.0.9', folder: '');
      await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('shot'),
          child: RekrabApp(game: game, updater: updater)));
      await tester.tap(find.byIcon(Icons.settings));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.label));
      await tester.pump();
      expect(find.text(t('Game speed')), findsOneWidget);
      await shot('settings');
      await tester.tap(find.text(t('Keys')));
      await tester.pumpAndSettle();
      await shot('keys');
      await tester.tap(find.text(t('Done')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('Back')));
      await tester.pumpAndSettle();
      await shot('lobby_plain');
      game
        ..setUseTypes(true)
        ..stack = 640
        ..setVolume(0);
      await shot('lobby');
      await tester.tap(find.byIcon(Icons.help_outline));
      await tester.pumpAndSettle();
      await shot('types');
      for (final type in PlayerType.values) {
        expect(find.text(typeText(type)), findsOneWidget);
      }
      await tester.tap(find.text(t('Done')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle(const Duration(milliseconds: 20));
      if (game.canQueue && game.hand!.canRaise(hero)) {
        game.choose(PlayerAction.raise(game.hand!.maxRaiseTo(hero)));
        await shot('queued');
        game.unqueue();
      }
      var folded = false;
      while (game.handRunning) {
        if (game.heroToAct) game.act(const PlayerAction.call());
        await tester.pump(const Duration(milliseconds: 200));
      }
      await shot('over');
      await tester.pump(const Duration(seconds: 2));
      // Calling everything soon makes a mistake for the stats.
      bool clean() =>
          PlayerStats(game.history).leaks.values.every((l) => l.isEmpty);
      for (var n = 0; n < 20 && clean(); n++) {
        game.deal();
        while (game.handRunning) {
          if (game.heroToAct) game.act(const PlayerAction.call());
          await tester.pump(const Duration(milliseconds: 200));
        }
        await tester.pump(const Duration(seconds: 2));
      }
      for (var n = 0; n < 10 && !folded; n++) {
        game.deal();
        while (game.handRunning && !folded) {
          if (game.heroToAct) {
            game.act(game.hand!.toCall(hero) > 0
                ? const PlayerAction.fold()
                : const PlayerAction.call());
          }
          await tester.pump(const Duration(milliseconds: 100));
          folded = game.handRunning && game.heroFolded;
        }
      }
      expect(folded, isTrue);
      await shot('folded');
      await tester.tap(find.text(t('Review hands')));
      await tester.pumpAndSettle(const Duration(milliseconds: 20));
      await shot('review');
      await tester.tap(find.text(t('Back')));
      await tester.pumpAndSettle(const Duration(milliseconds: 20));
      openStats(tester.element(find.text(t('Review hands'))), game);
      await tester.pumpAndSettle(const Duration(milliseconds: 20));
      await shot('stats');
      final leak = PlayerStats(game.history)
          .leaks
          .entries
          .firstWhere((e) => e.value.isNotEmpty)
          .key;
      await tester.tap(find.text(t(leak.label)));
      await tester.pumpAndSettle(const Duration(milliseconds: 20));
      expect(find.byType(ReviewScreen), findsOneWidget);
      game.leave();
      await tester.pump(const Duration(seconds: 6));
    });
  }
}
