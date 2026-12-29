import 'dart:convert';
import 'dart:js_interop';

/// The same as save_file.dart, kept by the browser.
class SaveFile {
  SaveFile(this.path);

  SaveFile.standard() : path = 'rekrab-save';

  final String path;

  Map<String, dynamic>? read() {
    final text = _storage.getItem(path);
    return text == null ? null : jsonDecode(text) as Map<String, dynamic>;
  }

  void write(Map<String, dynamic> json) =>
      _storage.setItem(path, jsonEncode(json));

  /// Sets an unreadable save aside instead of overwriting it.
  void setAside() {
    if (_storage.getItem(path) case final text?) {
      _storage.setItem('$path-broken', text);
      _storage.removeItem(path);
    }
  }
}

@JS('localStorage')
external _Storage get _storage;

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}
