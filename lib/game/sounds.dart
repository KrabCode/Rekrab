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
  late final Future<AudioPlayer> _quiet;
  bool _awake = false;
  int _count = 0;

  double volume = 1;

  /// One at a time. Loading together leaves some players silent, because two
  /// of them unpack the same file at once.
  void load() {
    Future<void> last = Future.value();
    for (final clip in _clips) {
      final first = last.then((_) => _open(clip, 0));
      final second = first.then((_) => _open(clip, 1));
      _players[clip] = [first, second];
      last = second;
    }
    _quiet = last.then((_) => _open('quiet', 0, ReleaseMode.loop));
  }

  /// Bluetooth headphones doze off between sounds and crackle when they wake,
  /// so noise too quiet to hear plays for as long as this is on.
  set awake(bool on) {
    if (on == _awake) return;
    _awake = on;
    unawaited(_keepAwake());
  }

  Future<void> _keepAwake() async {
    try {
      final player = await _quiet;
      await (_awake ? player.resume() : player.pause());
    } on Object catch (e) {
      debugPrint('Could not keep the sound awake: $e');
    }
  }

  void play(HandEvent event) {
    final takes = soundsFor(event);
    if (takes.isEmpty) return;
    unawaited(_play(takes[_count++ % takes.length]));
  }

  void playWin() => unawaited(_play('win'));

  void playRefill() => unawaited(_play('call2'));

  Future<AudioPlayer> _open(String clip, int i,
      [ReleaseMode mode = ReleaseMode.stop]) async {
    final player = AudioPlayer(playerId: '$clip-$i');
    try {
      await player.setReleaseMode(mode);
      // In browsers on Android, AssetSource fails for the second player.
      await player.setSource(kIsWeb
          ? UrlSource('assets/assets/sounds/$clip.wav')
          : AssetSource('sounds/$clip.wav'));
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
