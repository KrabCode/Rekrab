import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// A screen that the mouse's back button may close, unlike the table.
class ScreenRoute extends MaterialPageRoute<void> {
  ScreenRoute({required super.builder});
}

/// The back and forward buttons of the mouse.
class MouseNavigation extends NavigatorObserver {
  final _closed = <WidgetBuilder>[];
  Route<dynamic>? _top;
  bool _reopening = false;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _top = route;
    if (route is PageRoute && !_reopening) _closed.clear();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _top = previousRoute;
    if (route is ScreenRoute) {
      _closed.add(route.builder);
    } else if (route is PageRoute) {
      _closed.clear();
    }
  }

  void onPointerDown(PointerDownEvent event) {
    // Browsers have their own.
    if (kIsWeb) return;
    if (event.buttons & kBackMouseButton != 0) {
      if (_top is ScreenRoute) navigator?.maybePop();
    } else if (event.buttons & kForwardMouseButton != 0) {
      if (_top is! PageRoute || _closed.isEmpty) return;
      _reopening = true;
      navigator?.push(ScreenRoute(builder: _closed.removeLast()));
      _reopening = false;
    }
  }
}
