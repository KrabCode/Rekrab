import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../engine/holdem.dart';
import 'crowd_net_weights.dart';
import 'crowd_turn_net_weights.dart';
import 'net_weights.dart';
import 'late_net_weights.dart';
import 'tracked_crowd_net_weights.dart';
import 'tracked_net_weights.dart';
import 'tracked_ranges.dart';
import 'spot_features.dart';
import 'table_view.dart';

/// A small neural network that has seen what a solver thinks of many thousands
/// of spots after the flop, made by tool/train_values.py. There are others for
/// more than one opponent, which learned from pots with three players.

/// What each option is worth in chips from here, where folding is 0, and how
/// often a solver would play it.
typedef NetAnswer = ({List<double> values, List<double> mix, double equity});

/// The same from several networks, and their average.
typedef Opinions = ({NetAnswer average, List<NetAnswer> each});

/// [detail] sets how many hands and boards it looks at.
NetAnswer askNet(TableView view, List<PlayerAction> options,
    {double detail = 1, Random? random}) {
  final field = _fieldFor(view, detail, random ?? Random(1));
  final hand = field.handFeatures(view.hole);
  if (view.opponents.length > 1) {
    return _answer(
        view,
        options,
        _crowdNet,
        [...spotFeatures(view, field, hand), ...crowdFeatures(view, field)],
        hand.first);
  }
  final spot = spotFeatures(view, field, hand);
  final late = _lateNets[view.street];
  return late == null
      ? _answer(view, options, _net, spot, hand.first)
      : _answer(view, options, late, [...spot, ...lateFeatures(view, field)],
          hand.first);
}

/// Slower and closer. These also know what everyone could still have after
/// everything they did. They learned the same from different starts, so where
/// they disagree, none of them really knows.
Opinions askTrackedNets(TableView view, List<PlayerAction> options,
    {double detail = 1, Random? random}) {
  random ??= Random(1);
  final field = _fieldFor(view, detail, random);
  final later = trackedField(view, random,
      hands: (120 * detail).round(), deals: (60 * detail).round());
  final hand = later.handFeatures(view.hole);
  final crowd = view.opponents.length > 1;
  final late = (crowd ? _trackedCrowdLateNets : _trackedLateNets)[view.street];
  final spot = [
    ...spotFeatures(view, field, field.handFeatures(view.hole)),
    ...later.shape,
    ...hand,
    if (crowd) ...crowdFeatures(view, field),
    if (late != null) ...lateFeatures(view, later),
  ];
  final each = [
    for (final net in late ?? (crowd ? _trackedCrowdNets : _trackedNets))
      _answer(view, options, net, spot, hand.first)
  ];
  List<double> mean(List<double> Function(NetAnswer) of) => [
        for (var i = 0; i < options.length; i++)
          each.fold(0.0, (sum, a) => sum + of(a)[i]) / each.length
      ];
  return (
    average: (
      values: mean((a) => a.values),
      mix: mean((a) => a.mix),
      equity: hand.first,
    ),
    each: each,
  );
}

NetAnswer _answer(TableView view, List<PlayerAction> options, _Net net,
    List<double> spot, double equity) {
  final known = net.prepare(spot);
  final pot = view.pot + view.toCall;
  final values = <double>[], logits = <double>[];
  for (final o in options) {
    final (value, logit) = o.move == Move.fold
        ? (0.0, 0.0)
        : net.run(known, optionFeatures(view, o));
    values.add(value * pot);
    logits.add(logit);
  }
  final top = logits.reduce(max);
  final shares = [for (final l in logits) exp(l - top)];
  final sum = shares.reduce((a, b) => a + b);
  return (
    values: values,
    mix: [for (final s in shares) s / sum],
    equity: equity,
  );
}

/// The ranges only change with the board, so playing a hand out many times can
/// use the same ones again.
final _fields = <String, RangeField>{};

RangeField _fieldFor(TableView view, double detail, Random random) {
  final key = [
    view.seat, ...view.opponents, view.button, detail, view.bigBlind, //
    for (final e in view.preflop) ...[e.seat, e.kind.index, e.to],
    ...view.board,
  ].join(' ');
  if (_fields.length > 400) _fields.clear();
  return _fields[key] ??= RangeField(view, random,
      hands: max(30, (120 * detail).round()),
      deals: max(16, (60 * detail).round()));
}

