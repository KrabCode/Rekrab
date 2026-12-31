import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/main.dart';
import 'package:rekrab/ui/review_screen.dart';
import 'package:rekrab/ui/settings_screen.dart';
import 'package:rekrab/ui/table_screen.dart';

void main() {
  testWidgets('back and forward move between screens, never off the table',
      (tester) async {
    final font = File(r'C:\Windows\Fonts\bahnschrift.ttf').readAsBytesSync();
    await tester.runAsync(() => (FontLoader('Bahnschrift')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load());
    tester.view
      ..physicalSize = const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = Game(random: Random(1));
    await tester.pumpWidget(RekrabApp(game: game));

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> press(int button) async {
      final mouse = await tester.startGesture(const Offset(640, 300),
          kind: PointerDeviceKind.mouse, buttons: button);
      await mouse.up();
      await settle();
    }

    Future<void> open(void Function(BuildContext, Game) opener,
        Type from) async {
      opener(tester.element(find.byType(from)), game);
      await settle();
    }

    await press(kBackMouseButton);
    await press(kForwardMouseButton);
    expect(find.byType(SettingsScreen), findsNothing);

    await tester.tap(find.textContaining('Sit down'));
    await settle();
    expect(find.byType(TableScreen), findsOneWidget);
    await press(kBackMouseButton);
    expect(find.byType(TableScreen), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(game.hand, isNotNull);

    await open(openSettings, TableScreen);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await press(kBackMouseButton);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(TableScreen), findsOneWidget);
    await press(kForwardMouseButton);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await press(kBackMouseButton);

    // A new screen replaces what forward would open.
    await open((c, g) => openReview(c, g), TableScreen);
    expect(find.byType(ReviewScreen), findsOneWidget);
    await press(kBackMouseButton);
    await press(kForwardMouseButton);
    expect(find.byType(ReviewScreen), findsOneWidget);
    await press(kBackMouseButton);
    await press(kBackMouseButton);
    expect(find.byType(TableScreen), findsOneWidget);

    game.leave();
    await tester.pump(const Duration(seconds: 5));
  });
}
