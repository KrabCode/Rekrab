import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/game.dart';

const _steps = [.5, .67, .75, .8, .9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0];

/// Zooms every screen like a browser: Ctrl with +, - or 0, or Ctrl and scroll.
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

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (event is KeyUpEvent || !keys.isControlPressed || keys.isAltPressed) {
      return KeyEventResult.ignored;
    }
    // The printed key wins, then its place on a US keyboard, so other layouts
    // work too.
    switch (event.logicalKey) {
      case LogicalKeyboardKey.add ||
            LogicalKeyboardKey.equal ||
            LogicalKeyboardKey.numpadAdd:
        _step(1);
      case LogicalKeyboardKey.minus ||
            LogicalKeyboardKey.underscore ||
            LogicalKeyboardKey.numpadSubtract:
        _step(-1);
      default:
        switch (event.physicalKey) {
          case PhysicalKeyboardKey.digit0 || PhysicalKeyboardKey.numpad0:
            game.setZoom(1);
          case PhysicalKeyboardKey.equal:
            _step(1);
          case PhysicalKeyboardKey.minus:
            _step(-1);
          default:
            return KeyEventResult.ignored;
        }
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
