import 'dart:math';

import 'package:flutter/material.dart';

import '../bots/coach.dart';
import '../bots/reads.dart';
import '../game/game.dart';
import '../game/stats.dart';
import '../l10n.dart';
import 'back_link.dart';
import 'canvas.dart';
import 'mouse_navigation.dart';
import 'review_screen.dart';
import 'theme.dart';

void openStats(BuildContext context, Game game) => Navigator.push(context,
    ScreenRoute(builder: (_) => StatsScreen(game: game)));

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key, required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: ListenableBuilder(
        listenable: game,
        builder: (context, _) {
          final stats = PlayerStats(game.history);
          return ScaledCanvas(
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
                      Text(t('Stats'), style: text.titleMedium),
                      const SizedBox(width: 20),
                      Text(handCount(stats.hands),
                          style: const TextStyle(color: mist)),
                    ],
                  ),
                ),
                Expanded(
                  child: _cards(
                    shape == CanvasShape.tall,
                          _card(
                            context,
                            t('Style'),
                            Column(
                              children: [
                                Expanded(child: _StyleKite(stats)),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    _number(context, 'VPIP', stats.vpip),
                                    _number(context, 'PFR', stats.pfr),
                                    _number(context, t('Raises over calls'),
                                        stats.aggression),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          _card(
                              context, t('Mistakes'), _LeakWeb(game, stats)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _cards(bool tall, Widget style, Widget mistakes) => tall
      ? ListView(
          padding: const EdgeInsets.all(12),
          children: [
            SizedBox(height: 460, child: style),
            const SizedBox(height: 12),
            SizedBox(height: 420, child: mistakes),
          ],
        )
      : Padding(
          padding: const EdgeInsets.all(28),
          child: Row(
            children: [
              Expanded(child: style),
              const SizedBox(width: 28),
              Expanded(child: mistakes),
            ],
          ),
        );

  Widget _card(BuildContext context, String title, Widget child) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
            color: panel, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Expanded(child: child),
          ],
        ),
      );

  Widget _number(BuildContext context, String label, double share) => Expanded(
        child: Column(
          children: [
            Text('${(share * 100).round()}%',
                style: Theme.of(context).textTheme.headlineSmall),
            Text(label,
                maxLines: 1, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
}

/// How tight, loose, passive and aggressive the player is, with the matching
/// type lit up in its corner.
class _StyleKite extends StatelessWidget {
  const _StyleKite(this.stats);

  final PlayerStats stats;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _KitePainter(stats),
        child: Stack(
          children: [
            _corner(Alignment.topLeft, PlayerType.tag),
            _corner(Alignment.topRight, PlayerType.lag),
            _corner(Alignment.bottomLeft, PlayerType.nit),
            _corner(Alignment.bottomRight, PlayerType.station),
            _axis(Alignment.topCenter, 'Aggressive'),
            _axis(Alignment.bottomCenter, 'Passive'),
            _axis(Alignment.centerLeft, 'Tight'),
            _axis(Alignment.centerRight, 'Loose'),
          ],
        ),
      );

  Widget _axis(Alignment at, String label) => Align(
      alignment: at,
      child: Text(t(label), style: const TextStyle(color: mist)));

  Widget _corner(Alignment at, PlayerType type) {
    final on = type == stats.type;
    return Align(
      alignment: at,
      child: Container(
        width: 88,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? typeColor(type) : null,
          border: Border.all(color: on ? typeColor(type) : line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(typeName(type),
            style: TextStyle(
                color: on ? ink : mist, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _KitePainter extends CustomPainter {
  const _KitePainter(this.stats);

  final PlayerStats stats;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = min(size.height / 2 - 30, size.width / 2 - 80);
    // Aggressive, loose, passive, tight.
    const ways = [Offset(0, -1), Offset(1, 0), Offset(0, 1), Offset(-1, 0)];
    _web(canvas, center, radius, ways, 5);

    final loose = stats.looseness, aggressive = stats.aggressiveness;
    final shares = [aggressive, loose, 1 - aggressive, 1 - loose];
    final points = [
      for (var i = 0; i < 4; i++) center + ways[i] * radius * shares[i]
    ];
    final color = typeColor(stats.type);
    final top = aggressive >= .5, right = loose >= .5;
    final from = (points[top ? 0 : 2] + points[right ? 1 : 3]) / 2;
    final corner = Offset(
        right ? size.width - 44 : 44, top ? 40 : size.height - 40);
    canvas.drawLine(
        from,
        corner,
        Paint()
          ..color = color
          ..strokeWidth = 2);
    _shape(canvas, points, color);
  }

  @override
  bool shouldRepaint(_KitePainter old) => true;
}

/// How often each kind of mistake was made. A label opens those hands.
class _LeakWeb extends StatelessWidget {
  const _LeakWeb(this.game, this.stats);

  final Game game;
  final PlayerStats stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final center = box.biggest.center(Offset.zero);
          final narrow = box.maxWidth < 450;
          final radius = narrow ? 112.0 : 158.0;
          final ways = [
            for (var i = 0; i < Leak.values.length; i++)
              Offset.fromDirection(-pi / 2 + 2 * pi * i / Leak.values.length)
          ];
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _LeakPainter(center, radius, ways, [
                    for (final l in Leak.values) stats.leaks[l]!.length
                  ]),
                ),
              ),
              for (final leak in Leak.values)
                _label(context, leak,
                    center + ways[leak.index] * (radius + 28) +
                        Offset(ways[leak.index].dx * (narrow ? 12 : 42), 0),
                    width: narrow ? 88 : 128),
            ],
          );
        },
      );

  Widget _label(BuildContext context, Leak leak, Offset at,
      {required double width}) {
    const height = 60.0;
    final count = stats.leaks[leak]!.length;
    return Positioned(
      left: at.dx - width / 2,
      top: at.dy - height / 2,
      width: width,
      height: height,
      child: TextButton(
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: count == 0 ? null : () => _open(context, leak),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(t(leak.label),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(fontSize: 13, height: 1.15, color: mist)),
            Text('$count',
                style: TextStyle(
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: count == 0 ? mist : foam)),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, Leak leak) {
    final hands = [
      for (final h in game.history)
        if (h.decisions.any((d) => leakOf(d) == leak)) h
    ];
    openReview(context, game,
        hands: hands,
        hand: hands.first,
        decision:
            hands.first.decisions.indexWhere((d) => leakOf(d) == leak));
  }
}

class _LeakPainter extends CustomPainter {
  const _LeakPainter(this.center, this.radius, this.ways, this.counts);

  final Offset center;
  final double radius;
  final List<Offset> ways;
  final List<int> counts;

  @override
  void paint(Canvas canvas, Size size) {
    _web(canvas, center, radius, ways, 4);
    final most = max(1, counts.reduce(max));
    _shape(canvas, [
      for (var i = 0; i < ways.length; i++)
        center + ways[i] * radius * (counts[i] / most)
    ], gradeColor(Grade.mistake));
  }

  @override
  bool shouldRepaint(_LeakPainter old) => true;
}

void _web(Canvas canvas, Offset center, double radius, List<Offset> ways,
    int rings) {
  final hairline = Paint()
    ..color = line
    ..style = PaintingStyle.stroke;
  for (var ring = 1; ring <= rings; ring++) {
    canvas.drawPath(
        Path()
          ..addPolygon(
              [for (final w in ways) center + w * radius * (ring / rings)],
              true),
        hairline);
  }
  for (final w in ways) {
    canvas.drawLine(center, center + w * radius, hairline);
  }
}

void _shape(Canvas canvas, List<Offset> points, Color color) {
  final path = Path()..addPolygon(points, true);
  canvas.drawPath(path, Paint()..color = color.withValues(alpha: .25));
  canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round);
  for (final p in points) {
    canvas.drawCircle(p, 4, Paint()..color = color);
  }
}
