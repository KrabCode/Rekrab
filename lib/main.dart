import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/game.dart';
import 'game/save_file.dart';
import 'game/sounds.dart';
import 'game/updater.dart';
import 'game/window.dart';
import 'ui/lobby_screen.dart';
import 'ui/theme.dart';
import 'ui/zoom.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sounds = ActionSounds()..load();
  final game = Game(
    save: SaveFile.standard(),
    onAction: sounds.play,
    onWin: sounds.playWin,
  );
  void apply() {
    sounds.volume = game.volume;
    setAlwaysOnTop(game.alwaysOnTop);
  }

  apply();
  game.addListener(apply);
  final updater = await _updater();
  unawaited(updater?.check());
  runApp(RekrabApp(game: game, updater: updater));
}

/// Only release builds on Windows can replace themselves.
Future<Updater?> _updater() async {
  if (!kReleaseMode || !Platform.isWindows) return null;
  final pubspec = await rootBundle.loadString('pubspec.yaml');
  return Updater(
    version: RegExp(r'^version: ([\d.]+)', multiLine: true)
        .firstMatch(pubspec)![1]!,
    folder: File(Platform.resolvedExecutable).parent.path,
  );
}

class RekrabApp extends StatelessWidget {
  const RekrabApp({super.key, required this.game, this.updater});

  final Game game;
  final Updater? updater;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rekrab',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        builder: (_, child) => Zoom(game: game, child: child!),
        home: LobbyScreen(game: game, updater: updater),
      );
}
