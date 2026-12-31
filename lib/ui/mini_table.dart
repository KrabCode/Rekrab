import 'package:flutter/material.dart';

import '../bots/coach.dart';
import '../engine/holdem.dart';
import '../game/game.dart';
import '../game/hand_record.dart';
import 'chips.dart';
import 'playing_card.dart';
import 'tag_chip.dart';
import 'theme.dart';

/// Same seat order as the real table, clockwise from the hero.
const _seatSpots = [
  Offset(170, 182),
  Offset(38, 130),
  Offset(48, 50),
  Offset(170, 20),
  Offset(292, 50),
  Offset(302, 130),
];

const _betSpots = [
  Offset(232, 152),
  Offset(100, 124),
  Offset(108, 74),
  Offset(232, 44),
  Offset(236, 74),
  Offset(242, 124),
];

/// A still picture of the table as it was when a decision was made.
class MiniTable extends StatelessWidget {
  const MiniTable(this.game, this.hand, this.decision, this.table, {super.key});

  static const size = Size(340, 202);

  final Game game;
  final HandRecord hand;
  final Decision decision;
  final TableSnapshot table;

  /// Still in the hand, or folded with chips in front of them.
  bool _shown(int seat) => table.live[seat] || table.bets[seat] > 0;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
        size: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 34,
              top: 22,
              width: 272,
              height: 154,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: felt,
                  borderRadius: BorderRadius.circular(77),
                  border: Border.all(color: line, width: 1.5),
                ),
              ),
            ),
            _centered(
              const Offset(170, 66),
              Text('Pot ${short(decision.pot)}',
                  style: const TextStyle(
                      fontSize: 12, height: 1, fontWeight: FontWeight.w700)),
            ),
            Positioned(
                left: 109, top: 76, child: CardRow(decision.board, width: 22)),
            for (var i = 0; i < table.stacks.length; i++) ...[
              if (table.bets[i] > 0) _centered(_betSpots[i], _bet(i)),
              if (_shown(i)) _centered(_seatSpots[i], _pod(i)),
            ],
            Positioned(
                left: 145, top: 128, child: CardRow(hand.hole, width: 24)),
            if (table.pfr case final pfr? when _shown(pfr))
              _centered(_seatSpots[pfr] + const Offset(-22, 16),
                  const PfrChip(small: true)),
            _centered(
              _seatSpots[table.button] + const Offset(32, -21),
              Container(
                width: 15,
                height: 15,
                alignment: Alignment.center,
                decoration:
                    const BoxDecoration(color: foam, shape: BoxShape.circle),
                child: const Text('D',
                    style: TextStyle(
                        fontSize: 10,
                        height: 1,
                        color: ink,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      );

  Widget _centered(Offset at, Widget child) => Positioned(
        left: at.dx - 50,
        top: at.dy - 20,
        width: 100,
        height: 40,
        child: Center(child: child),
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

  Widget _pod(int seat) {
    final type = hand.types.elementAtOrNull(seat);
    final count = table.stacks.length;
    final position = positionName((seat - table.button + count) % count);
    final stack = table.stacks[seat];
    return Container(
      width: 74,
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: table.live[seat] ? raised : panel,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: seat == hero ? foam : line),
      ),
      child: Opacity(
        opacity: table.live[seat] ? 1 : .45,
        child: DefaultTextStyle.merge(
          maxLines: 1,
          style: const TextStyle(fontSize: 11, height: 1.2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(game.nameOf(seat),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Text(position,
                      style: const TextStyle(fontSize: 9, color: mist)),
                ],
              ),
              Row(
                children: [
                  Expanded(child: Text(stack == 0 ? 'All in' : short(stack))),
                  if (type != null)
                    Text(typeName(type),
                        style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: typeColor(type))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
