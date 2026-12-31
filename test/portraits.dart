import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/portrait.dart';

/// Pictures only load outside the fake time of a test.
Future<void> loadPortraits(WidgetTester tester) async {
  final context = tester.element(find.byType(MaterialApp));
  await tester.runAsync(() => Future.wait([
        for (final asset in [
          crabAsset,
          trophyAsset,
          for (var seat = 1; seat < 6; seat++) portraitAsset(seat)
        ])
          precacheImage(AssetImage(asset), context),
      ]));
  await tester.pump();
}
