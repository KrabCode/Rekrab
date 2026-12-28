import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/coach.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/updater.dart';
import 'package:rekrab/game/window.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/crab_button.dart';
import 'package:rekrab/ui/hand_bricks.dart';
import 'package:rekrab/ui/mini_table.dart';
import 'package:rekrab/ui/reveal_card.dart';
import 'package:rekrab/ui/winnings_chart.dart';

/// Set REKRAB_SHOTS to a folder to also save a picture of every screen.
final _shots = Platform.environment['REKRAB_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 400));
  expect(tester.takeException(), isNull);
  if (_shots == null) return;
  final view = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await tester.runAsync(() async {
    final image = await view.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _loadFont(String family, String path) async {
  final file = File(path);
  if (!file.existsSync()) return;
  final bytes = file.readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes))))
      .load();
}

class _FakeUpdater extends Updater {
  _FakeUpdater() : super(version: '1.0.9', folder: '');

  @override
  String? newVersion;
  @override
  double? progress;
  @override
  bool failed = false;
  @override
  bool closing = false;
  @override
  Future<void> install() async => set(progress: .45);
  @override
  void forget() {
    newVersion = null;
    set();
  }

  void set({String? newVersion, double? progress, bool failed = false}) {
    this.newVersion = newVersion ?? this.newVersion;
    this.progress = progress;
    this.failed = failed;
    notifyListeners();
  }
}

