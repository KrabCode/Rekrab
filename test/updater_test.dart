import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/updater.dart';

/// Any small program that starts and ends on its own.
final _program = File(r'C:\Windows\System32\where.exe');

void main() {
  late Directory temp;
  late Directory app;
  late HttpServer server;
  late int port;
  late String digest;
  late String next;
  late String tag;
  Future<void> Function()? ready;

  File file(String path) => File('${app.path}\\$path');

  Future<Updater> updater() async {
    final u = Updater(
      version: '1.0.9',
      folder: app.path,
      readyToClose: ready,
      feed: Uri.parse('http://localhost:$port/latest'),
      // No such process, as if the app had already closed.
      appPid: 0x7FFFFFF0,
    );
    await u.check();
    return u;
  }

  setUp(() async {
    ready = null;
    temp = Directory.systemTemp.createTempSync('rekrab-test-');
    // Awkward on purpose.
    app = Directory("${temp.path}\\My [poker] app's")..createSync();
    Directory('${app.path}\\data').createSync();
    _program.copySync(file('rekrab.exe').path);
    file('data\\app.so').writeAsStringSync('old');
    file('data\\gone.txt').writeAsStringSync('old');
    file('notes.txt').writeAsStringSync('mine');

    final data = Directory('${temp.path}\\Rekrab\\data')
      ..createSync(recursive: true);
    _program.copySync('${data.parent.path}\\rekrab.exe');
    File('${data.path}\\app.so').writeAsStringSync('new');
    File('${data.parent.path}\\extra.dll').writeAsStringSync('new');
    final zip = File('${temp.path}\\release.zip');
    final made = Process.runSync('powershell.exe', [
      '-NoProfile', '-Command', //
      "\$ProgressPreference='SilentlyContinue';"
          "Compress-Archive '${data.parent.path}' '${zip.path}';"
          "(Get-FileHash '${zip.path}').Hash;"
          "(Get-Item '${data.parent.path}\\rekrab.exe').VersionInfo.ProductVersion"
    ]);
    final lines = const LineSplitter().convert(made.stdout as String);
    digest = lines[0].toLowerCase();
    // The stand-in program's own version plays the part of the new one.
    next = lines[1];
    tag = 'v$next';

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = server.port;
    server.listen((request) async {
      if (request.uri.path == '/zip') {
        request.response.contentLength = zip.lengthSync();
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
          if (e.path.split('\\').last.startsWith('update-')) e.path
      ];

  test('versions compare by number', () {
    expect(isNewer('1.0.10', '1.0.9'), isTrue);
    expect(isNewer('1.1.0', '1.0.9'), isTrue);
    expect(isNewer('1.0.9', '1.0.9'), isFalse);
    expect(isNewer('1.0.9', '1.0.10'), isFalse);
  });

  test('the same version is not an update, and neither is no answer', () async {
    tag = 'v1.0.9';
    var u = await updater();
    expect((u.newVersion, u.status), (null, CheckStatus.current));
    await u.install();
    expect((u.failed, u.progress), (false, null));
    await server.close(force: true);
    u = await updater();
    expect((u.newVersion, u.status), (null, CheckStatus.failed));
  });

  test('installs the new version and keeps other files', () async {
    final u = await updater();
    expect(u.newVersion, next);
    final seen = <double>[];
    u.addListener(() => seen.add(u.progress ?? -1));
    await u.install();
    expect(seen, containsAllInOrder([0, 1, -1]));
    expect(u.failed, isFalse);
    expect(file('data\\app.so').readAsStringSync(), 'new');
    expect(file('data\\gone.txt').existsSync(), isFalse);
    expect(file('extra.dll').existsSync(), isTrue);
    expect(file('notes.txt').readAsStringSync(), 'mine');
    expect(leftovers(), isEmpty);
  });

  test('forgetting drops the version that was found', () async {
    final u = await updater();
    u.forget();
    expect((u.newVersion, u.status), (null, CheckStatus.none));
    await u.install();
    expect(file('data\\app.so').readAsStringSync(), 'old');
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

  test('a zip with another version inside is refused', () async {
    tag = 'v99.0.0';
    final u = await updater();
    expect(u.newVersion, '99.0.0');
    await u.install();
    expect(u.failed, isTrue);
    expect(file('data\\app.so').readAsStringSync(), 'old');
    expect(leftovers(), isEmpty);
  });

  test('waits for the table before touching anything', () async {
    final game = Game(random: Random(1))..sitDown();
    ready = game.untilLeft;
    final u = await updater();
    final done = u.install();
    for (var i = 0; i < 100 && !u.waiting; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect((u.waiting, u.closing, u.progress), (true, false, 1));
    expect(file('data\\app.so').readAsStringSync(), 'old');
    game.leave();
    await done;
    expect((u.waiting, u.failed), (false, false));
    expect(file('data\\app.so').readAsStringSync(), 'new');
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
