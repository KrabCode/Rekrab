import 'package:flutter/services.dart';

bool _onTop = false;

/// Only the Windows runner listens for this. Elsewhere it does nothing.
Future<void> setAlwaysOnTop(bool value) async {
  if (value == _onTop) return;
  _onTop = value;
  await const OptionalMethodChannel('rekrab/window')
      .invokeMethod<void>('setAlwaysOnTop', value);
}
