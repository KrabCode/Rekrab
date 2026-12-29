import 'package:flutter/services.dart';

/// Only the Windows runner listens for this. Elsewhere it does nothing.
const _channel = OptionalMethodChannel('rekrab/window');

bool _onTop = false;

Future<void> setAlwaysOnTop(bool value) async {
  if (value == _onTop) return;
  _onTop = value;
  await _channel.invokeMethod<void>('setAlwaysOnTop', value);
}

double _opacity = 1;

Future<void> setWindowOpacity(double value) async {
  if (value == _opacity) return;
  _opacity = value;
  await _channel.invokeMethod<void>('setOpacity', value);
}

Future<void> toggleFullscreen() =>
    _channel.invokeMethod<void>('toggleFullscreen');
