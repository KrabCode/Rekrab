import 'package:flutter/material.dart';

import '../game/game.dart';
import 'name_field.dart';
import 'portrait.dart';
import 'theme.dart';

/// Who sits where, for the main menu. In the same order as at the table.
class SeatsTable extends StatelessWidget {
  const SeatsTable(this.game, {this.tall = false, super.key});

  final Game game;
  final bool tall;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tall ? 408 : 768,
        height: tall ? 178 : 278,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                for (var seat = 1; seat < 6; seat++)
                  Expanded(
                    child: Column(
                      children: [
                        Portrait(seat, size: tall ? 60 : 88),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _name(seat, 36),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            SizedBox(height: tall ? 16 : 32),
            Container(
              width: 160,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: foam, width: 2),
              ),
              child: _name(hero, 44),
            ),
          ],
        ),
      );

  Widget _name(int seat, double height) => SizedBox(
        height: height,
        child: NameField(game, seat,
            align: TextAlign.center, key: ValueKey(seat)),
      );
}
