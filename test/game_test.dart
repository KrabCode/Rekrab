import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/bots/table_view.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/grading.dart';
import 'package:rekrab/game/save_file.dart';
import 'package:rekrab/game/sounds.dart';

import 'lineup.dart';

Future<void> until(bool Function() done) async {
  for (var i = 0; i < 5000 && !done(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(done(), isTrue);
}

Future<Decision> quickGrader(TableView view, PlayerAction action,
        List<PlayerType?> types, Random random) async =>
    review(view, action, types, random, rollouts: 5, depth: Depth.quick);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('rekrab'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('plays, refills, records and survives a restart', () async {
    final path = '${dir.path}/save.json';
    final game = Game(save: SaveFile(path), random: Random(3), pace: 0, grader: quickGrader)
      ..setStakes(3)
      ..setType(1, PlayerType.tag)
      ..sitDown();
    var decided = 0;
    var expected = 0;
    for (var n = 0; n < 40; n++) {
      final before = game.stack;
      while (game.handRunning) {
        await until(() => game.heroToAct || !game.handRunning);
        if (game.heroToAct) {
          decided++;
          game.act(n.isEven
              ? const PlayerAction.call()
              : const PlayerAction.fold());
        }
      }
      expected += game.stack - before;
      if (game.tableStack == 0) {
        game.deal();
        expect(game.handRunning, isFalse);
      }
      if (game.stack < 500) game.rekrab();
      if (game.tableStack == 0) game.rebuy();
      if (n < 39) game.deal();
    }
    await game.graded;
    expect(game.sessionHands, 40);
    expect(game.sessionNet, expected);
    expect(game.history.length, 40);
    expect(game.history.expand((h) => h.decisions).length, decided);

    final again = Game(save: SaveFile(path));
    expect(again.stack, game.stack);
    expect(again.stakesIndex, 3);
    expect(again.types, game.types);
    expect(again.results, game.results);
    expect(again.nets, game.nets);
    expect(again.rekrabs, game.rekrabs);
    expect(again.rekrabs, isNotEmpty);
    expect(again.nets.fold(0, (a, b) => a + b), expected);
    expect(again.history.first.toJson(), game.history.first.toJson());
  });

  test('rekrab mid-hand waits until the hand is over', () async {
    final game = Game(random: Random(1), pace: 0, grader: quickGrader)
      ..stack = 400
      ..sitDown()
      ..rekrab();
    expect(game.rekrabQueued, isTrue);
    expect(game.heroStack, lessThanOrEqualTo(400));
    while (game.handRunning) {
      await until(() => game.heroToAct || !game.handRunning);
      game.act(const PlayerAction.fold());
    }
    expect(game.stack, 1000);
    expect(game.rekrabQueued, isFalse);
    expect(game.rekrabs, [1]);
  });

  test('refills by itself after a hand that ends below 1000', () async {
    final path = '${dir.path}/save.json';
    expect(Game().autoRefill, isFalse);
    Game(save: SaveFile(path)).setAutoRefill(true);
    expect(Game(save: SaveFile(path)).autoRefill, isTrue);

    for (final auto in [true, false]) {
      final game = Game(random: Random(1), pace: 0, grader: quickGrader)
        ..setAutoRefill(auto)
        ..stack = 700
        ..sitDown();
      while (game.handRunning) {
        if (game.heroToAct) game.act(const PlayerAction.fold());
        await Future<void>.delayed(Duration.zero);
      }
      expect(game.stack, auto ? 1000 : lessThan(1000));
      expect(game.tableStack, auto ? 1000 : lessThan(1000));
      // The graph only restarts when the player asks for chips.
      expect(game.rekrabs, isEmpty);
      game.leave();
    }

    final broke = Game()
      ..stack = 0
      ..setAutoRefill(true);
    expect(broke.stack, 1000);
  });

  test('hands folded before the flop can be skipped', () async {
    final path = '${dir.path}/save.json';
    expect(Game().skipFolded, isFalse);
    Game(save: SaveFile(path)).setSkipFolded(true);
    expect(Game(save: SaveFile(path)).skipFolded, isTrue);

    for (final live in [true, false]) {
      final graded = Completer<void>();
      final game = Game(
          random: Random(1),
          pace: .1,
          grader: (view, action, types, random) async {
            await graded.future;
            return quickGrader(view, action, types, random);
          })
        ..setSkipFolded(true)
        ..setGradeLive(live)
        ..setSpeed(50)
        ..sitDown();
      while (!game.heroToAct) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      // Slow enough that only skipping can finish the hand in time.
      game
        ..setSpeed(.001)
        ..choose(const PlayerAction.fold());
      expect(game.heroFolded, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(game.handRunning, live, reason: 'waits for a live grade');
      graded.complete();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(game.handRunning, live, reason: 'leaves time to read it');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(game.handRunning, isFalse);
      game.leave();
    }
  });

  test('the next hand waits until a skipped fold can be read', () async {
    final path = '${dir.path}/save.json';
    expect(Game().resultPause, 2.5);
    Game(save: SaveFile(path)).setResultPause(6);
    final game = Game(
        save: SaveFile(path), random: Random(1), pace: .1, grader: quickGrader)
      ..setSkipFolded(true)
      ..setGradeLive(false)
      ..setAutoDeal(true)
      ..setSpeed(50)
      ..sitDown();
    // Folds until one is graded well enough not to hold the table.
    for (var n = 0; n < 40; n++) {
      while (game.handRunning && !game.heroToAct) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      final h = game.hand!;
      if (game.heroToAct && h.toCall(hero) > 0) {
        final clock = Stopwatch()..start();
        game.choose(const PlayerAction.fold());
        await game.graded;
        if (!game.decisions.any((d) => d.grade.index >= 2)) {
          while (identical(game.hand, h) && clock.elapsedMilliseconds < 2000) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
          expect(clock.elapsedMilliseconds, inInclusiveRange(595, 1700));
          game.leave();
          return;
        }
      }
      game.leave();
      game.sitDown();
    }
    fail('no fold to read');
  });

  test('sounds follow actions, exist, and can be muted', () async {
    for (final muted in [false, true]) {
      final heard = <HandEvent>[];
      var wins = 0;
      final game = Game(random: Random(1), pace: 0, grader: quickGrader, onAction: heard.add, onWin: () => wins++)
        ..setVolume(muted ? 0 : 1)
        ..sitDown();
      while (game.handRunning) {
        await until(() => game.heroToAct || !game.handRunning);
        game.act(const PlayerAction.call());
      }
      final actions =
          game.hand!.events.where((e) => e.kind != EventKind.blind);
      expect(heard, muted ? isEmpty : actions.toList());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(wins, muted ? 0 : 1);
      for (final name in [...heard.expand(soundsFor), 'win']) {
        expect(File('assets/sounds/$name.wav').existsSync(), isTrue);
      }
    }
  });

  test('a save from the first version still loads', () {
    final path = '${dir.path}/save.json';
    // It was the third of four then, and is the first now.
    Game(save: SaveFile(path)).setStakes(2);
    final json = SaveFile(path).read()!
      ..remove('newStakes')
      ..remove('volume')
      ..remove('useTypes')
      ..remove('lineups')
      ..['sound'] = false
      ..['levels'] = ['shrimp', 'lobster', 'shark', 'lobster', 'shark'];
    SaveFile(path).write(json);
    final game = Game(save: SaveFile(path));
    expect(game.stakes.name, '5/10');
    expect(game.volume, 0);
    game.setVolume(.8);
    game.saveVolume();
    expect(Game(save: SaveFile(path)).volume, .8);
    expect(game.useTypes, isTrue);
  });

  test('every stake has its own types to change, and names stay', () {
    final path = '${dir.path}/save.json';
    int count(Game game, int stakes, PlayerType type) {
      game.setStakes(stakes);
      return game.types.where((t) => t == type).length;
    }

    final game = Game(save: SaveFile(path))..setName(1, 'Humr');
    expect([for (var i = 0; i < 4; i++) count(game, i, PlayerType.station)],
        [2, 2, 2, 0]);
    expect([for (var i = 0; i < 4; i++) count(game, i, PlayerType.reg)],
        [0, 0, 0, 5]);
    game
      ..setStakes(0)
      ..setAllTypes(PlayerType.nit)
      ..setStakes(2)
      ..setType(1, PlayerType.lag);
    final again = Game(save: SaveFile(path));
    expect(again.types[1], PlayerType.lag);
    expect(count(again, 0, PlayerType.nit), 5);
    expect(count(again, 1, PlayerType.station), 2);
    expect(count(again, 3, PlayerType.reg), 5);
    expect(again.names[1], 'Humr');

    expect(again.lineupChanged, isFalse);
    again.setStakes(2);
    expect(again.lineupChanged, isTrue);
    again.resetLineup();
    expect(again.lineupChanged, isFalse);
    expect(again.types[1], PlayerType.station);
    expect(count(again, 0, PlayerType.nit), 5);
  });

  test('everyone is a regular until types are turned on', () async {
    final path = '${dir.path}/save.json';
    final seen = <List<PlayerType?>>[];
    final game = Game(
        save: SaveFile(path),
        random: Random(3),
        pace: 0,
        grader: (view, action, types, random) {
          seen.add(types);
          return quickGrader(view, action, types, random);
        })
      ..setAllTypes(PlayerType.station);
    expect(game.useTypes, isFalse);
    Future<void> play() async {
      while (game.handRunning) {
        await until(() => game.heroToAct || !game.handRunning);
        if (game.heroToAct) {
          game.act(game.hand!.toCall(hero) > 50
              ? const PlayerAction.fold()
              : const PlayerAction.call());
        }
      }
    }

    game.sitDown();
    // Turning them on in the middle of a hand waits for the next one.
    game.setUseTypes(true);
    await play();
    await game.graded;
    expect(seen.expand((t) => t.skip(1)), everyElement(PlayerType.reg));
    expect(seen, isNotEmpty);
    expect(game.history.first.types, isEmpty);

    seen.clear();
    for (var n = 0; n < 20 && seen.isEmpty; n++) {
      game.deal();
      await play();
      await game.graded;
    }
    expect(seen.expand((t) => t.skip(1)), everyElement(PlayerType.station));
    expect(game.history.first.types[1], PlayerType.station);
    expect(Game(save: SaveFile(path)).useTypes, isTrue);
  });

  test('rekrab only tops up, and never takes chips away', () {
    final game = Game()..stack = 1500;
    expect(game.canRekrab, isFalse);
    game.rekrab();
    expect(game.stack, 1500);
    game
      ..stack = 999
      ..rekrab();
    expect(game.stack, 1000);
    expect(game.canRekrab, isFalse);
    expect(game.rekrabs, [0]);
  });

  test('a queued rekrab leaves a winning stack alone', () async {
    for (var seed = 0; seed < 200; seed++) {
      final game = Game(random: Random(seed), pace: 0, grader: quickGrader)
        ..stack = 900
        ..sitDown()
        ..rekrab();
      while (game.handRunning) {
        await until(() => game.heroToAct || !game.handRunning);
        if (!game.heroToAct) break;
        final h = game.hand!;
        game.act(h.canRaise(hero)
            ? PlayerAction.raise(h.maxRaiseTo(hero))
            : const PlayerAction.call());
      }
      final end = game.hand!.seats[hero].stack;
      expect(game.stack, max(end, 1000));
      expect(game.rekrabs, end < 1000 ? [1] : isEmpty);
      if (end > 1000) return;
    }
    fail('the hero never won a big pot');
  });

  test('background grading fills in the hand record, in order', () async {
    final game = Game(random: Random(4), pace: 0)
      ..setGradeLive(false)
      ..sitDown();
    var acted = 0;
    while (game.handRunning) {
      await until(() => game.heroToAct || !game.handRunning);
      if (!game.heroToAct) break;
      game.act(const PlayerAction.call());
      acted++;
    }
    await game.graded;
    final decisions = game.history.single.decisions;
    expect(game.grading, isFalse);
    expect(decisions.length, acted);
    expect(decisions.map((d) => d.street.index).toList(),
        [...decisions.map((d) => d.street.index)]..sort());
  });

  test('without the coach nothing is graded', () async {
    final path = '${dir.path}/save.json';
    expect(Game().coach, isTrue);
    var asked = 0;
    final game = Game(
        save: SaveFile(path),
        random: Random(1),
        pace: 0,
        grader: (view, action, types, random) {
          asked++;
          return quickGrader(view, action, types, random);
        })
      ..setCoach(null)
      ..sitDown();
    expect(Game(save: SaveFile(path)).coach, isFalse);
    var acted = 0;
    Future<void> play() async {
      while (game.handRunning) {
        await until(() => game.heroToAct || !game.handRunning);
        if (!game.heroToAct) break;
        game.act(const PlayerAction.call());
        acted++;
        expect(game.reading, game.coach);
      }
    }

    await play();
    expect(acted, greaterThan(0));
    expect(asked, 0);
    expect(game.history.first.decisions, isEmpty);
    expect(game.history.first.acted, isTrue);
    game
      ..setCoach(Effort.fast)
      ..rebuy();
    acted = 0;
    for (var n = 0; n < 5; n++) {
      game.deal();
      await play();
    }
    await game.graded;
    expect(asked, acted);
    expect(asked, greaterThan(0));
  });

  test('a grade or an opponent that fails does not stop the game', () async {
    var failed = 0;
    final game = Game(
        random: Random(1),
        pace: 0,
        grader: (_, __, ___, ____) async =>
            throw StateError('grade'),
        thinker: (_, __, ___, ____) async => throw StateError('thinker'),
        onError: (_, __) => failed++)
      ..sitDown();
    for (var n = 0; n < 5; n++) {
      while (game.handRunning) {
        await until(() => game.heroToAct || !game.handRunning);
        if (game.heroToAct) {
          game.act(const PlayerAction.call());
          await game.graded;
          expect(game.gradeFailed, isTrue);
        }
      }
      expect(game.grading, isFalse);
      game
        ..rekrab()
        ..rebuy()
        ..deal();
    }
    game.leave();
    expect(failed, greaterThan(5));
    expect(game.history.length, greaterThanOrEqualTo(5));
  });

  test('leaving mid-hand forfeits the pot', () async {
    final game = Game(random: Random(1), pace: 0, grader: quickGrader)..sitDown();
    await until(() => game.heroToAct || !game.handRunning);
    if (game.handRunning) {
      game.act(const PlayerAction.call());
      final left = game.hand!.seats[hero].stack;
      if (game.handRunning) {
        game.leave();
        expect(game.stack, left);
        expect(game.history.length, 1);
      }
    }
  });

  test('sits down with 100 big blinds, or everything', () {
    for (final (stakes, stack, chips) in [
      (0, 1000, 1000),
      (0, 1700, 1000),
      (1, 1000, 1000),
      (2, 7000, 5000),
      (3, 1000, 1000),
      (3, 50000, 10000),
    ]) {
      final game = Game(random: Random(1), pace: 0, grader: quickGrader)
        ..setStakes(stakes)
        ..stack = stack
        ..sitDown();
      expect(game.tableStack, chips);
      final seats = game.hand!.seats;
      expect(seats[hero].stack + seats[hero].totalBet, chips);
      expect(seats[1].stack + seats[1].totalBet, allStakes[stakes].buyIn);
      expect(game.stack, stack);
      expect(game.canRebuy, isFalse);
      game.leave();
    }
  });

  test('a re-buy moves chips to the table, now or after the hand', () async {
    Future<Game> play({required bool queued}) async {
      final game = Game(random: Random(1), pace: 0, grader: quickGrader)
        ..stack = 3000
        ..sitDown()
        ..tableStack = 300;
      expect(game.canRebuy, isTrue);
      if (queued) {
        game.rebuy();
        expect(game.rebuyQueued, isTrue);
        expect(game.tableStack, 300);
      }
      while (game.handRunning) {
        await until(() => game.heroToAct || !game.handRunning);
        game.act(const PlayerAction.fold());
      }
      return game;
    }

    final after = await play(queued: true);
    expect(after.rebuyQueued, isFalse);
    expect(after.tableStack, greaterThanOrEqualTo(1000));

    final now = await play(queued: false);
    now.tableStack = 120;
    final total = now.stack;
    now.rebuy();
    expect(now.tableStack, 1000);
    expect(now.stack, total);
    expect(now.canRebuy, isFalse);
    expect(now.rekrabs, isEmpty);
  });

  test('a rekrab at the table buys back in too', () async {
    final game = Game(random: Random(1), pace: 0, grader: quickGrader)
      ..sitDown();
    while (game.handRunning) {
      await until(() => game.heroToAct || !game.handRunning);
      game.act(const PlayerAction.fold());
    }
    game
      ..stack = 700
      ..tableStack = 0;
    expect(game.canRebuy, isFalse);
    game.rekrab();
    expect(game.stack, 1000);
    expect(game.tableStack, 1000);
  });

  test('speeds saved before 1.0.40 keep their pace', () {
    final save = SaveFile('${dir.path}/save.json');
    final json = (Game(save: save)..setVolume(.4)..saveVolume()).save!.read()!;
    for (final (old, now) in [(1.0, 1.0), (1.5, 1.0), (3.0, 2.0), (.5, .5)]) {
      save.write({...json, 'speed': old}..remove('gameSpeed'));
      expect(Game(save: save).speed, now);
    }
  });

  test('clearing data starts over but keeps settings', () async {
    final path = '${dir.path}/save.json';
    final game = Game(
        save: SaveFile(path), random: Random(1), pace: 0, grader: quickGrader)
      ..setSpeed(2)
      ..setAlwaysOnTop(true)
      ..setOpacity(0)
      ..setAutoUpdate(true)..setKeepAwake(true)
      ..setCoach(Effort.medium)
      ..setStakes(2)
      ..setName(0, 'Me')
      ..setName(1, 'Someone')
      ..stack = 700
      ..rekrab()
      ..sitDown();
    while (game.handRunning) {
      await until(() => game.heroToAct || !game.handRunning);
      game.act(const PlayerAction.fold());
    }
    game
      ..deal()
      ..clearData();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (final g in [game, Game(save: SaveFile(path))]) {
      expect(g.stack, 1000);
      expect(g.hand, isNull);
      expect([...g.history, ...g.nets, ...g.rekrabs], isEmpty);
      expect(g.results, isEmpty);
      expect(g.names, playerNames);
      expect(g.speed, 2);
      expect(g.effort, Effort.medium);
      expect(g.alwaysOnTop, isTrue);
      expect(g.opacity, minOpacity);
      expect(g.autoUpdate, isTrue);
      expect(g.keepAwake, isTrue);
      expect(g.stakesIndex, 2);
    }
  });

  test('the last sizes are forgotten at a new table', () {
    final game = Game(save: SaveFile('${dir.path}/save.json'))
      ..sitDown()
      ..setOpenSize(5)
      ..setBetSize(.75);
    expect((game.openSize, game.betSize), (5, .75));
    game
      ..leave()
      ..setStakes(2)
      ..sitDown();
    expect((game.openSize, game.betSize), (3, .5));
    game.leave();
  });

  test('a broken save is set aside, not overwritten', () {
    final path = '${dir.path}/save.json';
    File(path).writeAsStringSync('{nope');
    final game = Game(save: SaveFile(path));
    expect(game.stack, 1000);
    expect(dir.listSync().single.path, endsWith('.broken'));
  });
}
