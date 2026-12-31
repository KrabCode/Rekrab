import 'package:flutter/material.dart';

import '../bots/coach.dart';
import '../engine/holdem.dart';
import '../game/game.dart';
import '../game/hand_record.dart';
import 'chips.dart';
import 'playing_card.dart';
import 'portrait.dart';
import 'tag_chip.dart';
import 'theme.dart';

/// A still picture of the table as it was when a decision was made, laid out
/// like the real one.
class MiniTable extends StatelessWidget {
  const MiniTable(this.game, this.hand, this.decision, this.table, {super.key});

  static const size = Size(340, 202);

  final Game game;
  final HandRecord hand;
  final Decision decision;
  final TableSnapshot table;

  static const _portrait = 36.0;
  static double _column(int seat) => 34 + (seat - 1) * 68;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
        size: size,
        child: Stack(
          children: [
            for (var i = 1; i < table.stacks.length; i++) ...[
              _centered(Offset(_column(i), 35), 68, 70, _opponent(i)),
              if (table.bets[i] > 0)
                _centered(Offset(_column(i), 78), 66, 14, _bet(i)),
            ],
            _centered(
              const Offset(170, 95),
              200,
              14,
              Text('Pot ${short(decision.pot)}',
                  style: const TextStyle(
                      fontSize: 12, height: 1, fontWeight: FontWeight.w700)),
            ),
            Positioned(
                left: 109, top: 104, child: CardRow(decision.board, width: 22)),
            if (table.bets[hero] > 0)
              _centered(const Offset(170, 145), 80, 14, _bet(hero)),
            Positioned(
                left: 106, top: 156, child: CardRow(hand.hole, width: 28)),
            Positioned(
                left: 24, top: 156, width: 74, height: 39, child: _position()),
            Positioned(
                left: 172, top: 160, width: 72, height: 30, child: _hero()),
          ],
        ),
      );

  Widget _centered(Offset at, double width, double height, Widget child) =>
      Positioned.fromRect(
        rect: Rect.fromCenter(center: at, width: width, height: height),
        child: Center(
            child: FittedBox(fit: BoxFit.scaleDown, child: child)),
      );

  Widget _bet(int seat) {
    final amount = table.bets[seat];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PokerChip(chipsFor(amount).first, size: 13),
        const SizedBox(width: 3),
        Text(short(amount), style: const TextStyle(fontSize: 12, height: 1)),
      ],
    );
  }

  Widget _opponent(int seat) {
    final type = hand.types.elementAtOrNull(seat);
    final live = table.live[seat];
    return Column(
      children: [
        SizedBox(
          width: 68,
          height: _portrait + 4,
          child: Stack(
            children: [
              Center(child: Portrait(seat, size: _portrait, folded: !live)),
              if (type != null)
                Align(
                    alignment: Alignment.topRight,
                    child: Opacity(
                        opacity: live ? 1 : .5,
                        child: TypeChip(type, small: true))),
              if (table.pfr == seat)
                const Align(
                    alignment: Alignment.bottomLeft,
                    child: PfrChip(small: true)),
              if (table.button == seat)
                const Align(
                    alignment: Alignment(.8, 1), child: DealerButton(size: 14)),
            ],
          ),
        ),
        SizedBox(width: 66, height: 15, child: _name(seat, live)),
        SizedBox(height: 15, child: live ? _stack(seat) : null),
      ],
    );
  }

  Widget _name(int seat, bool live) => Text(game.nameOf(seat),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
          fontSize: 11,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: live ? foam : mist));

  Widget _stack(int seat) {
    final stack = table.stacks[seat];
    return Text(stack == 0 ? 'All in' : short(stack),
        style: const TextStyle(fontSize: 11, height: 1.2));
  }

  Widget _position() {
    final count = table.stacks.length;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(positionName((hero - table.button + count) % count),
              style: const TextStyle(
                  color: mist,
                  fontSize: 18,
                  height: 1.1,
                  fontWeight: FontWeight.w700)),
          if (table.button == hero || table.pfr == hero)
            Row(
              spacing: 3,
              children: [
                if (table.pfr == hero) const PfrChip(small: true),
                if (table.button == hero) const DealerButton(size: 13),
              ],
            ),
        ],
      ),
    );
  }

  Widget _hero() => Column(
        children: [
          SizedBox(height: 15, child: _name(hero, true)),
          SizedBox(height: 15, child: _stack(hero)),
        ],
      );
}
