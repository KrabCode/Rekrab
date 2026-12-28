import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../engine/holdem.dart';

const _volume = .5;

/// Repeated actions alternate between takes so they don't sound mechanical.
List<String> soundsFor(HandEvent e) => switch (e.kind) {
      EventKind.blind => const [],
      EventKind.fold => const ['fold1', 'fold2'],
      EventKind.check => const ['check'],
      _ when e.allIn => const ['allin'],
      EventKind.call => const ['call1', 'call2'],
      _ => const ['raise1', 'raise2'],
    };

class ActionSounds {
  final Map<String, AudioPlayer> _players = {};
  int _count = 0;

  void play(HandEvent event) {
    final takes = soundsFor(event);
    if (takes.isEmpty) return;
    unawaited(_play(takes[_count++ % takes.length]));
  }

  void playWin() => unawaited(_play('win'));

  Future<void> _play(String name) async {
    try {
      final player = _players[name] ??= AudioPlayer(playerId: name);
      await player.stop();
      await player.play(AssetSource('sounds/$name.wav'), volume: _volume);
    } on Object catch (e) {
      // A missing audio device should never interrupt a hand.
      debugPrint('Could not play $name: $e');
    }
  }
}
