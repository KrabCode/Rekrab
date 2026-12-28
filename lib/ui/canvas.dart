import 'dart:math';

import 'package:flutter/material.dart';

import 'zoom.dart';

const _size = Size(1280, 720);

/// Lays its child out at 1280x720 and scales it to fit the window, times the
/// zoom. Scrolls when that no longer fits.
class ScaledCanvas extends StatefulWidget {
  const ScaledCanvas({super.key, required this.child});

  final Widget child;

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
    return LayoutBuilder(builder: (context, window) {
      final scale = _zoom *
          min(window.maxWidth / _size.width, window.maxHeight / _size.height);
      final canvas = _size * scale;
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
                            size: _size,
                            child: ScrollConfiguration(
                                behavior: behavior, child: widget.child),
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
