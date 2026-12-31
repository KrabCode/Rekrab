import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/game.dart';
import 'game/grading.dart';
import 'game/save_file.dart'
    if (dart.library.js_interop) 'game/save_file_web.dart';
import 'game/sounds.dart';
import 'game/updater.dart';
import 'game/window.dart';
import 'ui/achievement_toasts.dart';
import 'ui/lobby_screen.dart';
import 'ui/mouse_navigation.dart';
import 'ui/patch_notes_dialog.dart';
import 'ui/theme.dart';
import 'ui/zoom.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final sounds = ActionSounds()..load();
  final game = Game(
    save: SaveFile.standard(),
    onAction: sounds.play,
    onWin: sounds.playWin,
    onRefill: sounds.playRefill,
    thinker: decideInBackground,
    onError: (error, stack) => debugPrint('$error\n$stack'),
  );
  void apply() {
    sounds
      ..volume = game.volume
      ..awake = game.keepAwake && game.hand != null && game.volume > 0;
    setAlwaysOnTop(game.alwaysOnTop);
    setWindowOpacity(game.opacity);
  }

  apply();
  game.addListener(apply);
  // Set by the updater when it had to bring this version back. Trying again
  // right away could go on forever.
  final failed = args.contains('--update-failed');
  final updater = await _updater(game, failed);
  if (updater != null && (game.autoUpdate || failed)) {
    unawaited(updater.check().then((_) => failed ? null : updater.install()));
  }
  runApp(RekrabApp(game: game, updater: updater));
}

/// Only release builds on Windows can replace themselves.
Future<Updater?> _updater(Game game, bool failed) async {
  if (!kReleaseMode || kIsWeb || !Platform.isWindows) return null;
  final pubspec = await rootBundle.loadString('pubspec.yaml');
  return Updater(
    version: RegExp(r'^version: ([\d.]+)', multiLine: true)
        .firstMatch(pubspec)![1]!,
    folder: File(Platform.resolvedExecutable).parent.path,
    readyToClose: game.untilLeft,
    failed: failed,
  );
}

class RekrabApp extends StatefulWidget {
  const RekrabApp({super.key, required this.game, this.updater});

  final Game game;
  final Updater? updater;

  @override
  State<RekrabApp> createState() => _RekrabAppState();
}

class _RekrabAppState extends State<RekrabApp> {
  final _mouse = MouseNavigation();
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_navigator.currentContext case final context?) {
        showPatchNotes(context, widget.game);
      }
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rekrab',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        navigatorKey: _navigator,
        navigatorObservers: [_mouse],
        builder: (_, child) => Listener(
          onPointerDown: _mouse.onPointerDown,
          child: AchievementToasts(
              game: widget.game,
              child: Zoom(game: widget.game, child: child!)),
        ),
        home: LobbyScreen(game: widget.game, updater: widget.updater),
      );
}
