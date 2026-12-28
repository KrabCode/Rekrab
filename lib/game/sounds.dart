import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../engine/holdem.dart';

/// Repeated actions alternate between takes so they don't sound mechanical.
List<String> soundsFor(HandEvent e) => switch (e.kind) {
      EventKind.blind => const [],
      EventKind.fold => const ['fold1', 'fold2'],
      EventKind.check => const ['check'],
      _ when e.allIn => const ['allin'],
      EventKind.call => const ['call1', 'call2'],
      _ => const ['raise1', 'raise2'],
    };

const _clips = [
  'fold1',
  'fold2',
  'check',
  'call1',
  'call2',
  'raise1',
  'raise2',
  'allin',
  'win',
];

class ActionSounds {
  /// Clips stay loaded, because reopening or cutting one off crackles. Each has
  /// two players so a quick repeat can overlap the first.
  final Map<String, List<Future<AudioPlayer>>> _players = {};
  int _count = 0;

  double volume = 1;

  void load() {
    for (final clip in _clips) {
      _players[clip] = [for (var i = 0; i < 2; i++) _open(clip, i)];
    }
  }

  void play(HandEvent event) {
    final takes = soundsFor(event);
    if (takes.isEmpty) return;
    unawaited(_play(takes[_count++ % takes.length]));
  }

  void playWin() => unawaited(_play('win'));

  Future<AudioPlayer> _open(String clip, int i) async {
    final player = AudioPlayer(playerId: '$clip-$i');
    try {
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(AssetSource('sounds/$clip.wav'));
    } on Object catch (e) {
      debugPrint('Could not load $clip: $e');
    }
    return player;
  }

  Future<void> _play(String clip) async {
    final players = _players[clip];
    if (players == null) return;
    final next = players.removeAt(0);
    players.add(next);
    try {
      final player = await next;
      await player.setVolume(volume);
      await player.resume();
    } on Object catch (e) {
      // A missing audio device should never interrupt a hand.
      debugPrint('Could not play $clip: $e');
    }
  }
}
