import 'dart:convert';
import 'dart:io';

/// The whole save is one JSON file in %APPDATA%\Rekrab.
class SaveFile {
  SaveFile(this.path);

  SaveFile.standard()
      : path = '${Platform.environment['APPDATA'] ?? '.'}\\Rekrab\\save.json';

  final String path;

  Map<String, dynamic>? read() {
    final file = File(path);
    if (!file.existsSync()) return null;
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  void write(Map<String, dynamic> json) {
    final temp = File('$path.tmp')..parent.createSync(recursive: true);
    temp.writeAsStringSync(jsonEncode(json), flush: true);
    temp.renameSync(path);
  }

  /// Sets an unreadable save aside instead of overwriting it.
  void setAside() {
    File(path)
        .renameSync('$path.${DateTime.now().millisecondsSinceEpoch}.broken');
  }
}
