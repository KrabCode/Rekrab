import 'package:flutter/material.dart';

import 'game/game.dart';
import 'game/save_file.dart';
import 'game/sounds.dart';
import 'ui/lobby_screen.dart';
import 'ui/theme.dart';
import 'ui/zoom.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final sounds = ActionSounds()..load();
  final game = Game(
    save: SaveFile.standard(),
    onAction: sounds.play,
    onWin: sounds.playWin,
  );
  void setVolume() => sounds.volume = game.volume;
  setVolume();
  game.addListener(setVolume);
  runApp(RekrabApp(game: game));
}

class RekrabApp extends StatelessWidget {
  const RekrabApp({super.key, required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rekrab',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        builder: (_, child) => Zoom(game: game, child: child!),
        home: LobbyScreen(game: game),
      );
}
