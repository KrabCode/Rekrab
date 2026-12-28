import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/game/updater.dart';

/// Any small program that starts and ends on its own.
final _program = File(r'C:\Windows\System32\where.exe');

void main() {
  late Directory temp;
  late Directory app;
  late HttpServer server;
  late int port;
  late String digest;
  var tag = 'v1.0.10';

  File file(String path) => File('${app.path}\\$path');

  Future<Updater> updater() async {
    final u = Updater(
      version: '1.0.9',
      folder: app.path,
      feed: Uri.parse('http://localhost:$port/latest'),
      // No such process, as if the app had already closed.
      appPid: 0x7FFFFFF0,
    );
    await u.check();
    return u;
  }

  setUp(() async {
    tag = 'v1.0.10';
    temp = Directory.systemTemp.createTempSync('rekrab-test-');
    // Awkward on purpose.
    app = Directory("${temp.path}\\My [poker] app's")..createSync();
    Directory('${app.path}\\data').createSync();
    _program.copySync(file('rekrab.exe').path);
    file('data\\app.so').writeAsStringSync('old');
    file('data\\gone.txt').writeAsStringSync('old');
    file('notes.txt').writeAsStringSync('mine');

    final next = Directory('${temp.path}\\Rekrab\\data')
      ..createSync(recursive: true);
    _program.copySync('${next.parent.path}\\rekrab.exe');
    File('${next.path}\\app.so').writeAsStringSync('new');
    File('${next.parent.path}\\extra.dll').writeAsStringSync('new');
    final zip = File('${temp.path}\\release.zip');
    final made = Process.runSync('powershell.exe', [
      '-NoProfile', '-Command', //
      "\$ProgressPreference='SilentlyContinue';"
          "Compress-Archive '${next.parent.path}' '${zip.path}';"
          "(Get-FileHash '${zip.path}').Hash"
    ]);
    digest = (made.stdout as String).trim().toLowerCase();

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = server.port;
    server.listen((request) async {
      if (request.uri.path == '/zip') {
        await request.response.addStream(zip.openRead());
      } else {
        request.response.write(jsonEncode({
          'tag_name': tag,
          'assets': [
            {
              'name': 'Rekrab-1.0.10-windows-x64.zip',
              'digest': 'sha256:$digest',
              'browser_download_url': 'http://localhost:$port/zip',
            }
          ],
        }));
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    // The program may still be on its way out.
    for (var i = 0; i < 20 && temp.existsSync(); i++) {
      try {
        temp.deleteSync(recursive: true);
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  });

  List<String> leftovers() => [
        for (final e in app.listSync())
          if (e.path.split('\\').last.startsWith('old-')) e.path
      ];

  test('versions compare by number', () {
    expect(isNewer('1.0.10', '1.0.9'), isTrue);
    expect(isNewer('1.1.0', '1.0.9'), isTrue);
    expect(isNewer('1.0.9', '1.0.9'), isFalse);
    expect(isNewer('1.0.9', '1.0.10'), isFalse);
  });

  test('the same version is not an update, and neither is no answer', () async {
    tag = 'v1.0.9';
    expect((await updater()).newVersion, isNull);
    await server.close(force: true);
    expect((await updater()).newVersion, isNull);
  });

  test('installs the new version and keeps other files', () async {
    final u = await updater();
    expect(u.newVersion, '1.0.10');
    await u.install();
    expect(u.failed, isFalse);
    expect(file('data\\app.so').readAsStringSync(), 'new');
    expect(file('data\\gone.txt').existsSync(), isFalse);
    expect(file('extra.dll').existsSync(), isTrue);
    expect(file('notes.txt').readAsStringSync(), 'mine');
    expect(leftovers(), isEmpty);
  });

  test('a damaged download changes nothing', () async {
    digest = '0' * 64;
    final u = await updater();
    await u.install();
    expect((u.failed, u.progress), (true, null));
    expect(file('data\\app.so').readAsStringSync(), 'old');
    expect(file('extra.dll').existsSync(), isFalse);
    expect(leftovers(), isEmpty);
  });

  test('a file in use brings the old version back', () async {
    final u = await updater();
    final open = file('rekrab.exe').openSync();
    await u.install();
    open.closeSync();
    expect(u.failed, isTrue);
    expect(file('rekrab.exe').existsSync(), isTrue);
    expect(file('data\\app.so').readAsStringSync(), 'old');
    expect(file('data\\gone.txt').existsSync(), isTrue);
    expect(leftovers(), isEmpty);
  });
}
