import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/holdem.dart';
import '../game/game.dart';
import 'theme.dart';

class ActionBar extends StatefulWidget {
  const ActionBar({super.key, required this.hand, required this.onAction});

  final HoldemHand hand;
  final ValueChanged<PlayerAction> onAction;

  @override
  State<ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<ActionBar> {
  late final HoldemHand _hand = widget.hand;
  late final int _low = _hand.minRaiseTo(hero);
  late final int _high = _hand.maxRaiseTo(hero);
  late final int _toCall = _hand.toCall(hero);
  late int _to = _presets.length > 1 ? _presets[1].$2 : _low;

  late final List<(String, int)> _presets = _buildPresets();

  List<(String, int)> _buildPresets() {
    final bb = _hand.bigBlind;
    int pot(double f) =>
        _hand.currentBet + ((_hand.pot + _toCall) * f).round();
    final unraised =
        _hand.street == Street.preflop && _hand.currentBet == bb;
    final options = unraised
        ? [
            ('2.5 BB', (bb * 2.5).round()),
            ('3 BB', bb * 3),
            ('4 BB', bb * 4),
            ('5 BB', bb * 5),
          ]
        : [
            ('⅓ pot', pot(1 / 3)),
            ('½ pot', pot(.5)),
            ('¾ pot', pot(.75)),
            ('Pot', pot(1)),
          ];
    return [
      for (final (label, to) in options)
        if (to >= _low && to < _high) (label, to),
      ('All in', _high),
    ];
  }

  void _set(int to) => setState(() => _to = to.clamp(_low, _high));

  /// One big blind per notch, up for more.
  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event,
        (_) => _set(_to - event.scrollDelta.dy.sign.toInt() * _hand.bigBlind));
  }

  void _raise() => widget.onAction(PlayerAction.raise(_to));

  @override
  Widget build(BuildContext context) {
    final canRaise = _hand.canRaise(hero);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyR): () {
          if (canRaise) _raise();
        },
      },
      child: Focus(
        autofocus: true,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: canRaise ? _onScroll : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (canRaise) _sizing(),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_toCall > 0)
                    _button('Fold (F)', const PlayerAction.fold(), panel),
                  _button(_toCall == 0 ? 'Check (C)' : 'Call $_toCall (C)',
                      const PlayerAction.call(), raised),
                  if (canRaise)
                    _button(
                        _to == _high
                            ? 'All in $_to (R)'
                            : _hand.currentBet == 0
                                ? 'Bet $_to (R)'
                                : 'Raise to $_to (R)',
                        PlayerAction.raise(_to),
                        foam),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(String label, PlayerAction action, Color color) => Expanded(
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: color == foam ? ink : foam,
                side: color != foam ? const BorderSide(color: line) : null,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => widget.onAction(action),
              child: Text(label, maxLines: 1),
            ),
          ),
        ),
      );

  Widget _sizing() {
    final bb = _hand.bigBlind;
    final range = max(1, _high - _low);
    return Row(
      children: [
        for (final (label, to) in _presets)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 36),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              foregroundColor: _to == to ? foam : mist,
            ),
            onPressed: () => _set(to),
            child: Text(label),
          ),
        Expanded(
          // Squared, so small raises get most of the slider's travel.
          child: Slider(
            value: sqrt((_to - _low) / range).clamp(0, 1),
            label: '$_to',
            onChanged: (v) => _set(_low + (v * v * range).round()),
          ),
        ),
        IconButton(
            tooltip: 'One big blind less',
            onPressed: () => _set(_to - bb),
            icon: const Icon(Icons.remove)),
        IconButton(
            tooltip: 'One big blind more',
            onPressed: () => _set(_to + bb),
            icon: const Icon(Icons.add)),
      ],
    );
  }
}
