import 'dart:js_interop';

import 'package:flutter/foundation.dart';

/// An iPhone does not let pages fill the screen.
bool get canFillScreen => _document.fullscreenEnabled ?? false;

bool get fillsScreen => _document.fullscreenElement != null;

/// Hides the address bar. Browsers only allow it right after a tap.
void toggleFillScreen() => fillsScreen
    ? _document.exitFullscreen()
    : _document.documentElement.requestFullscreen();

/// `index.html` keeps the browser's offer, which can come before the app starts.
final canInstall = _watchInstall();

ValueNotifier<bool> _watchInstall() {
  final can = ValueNotifier(_installOffer != null);
  _onInstallOffer = (() => can.value = _installOffer != null).toJS;
  return can;
}

/// Each offer works once. The browser makes a new one after a no.
void install() {
  _installOffer?.prompt();
  _installOffer = null;
  canInstall.value = false;
}

@JS('installOffer')
external _InstallOffer? get _installOffer;

@JS('installOffer')
external set _installOffer(_InstallOffer? value);

@JS('onInstallOffer')
external set _onInstallOffer(JSFunction value);

extension type _InstallOffer(JSObject _) implements JSObject {
  external void prompt();
}

@JS('document')
external _Document get _document;

extension type _Document(JSObject _) implements JSObject {
  external bool? get fullscreenEnabled;
  external JSObject? get fullscreenElement;
  external _Element get documentElement;
  external void exitFullscreen();
}

extension type _Element(JSObject _) implements JSObject {
  external void requestFullscreen();
}