void main() {
  testWidgets('the lobby offers an update', (tester) async {
    await tester.runAsync(
        () => _loadFont('Bahnschrift', r'C:\Windows\Fonts\bahnschrift.ttf'));
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final updater = _FakeUpdater();
    final game = Game(random: Random(5));
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'),
        child: RekrabApp(game: game, updater: updater)));
    expect(find.textContaining('Update'), findsNothing);
    final stakes = tester.getTopLeft(find.text('Stakes'));
    updater.set(newVersion: '1.0.10');
    await tester.pump();
    expect(tester.getTopLeft(find.text('Stakes')), stakes);
    await _shot(tester, '17_update');
    await tester.tap(find.text('Update to 1.0.10'));
    await tester.pump();
    expect(find.text('45%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await _shot(tester, '18_updating');
    FilledButton sitDown() => tester.widget(find.byType(FilledButton));
    expect(sitDown().onPressed, isNotNull);
    updater
      ..closing = true
      ..set(progress: 1);
    await tester.pump();
    expect(sitDown().onPressed, isNull);
    updater
      ..closing = false
      ..set(failed: true);
    await tester.pump();
    expect(find.text('Update failed, retry'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(game.autoUpdate, isFalse);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(game.autoUpdate, isTrue);
    updater.set(progress: .45);
    await _shot(tester, '19_settings_update');
    updater.set();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    // Clearing from the table counts too.
    await tester.tap(find.textContaining('Sit down'));
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear data').last);
    await tester.pumpAndSettle();
    expect(find.text('Stakes'), findsOneWidget);
    expect(find.textContaining('Update'), findsNothing);
    // Lets the abandoned hand's last timer run out.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('lobby, a session at the table, and the review', (tester) async {
    await tester.runAsync(
        () => _loadFont('Bahnschrift', r'C:\Windows\Fonts\bahnschrift.ttf'));
    final flutter = Platform.environment['FLUTTER_ROOT'];
    await tester.runAsync(() => _loadFont('MaterialIcons',
        '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final game = Game(
        random: Random(5),
        grader: (view, action, types, random) async =>
            review(view, action, types, random, rollouts: 200));
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: RekrabApp(game: game)));
    expect(find.byType(CrabButton), findsNothing);
    await _shot(tester, '1_lobby');
    expect(find.byIcon(Icons.close), findsNothing);
    fullscreen.value = true;
    addTearDown(() => fullscreen.value = false);
    await tester.pump();
    await _shot(tester, '1_lobby_fullscreen');
    final calls = <String>[];
    const channel = MethodChannel('rekrab/window');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel, (call) async => calls.add(call.method));
    await tester.tap(find.byIcon(Icons.close));
    expect(calls, ['close']);
    fullscreen.value = false;
    await tester.pump();
    expect(find.byIcon(Icons.close), findsNothing);
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);

    await tester.tap(find.textContaining('Sit down'));
    await tester.pumpAndSettle(const Duration(milliseconds: 20));

    var postflop = false, showdown = false, live = false;
    double? flopAt;
    void checkBoard() {
      final board = game.hand?.board ?? const [];
      if (board.isEmpty) return;
      final at = tester
          .getTopLeft(find.byWidgetPredicate((w) =>
              w is RevealCard && w.width == 62 && w.card == board.first))
          .dx;
      expect(at, flopAt ??= at);
    }

    for (var n = 0; n < 60 && !(postflop && showdown); n++) {
      while (game.handRunning) {
        if (game.heroToAct) {
          final flop = game.hand!.street != Street.preflop;
          if (n == 0 && game.decisions.isEmpty) {
            await _shot(tester, '2_preflop');
          }
          if (flop && !postflop) {
            postflop = true;
            await _shot(tester, '3_postflop');
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
          await tester.pump();
          if (flop && !live && game.handRunning) {
            live = true;
            await _shot(tester, '4_live_grade');
          }
        }
        await tester.pump(const Duration(milliseconds: 200));
        checkBoard();
      }
      if (game.hand!.showdown && !game.heroFolded) {
        showdown = true;
        break;
      }
      if (game.stack < 1000) game.rekrab();
      if (game.canRebuy) game.rebuy();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
    }
    expect(postflop && showdown, isTrue);
    await _shot(tester, '10_pot_hold');
    await tester.pump(const Duration(milliseconds: 650));
    await _shot(tester, '11_pot_slide');
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await _shot(tester, '9_settings');
    await tester.drag(find.byType(Slider).first, const Offset(-400, 0));
    await tester.pump();
    expect(game.volume, 0);
    expect(find.text('0%'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await _shot(tester, '5_hand_over');

    final last = game.history.take(HandBricks.count).toList();
    final bricks = find.descendant(
        of: find.byType(HandBricks), matching: find.byType(InkWell));
    expect(bricks, findsNWidgets(last.length));
    await tester.tap(bricks.first);
    await tester.pumpAndSettle();
    expect(find.byType(MiniTable), findsNWidgets(last.last.decisions.length));
    await _shot(tester, '32_review_brick');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Preflop').first);
    await tester.pumpAndSettle();
    expect(find.byType(MiniTable),
        findsNWidgets(game.history.first.decisions.length));
    await _shot(tester, '6_review');
    await tester.tap(find.text('Chart').first);
    await tester.pumpAndSettle();
    await _shot(tester, '16_review_chart');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await _shot(tester, '7_mistakes');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    // Space must still deal after clicking around in the settings.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Slider).first, const Offset(400, 0));
    await tester.pump();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    final played = game.sessionHands;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(game.handRunning || game.sessionHands > played, isTrue);
    expect(game.volume, 1);
    while (game.handRunning) {
      if (game.heroToAct) game.act(const PlayerAction.fold());
      await tester.pump(const Duration(milliseconds: 200));
    }

    await tester.tap(find.text('Leave table'));
    await tester.pumpAndSettle();
    expect(find.text('Stakes'), findsOneWidget);

    game
      ..stack = 640
      ..nets.addAll([
        for (var i = 0; i < 300; i++) (sin(i / 23) * 60 + i % 7 * 9 - 20).round()
      ])
      ..rekrabs.addAll([151, 240])
      ..setStakes(1);
    await tester.pump();
    await _shot(tester, '8_lobby_short');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(WinningsChart)) +
        const Offset(0, 30));
    await tester.pump();
    expect(find.text('Hand 151'), findsOneWidget);
    expect(find.descendant(
        of: find.byType(WinningsChart), matching: find.text('Rekrab')),
        findsOneWidget);
    await _shot(tester, '12_chart_hover');
    await mouse.removePointer();
    await tester.pump();
    await tester.tap(find.byType(CrabButton));
    await tester.pump();
    expect(game.stack, 1000);
    expect(find.byType(CrabButton), findsNothing);
    expect(find.byType(WinningsChart), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.text('Charts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Facing a raise'));
    await tester.pump();
    await tester.tap(find.text('BB'));
    await tester.pump();
    await tester.tap(find.text('BTN').last);
    await tester.pump();
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: tester.getCenter(find.text('KTs')));
    await tester.pump();
    await pointer.moveTo(tester.getCenter(find.text('A9s')));
    await tester.pump();
    expect(find.text('A9s'), findsNWidgets(2));
    expect(find.textContaining('Top '), findsOneWidget);
    await _shot(tester, '14_chart');
    await pointer.removePointer();
    await tester.tap(find.text('Facing a re-raise'));
    await tester.pump();
    await tester.tap(find.text('CO').first);
    await tester.pump();
    await _shot(tester, '20_chart_reraise');
    await tester.tap(find.text('Tight'));
    await tester.pump();
    await tester.tap(find.text('Facing two raises'));
    await tester.pump();
    expect(find.text('Tight'), findsNothing);
    await _shot(tester, '21_chart_two_raises');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();
    await _shot(tester, '15_clear');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(game.nets, isNotEmpty);
    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear data').last);
    await tester.pumpAndSettle();
    expect(game.nets, isEmpty);
    expect(find.byType(WinningsChart), findsNothing);
    expect(find.text('Stakes'), findsOneWidget);
  });
}