final _net = _Net(netWeights);

/// Heads-up the turn and the river have their own, which know more about bets
/// on the street and the best hands there. One network for all streets hardly
/// learned raises over raises.
final _lateNets = {
  Street.turn: _Net(turnNetWeights),
  Street.river: _Net(riverNetWeights),
};
final _trackedLateNets = {
  Street.turn: [for (final text in trackedTurnNetWeights) _Net(text)],
  Street.river: [for (final text in trackedRiverNetWeights) _Net(text)],
};
final _trackedNets = [for (final text in trackedNetWeights) _Net(text)];
final _crowdNet = _Net(crowdNetWeights);
final _trackedCrowdLateNets = {
  Street.turn: [for (final text in trackedCrowdTurnNetWeights) _Net(text)],
};
final _trackedCrowdNets = [
  for (final text in trackedCrowdNetWeights) _Net(text)
];

class _Net {
  _Net(String text) {
    final bytes = base64Decode(text);
    final all = Float32List.sublistView(Uint8List.fromList(bytes));
    var at = 0;
    Float32List take(int n) => all.sublist(at, at += n);
    final sizes = [for (final x in take(4)) x.toInt()];
    final spot = sizes[0] - _optionInputs;
    _mean = take(spot);
    _std = take(spot);
    final first = take(sizes[0] * sizes[1]);
    // The first layer in two parts, since the spot is the same for all options.
    _spot = _Layer(first, sizes[0], 0, spot, take(sizes[1]));
    _option = _Layer(first, sizes[0], spot, _optionInputs, Float32List(sizes[1]));
    for (var i = 1; i < sizes.length - 1; i++) {
      final weights = take(sizes[i] * sizes[i + 1]);
      _rest.add(_Layer(weights, sizes[i], 0, sizes[i], take(sizes[i + 1])));
    }
  }

  static const _optionInputs = 4;

  late final Float32List _mean, _std;
  late final _Layer _spot, _option;
  final _rest = <_Layer>[];

  /// The first layer without the option.
  Float32List prepare(List<double> spot) {
    final x = _padded(spot.length);
    for (var i = 0; i < spot.length; i++) {
      x[i] = (spot[i] - _mean[i]) / _std[i];
    }
    return _spot.run(x);
  }

  (double, double) run(Float32List known, List<double> option) {
    var x = _option.run(_padded(_optionInputs)..setAll(0, option));
    for (var i = 0; i < known.length; i++) {
      x[i] += known[i];
    }
    for (final layer in _rest) {
      for (var i = 0; i < x.length; i++) {
        if (x[i] < 0) x[i] *= .01;
      }
      x = layer.run(x);
    }
    return (x[0], x[1]);
  }
}

/// Room for [n] numbers and up to the next four.
Float32List _padded(int n) => Float32List((n + 3) ~/ 4 * 4);

/// Browsers have no real way to do four numbers at once.
const _web = identical(0, 0.0);

class _Layer {
  /// Takes [inputs] numbers from [from] on out of every row of [width].
  _Layer(Float32List weights, int width, int from, int inputs, this._biases)
      : _inputs = _padded(inputs).length {
    _weights = Float32List(_inputs * _biases.length);
    for (var o = 0; o < _biases.length; o++) {
      for (var i = 0; i < inputs; i++) {
        _weights[o * _inputs + i] = weights[o * width + from + i];
      }
    }
    if (!_web) _fours = Float32x4List.sublistView(_weights);
  }

  final int _inputs;
  final Float32List _biases;

  /// By output, so that each one reads its inputs in a row.
  late final Float32List _weights;
  late final Float32x4List _fours;

  Float32List run(Float32List x) {
    final out = _padded(_biases.length);
    if (_web) {
      for (var o = 0, at = 0; o < _biases.length; o++) {
        var sum = _biases[o];
        for (var i = 0; i < _inputs; i++) {
          sum += x[i] * _weights[at++];
        }
        out[o] = sum;
      }
      return out;
    }
    final four = Float32x4List.sublistView(x), n = four.length;
    for (var o = 0, at = 0; o < _biases.length; o++) {
      var sum = Float32x4.zero();
      for (var i = 0; i < n; i++) {
        sum += four[i] * _fours[at++];
      }
      out[o] = _biases[o] + sum.x + sum.y + sum.z + sum.w;
    }
    return out;
  }
}
