import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'zoom.dart';

const _size = Size(1280, 720);

/// The least room a portrait screen is laid out for.
const tallWidth = 440.0;
const tallHeight = 800.0;
const _shortHeight = 540.0;

/// Phones have no keys to show.
final bool onPhone = kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Unlike the room for the body, this ignores an open keyboard.
bool isTall(BuildContext context) {
  final screen = MediaQuery.sizeOf(context);
  return screen.width < screen.height * .9;
}

/// Short is for a phone on its side, tall for one held upright.
enum CanvasShape { wide, short, tall }

/// Lays its child out at 1280x720 and scales it to fit the window, times the
/// zoom. Scrolls when that no longer fits. Portrait windows get a layout of
/// their own, as tall as the window.
class ScaledCanvas extends StatefulWidget {
  const ScaledCanvas(
      {super.key, required this.builder, this.hasShort = false});

  final Widget Function(BuildContext context, CanvasShape shape, Size size)
      builder;

  /// Otherwise a short window gets the wide layout.
  final bool hasShort;

  @override
  State<ScaledCanvas> createState() => _ScaledCanvasState();
}

class _ScaledCanvasState extends State<ScaledCanvas> {
  final _across = ScrollController();
  final _down = ScrollController();
  double _zoom = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final zoom = Zoom.of(context);
    if (zoom == _zoom) return;
    final change = zoom / _zoom;
    _zoom = zoom;
    for (final c in [_across, _down]) {
      if (!c.hasClients) continue;
      // Keep whatever is in the middle of the window there.
      final half = c.position.viewportDimension / 2;
      final target = (c.offset + half) * change - half;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (c.hasClients) {
          c.jumpTo(target.clamp(0, c.position.maxScrollExtent));
        }
      });
    }
  }

  @override
  void dispose() {
    _across.dispose();
    _down.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    final screen = MediaQuery.sizeOf(context);
    final shape = isTall(context)
        ? CanvasShape.tall
        : widget.hasShort && screen.width > screen.height * 2.3
            ? CanvasShape.short
            : CanvasShape.wide;
    return LayoutBuilder(builder: (context, window) {
      final double fit;
      final Size size;
      switch (shape) {
        case CanvasShape.wide:
          size = _size;
          fit = min(window.maxWidth / size.width, window.maxHeight / size.height);
        case CanvasShape.short:
          fit = window.maxHeight / _shortHeight;
          size = Size(window.maxWidth / fit, _shortHeight);
        case CanvasShape.tall:
          fit = min(screen.width / tallWidth, screen.height / tallHeight);
          size = Size(tallWidth, max(tallHeight, screen.height / fit));
      }
      final scale = _zoom * fit;
      final canvas = size * scale;
      return ScrollConfiguration(
        behavior: behavior.copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _down,
          notificationPredicate: (n) => n.depth == 1,
          child: Scrollbar(
            controller: _across,
            child: SingleChildScrollView(
              controller: _across,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: max(window.maxWidth, canvas.width.floorToDouble()),
                child: SingleChildScrollView(
                  controller: _down,
                  child: SizedBox(
                    height: max(window.maxHeight, canvas.height.floorToDouble()),
                    child: Center(
                      child: SizedBox.fromSize(
                        size: canvas,
                        child: FittedBox(
                          child: SizedBox.fromSize(
                            size: size,
                            child: ScrollConfiguration(
                                behavior: behavior,
                                child: widget.builder(context, shape, size)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
