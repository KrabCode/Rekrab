import 'package:flutter/material.dart';

import '../game/game.dart';
import 'name_field.dart';
import 'theme.dart';

/// Same seat order as the real table, clockwise from the hero.
const _seatSpots = [
  Offset(384, 254),
  Offset(100, 200),
  Offset(118, 78),
  Offset(384, 24),
  Offset(650, 78),
  Offset(668, 200),
];

const _tallSpots = [
  Offset(204, 266),
  Offset(62, 206),
  Offset(62, 88),
  Offset(204, 28),
  Offset(346, 88),
  Offset(346, 206),
];

/// Who sits where, for the main menu.
class SeatsTable extends StatelessWidget {
  const SeatsTable(this.game, {this.tall = false, super.key});

  final Game game;
  final bool tall;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tall ? 408 : 768,
        height: tall ? 292 : 278,
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: tall
                  ? const Rect.fromLTWH(40, 28, 328, 238)
                  : const Rect.fromLTWH(100, 24, 568, 230),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: felt,
                  borderRadius: BorderRadius.circular(115),
                  border: Border.all(color: line, width: 2),
                ),
              ),
            ),
            for (final (seat, at) 
                in (tall ? _tallSpots : _seatSpots).indexed)
              Positioned(
                left: at.dx - (tall ? 62 : 80),
                top: at.dy - 24,
                width: tall ? 124 : 160,
                height: 48,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: raised,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: seat == hero ? foam : line,
                        width: seat == hero ? 2 : 1),
                  ),
                  child: NameField(game, seat,
                      align: TextAlign.center, key: ValueKey(seat)),
                ),
              ),
          ],
        ),
      );
}
