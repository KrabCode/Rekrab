import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/game.dart';
import '../game/keybinds.dart';
import '../game/window.dart';

const _steps = [.5, .67, .75, .8, .9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0];

/// Zooms every screen like a browser, with keys or with Ctrl and scroll.
class Zoom extends StatelessWidget {
  const Zoom({super.key, required this.game, required this.child});

  final Game game;
  final Widget child;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ZoomScope>()?.zoom ?? 1;

  void _step(int direction) {
    final next = direction > 0
        ? _steps.where((s) => s > game.zoom + .001).firstOrNull
        : _steps.where((s) => s < game.zoom - .001).lastOrNull;
    if (next != null) game.setZoom(next);
  }

  /// Everything here works on every screen.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    switch (game.keys.of(event)) {
      case KeyAction.zoomIn:
        _step(1);
      case KeyAction.zoomOut:
        _step(-1);
      case KeyAction.zoomReset:
        game.setZoom(1);
      // The browser has its own.
      case KeyAction.fullscreen when !kIsWeb:
        if (event is KeyDownEvent) toggleFullscreen();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dy == 0 ||
        !HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver
        .register(event, (_) => _step(event.scrollDelta.dy < 0 ? 1 : -1));
  }

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Stack(
          children: [
            ListenableBuilder(
              listenable: game,
              child: child,
              builder: (_, child) => _ZoomScope(game.zoom, child: child!),
            ),
            // On top, so it claims Ctrl and scroll before any list does.
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerSignal: _onScroll,
              ),
            ),
          ],
        ),
      );
}

class _ZoomScope extends InheritedWidget {
  const _ZoomScope(this.zoom, {required super.child});

  final double zoom;

  @override
  bool updateShouldNotify(_ZoomScope old) => old.zoom != zoom;
}
