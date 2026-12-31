import 'package:flutter/material.dart';

import '../engine/cards.dart';
import '../game/game.dart';
import '../game/hand_record.dart';
import '../l10n.dart';
import 'playing_card.dart';
import 'theme.dart';

final _card = RegExp('([$rankChars])([♠♥♦♣])');

/// The action of a hand: names in their type's colour, cards in their suit's.
class HandLog extends StatelessWidget {
  const HandLog(this.game, this.hand, {super.key, this.lines});

  final Game game;
  final HandRecord hand;

  /// Only these, instead of the whole hand.
  final List<String>? lines;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final text in lines ?? hand.log)
            Padding(
              padding: EdgeInsets.only(top: text.contains(':') ? 10 : 2),
              child: Text.rich(_line(text)),
            ),
        ],
      );

  TextSpan _line(String text) {
    const base = TextStyle(fontSize: 14);
    if (text.contains(':')) {
      return TextSpan(
          style: base.copyWith(color: foam, fontWeight: FontWeight.w700),
          children: _withCards(text));
    }
    final name = text.split(' ').first;
    final rest = text.substring(name.length);
    final seat = seatOf(name);
    final type = hand.types.elementAtOrNull(seat);
    final verb = rest.trim().split(' ').first;
    final shown = ' ${logText(rest.trim())}';
    return TextSpan(
      style: base.copyWith(
          color: switch (verb) {
        'win' || 'wins' => netColor(1),
        'bet' || 'bets' || 'raise' || 'raises' || 'show' || 'shows' => foam,
        _ => mist,
      }),
      children: [
        TextSpan(
            text: seat < 0 ? name : game.nameOf(seat),
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: type == null ? foam : typeColor(type))),
        ..._withCards(shown),
      ],
    );
  }

  List<InlineSpan> _withCards(String text) {
    final spans = <InlineSpan>[];
    var from = 0;
    for (final m in _card.allMatches(text)) {
      final suit = '♠♥♦♣'.indexOf(m[2]!);
      spans
        ..add(TextSpan(text: text.substring(from, m.start)))
        ..add(TextSpan(
            text: m[1],
            style: TextStyle(
                color: suitColorsOnDark[suit], fontWeight: FontWeight.w700)))
        ..add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(left: 1),
              child: SuitIcon(suit, size: 11, color: suitColorsOnDark[suit]),
            )));
      from = m.end;
    }
    return spans..add(TextSpan(text: text.substring(from)));
  }
}
