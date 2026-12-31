import 'package:flutter/material.dart';

import '../game/achievements.dart';
import '../game/game.dart';
import '../l10n.dart';
import 'back_link.dart';
import 'canvas.dart';
import 'mouse_navigation.dart';
import 'portrait.dart';
import 'theme.dart';

void openAchievements(BuildContext context, Game game) => Navigator.push(
    context, ScreenRoute(builder: (_) => AchievementsScreen(game: game)));

class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key, required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListenableBuilder(
          listenable: game,
          builder: (context, _) => ScaledCanvas(
              builder: (context, shape, _) => Column(
                children: [
                  Container(
                    color: panel,
                    height: 72,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        BackLink(),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Text(t('Achievements'),
                              style: Theme.of(context).textTheme.titleMedium),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: shape == CanvasShape.tall
                        ? ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              for (final target in bankrollTargets) _row(target),
                              const SizedBox(height: 16),
                              for (final feat in Feat.values) _feat(feat),
                            ],
                          )
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(90, 20, 90, 0),
                            child: Row(
                              children: [
                                Expanded(
                                  child: ListView(children: [
                                    for (final target in bankrollTargets)
                                      _row(target),
                                  ]),
                                ),
                                const SizedBox(width: 90),
                                Expanded(
                                  child: ListView(children: [
                                    for (final feat in Feat.values) _feat(feat),
                                  ]),
                                ),
                              ],
                            ),
                          ),
                  ),
                ],
              ),
            ),
        ),
      );

  Widget _row(int target) {
    final done = game.bestStack >= target;
    return SizedBox(
      height: 66,
      child: Row(
        children: [
          Trophy(size: 40, reached: done),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(targetTitle(target),
                          style: _style(done)),
                    ),
                    if (!done)
                      Text('${short(game.stack)} / ${targetText(target)}',
                          style: const TextStyle(color: mist)),
                  ],
                ),
                if (!done) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: (game.stack / target).clamp(0, 1),
                      minHeight: 4,
                      color: mist,
                      backgroundColor: line,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _feat(Feat feat) {
    final done = game.feats.contains(feat);
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          Trophy(size: 28, reached: done),
          const SizedBox(width: 14),
          Expanded(child: Text(t(feat.title), style: _style(done))),
        ],
      ),
    );
  }

  TextStyle _style(bool done) => TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      color: done ? foam : mist);
}
