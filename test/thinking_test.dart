import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/thinking.dart';

void main() {
  testWidgets('names slide past while "is thinking" stays put', (tester) async {
    Future<void> show(String? name) => tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.centerRight, child: Thinking(name)))));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;

    await show('Finn');
    final still = tester.getRect(find.text('is thinking'));
    final rest = top('Finn');
    expect(rest, still.top);

    await show('Marlow');
    await tester.pump(const Duration(milliseconds: 125));
    expect(top('Finn'), lessThan(rest));
    expect(top('Marlow'), greaterThan(rest));
    expect(tester.getRect(find.text('is thinking')), still);

    await tester.pumpAndSettle();
    expect(find.text('Finn'), findsNothing);
    expect(top('Marlow'), rest);
    expect(tester.getRect(find.text('is thinking')), still);

    await show(null);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0);
  });
}
