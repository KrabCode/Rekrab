import 'dart:js_interop';

/// An iPhone does not let pages fill the screen.
bool get canFillScreen => _document.fullscreenEnabled ?? false;

bool get fillsScreen => _document.fullscreenElement != null;

/// Hides the address bar. Browsers only allow it right after a tap.
void toggleFillScreen() => fillsScreen
    ? _document.exitFullscreen()
    : _document.documentElement.requestFullscreen();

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
