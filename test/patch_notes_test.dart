import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/game/game.dart';
import 'package:rekrab/game/patch_notes.dart';
import 'package:rekrab/game/save_file.dart';
import 'package:rekrab/l10n.dart';
import 'package:rekrab/main.dart';

void main() {
  late Directory dir;
  late SaveFile save;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('rekrab');
    save = SaveFile('${dir.path}/save.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('every release has notes', () {
    final version = RegExp(r'^version: ([\d.]+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(patchNotes.first.$1, version);
  });

  test('only what is newer than the last version is shown', () {
    expect(notesAfter(patchNotes.first.$1), isEmpty);
    expect(notesAfter('1.3.1').last.$1, '1.4.0');
  });

  testWidgets('the notes show once after an update', (tester) async {
    Game(save: save).setLanguage(language);
    final old = save.read()!..remove('notesSeen');
    File(save.path).writeAsStringSync(jsonEncode(old));

    await tester.pumpWidget(RekrabApp(game: Game(save: save)));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('New in ${patchNotes.first.$1}'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await tester.pumpWidget(RekrabApp(key: UniqueKey(), game: Game(save: save)));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('new players see no notes', (tester) async {
    await tester.pumpWidget(RekrabApp(game: Game(save: save)));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
