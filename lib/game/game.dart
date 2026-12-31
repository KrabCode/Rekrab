import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../bots/bot.dart';
import '../bots/coach.dart';
import '../bots/reads.dart';
import '../bots/table_view.dart';
import '../engine/cards.dart';
import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import '../l10n.dart';
import 'achievements.dart';
import 'grading.dart';
import 'hand_record.dart';
import 'keybinds.dart';
import 'patch_notes.dart';
import 'save_file.dart' if (dart.library.js_interop) 'save_file_web.dart';

class Stakes {
  const Stakes(this.small, this.big);
  final int small;
  final int big;
  String get name => '$small/$big';
  int get buyIn => big * 100;
}

const allStakes = [
  Stakes(5, 10), Stakes(10, 20), Stakes(25, 50), Stakes(50, 100), //
];

/// How many lower ones there were before 1.5.0, which older saves count.
const _goneStakes = 2;
const bankroll = 1000;
const hero = 0;

/// By seat. Hands are logged with these, and shown with the names in [Game].
const playerNames = ['Hero', 'Finn', 'Coral', 'Marlow', 'Pearl', 'Crush'];

/// Names from before 1.0.31 and 1.1.1, which older saves and logs still have.
const oldNames = {'You': hero, 'Oyster': 5};

/// The seat behind a name in a log, or -1.
int seatOf(String name) => oldNames[name] ?? playerNames.indexOf(name);

const maxNameLength = 12;

/// How long the result stands before the pot moves, and how long it moves.
const winHold = Duration(milliseconds: 1000);
const winSlide = Duration(milliseconds: 1000);

const minOpacity = .3;

const _historyLimit = 500;

class Game extends ChangeNotifier {
  Game({this.save, Random? random, this.pace = 1, this.onAction, this.onWin, this.onRefill,
      this.grader, this.thinker, this.onError}) : _random = random ?? Random() {
    _load();
  }

  final SaveFile? save;
  final Random _random;

  /// Multiplies every pause. Zero plays instantly.
  final double pace;

  /// Told about every action as it happens, unless muted or skipping.
  final void Function(HandEvent event)? onAction;

  /// Told when the pot goes to its winners, unless muted or skipping.
  final void Function()? onWin;

  /// Told when chips are brought to the table, unless muted.
  final void Function()? onRefill;

  /// Instead of the coach, for tests.
  final Grader? grader;

  /// Decides for the opponents in the background, or else they do it right away.
  final Thinker? thinker;

  /// Told when a grade or an opponent failed, and the game goes on without it.
  /// Without this it stops there, for tests.
  final void Function(Object error, StackTrace stack)? onError;

  /// The version whose notes were shown last. New players have nothing to see.
  String _notesSeen = patchNotes.first.$1;

  List<(String, List<String>)> get newNotes => notesAfter(_notesSeen);

  void sawNotes() {
    _notesSeen = patchNotes.first.$1;
    save?.write(_toJson());
  }

  /// Everything the hero owns, at the table or not, as of the last hand.
  int stack = bankroll;

  /// The most that [stack] ever was after a hand.
  int bestStack = bankroll;

  /// The part of [stack] brought to the table.
  int tableStack = 0;
  int stakesIndex = 0;

  /// Bot types by stakes and then by seat. The hero's seat is null. Only used
  /// with [useTypes].
  List<List<PlayerType?>> _lineups = _defaultLineups;
  List<PlayerType?> get types => _lineups[stakesIndex];

  static const _mixed = <PlayerType?>[
    null, PlayerType.station, PlayerType.lag, PlayerType.tag, //
    PlayerType.station, PlayerType.nit,
  ];
  static final _regulars = List<PlayerType?>.unmodifiable(
      [null, for (var i = 1; i < 6; i++) PlayerType.reg]);

  /// Everyone is the same at every table, except for the highest.
  static final _defaultLineups = [_mixed, _mixed, _mixed, _regulars];

  /// The defaults before 1.1.1, by stakes. Saves have them written out.
  static const _oldLineups = [
    'station nit station lag station',
    'station nit tag station lag',
    'station reg tag reg lag',
  ];

  /// Without this everyone is a regular, and types are not shown.
  bool useTypes = false;

  /// Who is playing this hand, whatever changes in the settings meanwhile.
  List<PlayerType?> _playing = _regulars;
  bool _typesKnown = false;

  /// What the player calls everyone, by seat.
  List<String> names = playerNames;
  final keys = Keybinds();
  bool gradeLive = true;
  bool autoDeal = false;

  /// Rushes through every hand the hero folds before the flop.
  bool skipFolded = false;

  /// Rekrabs after every hand that ends below 1000.
  bool autoRefill = false;
  double volume = .5;
  double zoom = 1;
  bool alwaysOnTop = false;

  /// Of the whole window. Never so low that it cannot be found again.
  double opacity = 1;
  bool autoUpdate = false;

  Effort effort = Effort.standard;

  /// Without the coach nothing is graded.
  bool coach = true;
  bool get gradesLive => coach && gradeLive;

  /// Keeps Bluetooth headphones from dozing off at the table.
  bool keepAwake = false;

  static const _openSize = 3.0, _betSize = .5;

  /// The last raise used to open the pot, in big blinds. Lasts until the hero
  /// sits down again.
  double openSize = _openSize;

  /// The last other bet or raise, as a part of the pot. Lasts as long.
  double betSize = _betSize;

  /// How many times faster than normal the table plays.
  double speed = 1;

  /// For animations, which are timed for a slower table.
  double get rate => speed * 1.5;

  /// How long a result stays up before the table moves on by itself, in
  /// seconds. The speed does not change it.
  double resultPause = 2.5;
  final List<HandRecord> history = [];
  final Map<String, (int hands, int net)> results = {};

  /// Chips won or lost in every hand ever played, oldest first.
  final List<int> nets = [];

  final Set<Feat> feats = {};

  /// Told the titles of achievements, each only once.
  void Function(List<String> titles)? onReached;

  /// How many hands had been played at each Rekrab.
  final List<int> rekrabs = [];
  int _handNumber = 0;

  HoldemHand? hand;

  /// Grades of the current hand. They arrive a moment after each action, so
  /// the hand's history record shares this list.
  List<Decision> decisions = [];
  int _ungraded = 0;

  /// The last action got no grade, so the one before is not about it.
  bool gradeFailed = false;
  Future<void> _grading = Future.value();
  bool _disposed = false;
  int sessionHands = 0;
  int sessionNet = 0;
  bool rekrabQueued = false;
  bool rebuyQueued = false;

  /// Done as soon as the turn reaches the hero. Anything but a fold is dropped
  /// when someone bets or raises first. A fold checks when that is free.
  PlayerAction? queued;
  List<int> _botStacks = [];

  /// The chips last brought to the table, by seat.
  Map<int, int> refills = const {};
  int _button = 0;
  bool _skipping = false;

  /// Done once the last grade has been up long enough to read.
  Future<void> _read = Future.value();

  /// The last grade has not been up long enough yet.
  bool reading = false;

  /// The grade the player wants to keep looking at. Nothing goes on until then.
  Decision? held;
  Completer<void>? _released;

  /// Bumped to make any running hand loop or auto-deal timer stop.
  int _run = 0;

  double get _tempo => pace / rate;
  Duration get _resultPause =>
      Duration(milliseconds: (resultPause * 1000 * pace).round());
  Stakes get stakes => allStakes[stakesIndex];
  bool get handRunning => hand != null && !hand!.finished;
  bool get grading => _ungraded > 0;

  /// Completes once every decision so far has its grade.
  Future<void> get graded => _grading;

  bool get heroToAct => hand?.toAct == hero;
  bool get heroFolded => hand?.seats[hero].folded ?? false;

  /// Waiting for a turn that will come, so an action can be chosen early. One
  /// that still waits for the last grade to be read can be changed too.
  bool get canQueue => heroToAct
      ? queued != null
      : hand?.toAct != null && hand!.needsAction(hero);

  int get heroStack => handRunning ? hand!.seats[hero].stack : tableStack;

  /// Uses the stack from before the hand, so posting a blind changes nothing.
  bool get canRekrab => stack < bankroll;

  /// Tops the table up to a full buy-in from the rest of the bankroll.
  bool get canRebuy => hand != null && !canRekrab && tableStack < fullBuyIn;

  /// 100 big blinds, or whatever is left.
  int get fullBuyIn => min(stack, stakes.buyIn);

  // ---- Table settings ----

  void setStakes(int index) {
    stakesIndex = index;
    _changed();
  }

  void setType(int seat, PlayerType type) {
    _lineups = [..._lineups]..[stakesIndex] = ([...types]..[seat] = type);
    _changed();
  }

  /// The player changed who sits at these stakes.
  bool get lineupChanged => !listEquals(types, _defaultLineups[stakesIndex]);

  void resetLineup() {
    _lineups = [..._lineups]..[stakesIndex] = _defaultLineups[stakesIndex];
    _changed();
  }

  void setUseTypes(bool value) {
    useTypes = value;
    _changed();
  }

  /// An empty name brings back the original one.
  void setName(int seat, String name) {
    final trimmed = name.trim();
    final original = trimmed.isEmpty || seat == hero && trimmed == t('Hero');
    names = [...names]..[seat] = original ? playerNames[seat] : trimmed;
    _changed();
  }

  String nameOf(int seat) =>
      seat == hero && !heroNamed ? t('Hero') : names[seat];

  /// The player picked a name of their own.
  bool get heroNamed => names[hero] != playerNames[hero];

  void setGradeLive(bool value) {
    gradeLive = value;
    _changed();
  }

  void setLanguage(Language value) {
    language = value;
    _changed();
  }

  bool setKey(KeyAction action, KeyBind bind, [int slot = 0]) {
    if (!keys.set(action, bind, slot)) return false;
    _changed();
    return true;
  }

  void resetKeys() {
    keys.reset();
    _changed();
  }

  void setZoom(double value) {
    zoom = value;
    _changed();
  }

  void setOpacity(double value) {
    opacity = value.clamp(minOpacity, 1);
    _changed();
  }

  void setAlwaysOnTop(bool value) {
    alwaysOnTop = value;
    _changed();
  }

  void setOpenSize(double value) {
    openSize = value;
    _changed();
  }

  void setBetSize(double value) {
    betSize = value;
    _changed();
  }

  void setAutoUpdate(bool value) {
    autoUpdate = value;
    _changed();
  }

  void setKeepAwake(bool value) {
    keepAwake = value;
    _changed();
  }

  /// Null turns the coach off.
  void setCoach(Effort? value) {
    coach = value != null;
    effort = value ?? effort;
    if (!coach) release();
    _changed();
  }

  void setSpeed(double value) {
    speed = value;
    _changed();
  }

  void setResultPause(double value) {
    resultPause = value;
    _changed();
  }

  void setVolume(double value) {
    volume = value;
    notifyListeners();
  }

  /// Once the slider is let go, with a sound to judge the level by.
  void saveVolume() {
    _changed();
    if (volume > 0) onWin?.call();
  }

  void setAutoRefill(bool value) {
    autoRefill = value;
    if (value && !handRunning && canRekrab) {
      _refill();
      if (hand != null) _scheduleAutoDeal();
    }
    _changed();
  }

  void setSkipFolded(bool value) {
    skipFolded = value;
    _changed();
  }

  void setAutoDeal(bool value) {
    autoDeal = value;
    _changed();
    if (hand?.finished ?? false) _scheduleAutoDeal();
  }

  /// Starts over with a fresh bankroll and no history. Settings stay.
  void clearData() {
    _run++;
    release();
    hand = null;
    stack = bankroll;
    tableStack = 0;
    rekrabQueued = rebuyQueued = false;
    decisions = [];
    _handNumber = 0;
    history.clear();
    results.clear();
    nets.clear();
    rekrabs.clear();
    names = playerNames;
    bestStack = bankroll;
    feats.clear();
    _changed();
  }

  /// Puts the hero back to 1000, right away or once the hand is over.
  void rekrab() {
    if (!canRekrab) return;
    if (handRunning) {
      rekrabQueued = !rekrabQueued;
    } else {
      _refill();
      rekrabs.add(nets.length);
    }
    _changed();
  }

  /// Tops up to a full buy-in, right away or once the hand is over.
  void rebuy() {
    if (!canRebuy) return;
    if (handRunning) {
      rebuyQueued = !rebuyQueued;
    } else {
      _topUp();
    }
    _changed();
  }

  void _topUp() {
    final added = fullBuyIn - tableStack;
    if (added <= 0) return;
    tableStack = fullBuyIn;
    _showRefills({hero: added});
  }

  void _showRefills(Map<int, int> added) {
    if (added.isEmpty) return;
    refills = added;
    if (volume > 0) onRefill?.call();
  }

  void _refill() {
    stack = bankroll;
    if (hand != null) _topUp();
  }

  // ---- Playing ----

  void sitDown() {
    _botStacks = List.filled(6, stakes.buyIn);
    tableStack = fullBuyIn;
    refills = const {};
    _button = _random.nextInt(6);
    sessionHands = 0;
    sessionNet = 0;
    openSize = _openSize;
    betSize = _betSize;
    hand = null;
    deal();
  }

  /// Leaving mid-hand gives up whatever is already in the pot.
  void leave() {
    _run++;
    release();
    if (handRunning) _settle();
    hand = null;
    _changed();
  }

  /// Waits until nobody is sitting at the table.
  Future<void> untilLeft() async {
    if (hand == null) return;
    final left = Completer<void>();
    void look() {
      if (hand == null && !left.isCompleted) left.complete();
    }

    addListener(look);
    await left.future;
    removeListener(look);
  }

  void deal() {
    if (handRunning || tableStack == 0) return;
    final run = ++_run;
    release();
    _button = (_button + 1) % 6;
    _handNumber++;
    _skipping = false;
    _read = Future.value();
    reading = false;
    queued = null;
    decisions = [];
    gradeFailed = false;
    _typesKnown = useTypes;
    _playing = useTypes ? types : _regulars;
    // Bots top up before every hand, but it only shows once they lost everything.
    _showRefills({
      for (var i = 1; i < 6; i++)
        if (_botStacks[i] == 0) i: stakes.buyIn,
    });
    hand = HoldemHand(
      stacks: [
        tableStack,
        for (var i = 1; i < 6; i++) max(_botStacks[i], stakes.buyIn),
      ],
      button: _button,
      smallBlind: stakes.small,
      bigBlind: stakes.big,
      random: _random,
    );
    notifyListeners();
    unawaited(_play(run));
  }

  /// Acts now, or once it is the hero's turn. Choosing the same again undoes it.
  void choose(PlayerAction action) {
    release();
    if (canQueue) {
      queued = queued?.move == action.move ? null : action;
      notifyListeners();
    } else if (heroToAct) {
      if (action.move == Move.fold && hand!.toCall(hero) == 0) return;
      act(action);
    }
  }

  void hold(Decision decision) {
    held = decision;
    _released ??= Completer();
    notifyListeners();
  }

  void release() {
    if (held == null) return;
    held = null;
    _released?.complete();
    _released = null;
    notifyListeners();
  }

  Future<void> _whileHeld() async {
    while (_released != null) {
      await _released!.future;
      // The click that let go may still be on its way to a button.
      await _pause(700);
    }
  }

  void unqueue() {
    if (queued == null) return;
    queued = null;
    notifyListeners();
  }

  void act(PlayerAction action) {
    if (!heroToAct) return;
    release();
    queued = null;
    final view = TableView.of(hand!, hero);
    if (coach) {
      _grading = _grade(_grading, view, action, decisions);
      unawaited(_keepUp(_read =
          _grading.then((_) => Future.delayed(_resultPause))));
    } else {
      gradeFailed = true;
      _read = Future.value();
      reading = false;
    }
    hand!.act(action);
    _announce();
    // Without live grades there is nothing to read until the hand is over.
    if (_autoSkipped && !gradesLive) _skipping = true;
    notifyListeners();
    unawaited(_play(_run));
    if (_autoSkipped) unawaited(_skipOnceRead(_run));
  }

  Future<void> _grade(Future<void> previous, TableView view,
      PlayerAction action, List<Decision> into) async {
    _ungraded++;
    final result = _attempt(() =>
        grader?.call(view, action, _playing, _random) ??
        gradeInBackground(view, action, _playing, _random, effort: effort));
    await previous;
    final decision = await result;
    if (decision != null) into.add(decision);
    if (identical(into, decisions)) gradeFailed = decision == null;
    _ungraded--;
    if (_disposed) return;
    final recorded = history.any((h) => identical(h.decisions, into));
    recorded ? _changed() : notifyListeners();
  }

  Future<T?> _attempt<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on Object catch (error, stack) {
      if (onError == null) rethrow;
      onError!(error, stack);
      return null;
    }
  }

  Future<void> _keepUp(Future<void> read) async {
    reading = true;
    await read;
    if (_disposed || !identical(read, _read)) return;
    reading = false;
    notifyListeners();
  }

  Future<void> _skipOnceRead(int run) async {
    await _read;
    if (held != null) await _whileHeld();
    if (run == _run) skipToEnd();
  }

  bool get _autoSkipped =>
      skipFolded &&
      hand!.events.any((e) =>
          e.seat == hero &&
          e.kind == EventKind.fold &&
          e.street == Street.preflop);

  /// Rushes through the rest of a hand the hero is no longer in.
  void skipToEnd() {
    if (!heroFolded || !handRunning) return;
    release();
    _skipping = true;
    unawaited(_play(++_run));
  }

  Future<void> _play(int run) async {
    final h = hand!;
    while (!h.finished) {
      if (h.toAct == hero) {
        if (queued != null && gradesLive && reading) {
          final read = _read;
          await read;
          // Another action may have been played meanwhile.
          if (run != _run || !identical(read, _read)) return;
        }
        if (queued != null && held != null) {
          final read = _read;
          await _whileHeld();
          if (run != _run || !identical(read, _read)) return;
        }
        final action = queued;
        queued = null;
        if (action != null &&
            (action.move != Move.raise || h.canRaise(hero))) {
          act(action.move == Move.fold && h.toCall(hero) == 0
              ? const PlayerAction.call()
              : action);
        }
        return;
      }
      final next = h.toAct;
      final thought = next == null || _skipping || thinker == null
          ? null
          : _attempt(() => thinker!(
              TableView.of(h, next), _playing[next]!, _playing, _random));
      await Future.wait([
        _pause(h.toAct == null
            ? (h.runningOut ? 1950 : 1050)
            : 825 + _random.nextInt(675)),
        if (gradesLive && !heroFolded && _mayEnd(h)) _read,
      ]);
      if (held != null) await _whileHeld();
      if (run != _run) return;
      final seat = h.toAct;
      if (seat == null) {
        h.advance();
      } else {
        final price = h.currentBet;
        final action = await thought ??
            decide(TableView.of(h, seat), _playing[seat]!, _random,
                effort: _skipping || thinker != null ? .5 : 1, types: _playing);
        if (held != null) await _whileHeld();
        if (run != _run) return;
        h.act(action);
        if (h.currentBet != price && queued?.move != Move.fold) queued = null;
        _announce();
      }
      notifyListeners();
    }
    _settle();
    _changed();
    _scheduleAutoDeal();
    await Future<void>.delayed(winHold * _tempo);
    if (run == _run && volume > 0 && !_skipping) onWin?.call();
  }

  /// The next step can end the hand, which takes the last grade off the table.
  bool _mayEnd(HoldemHand h) =>
      h.street == Street.river || h.liveSeats.length == 2;

  void _announce() {
    if (volume > 0 && !_skipping) onAction?.call(hand!.events.last);
  }

  Future<void> _pause(int ms) {
    final factor = _skipping ? 0 : (heroFolded || queued?.move == Move.fold ? .35 : 1);
    return Future.delayed(
        Duration(milliseconds: (ms * factor * _tempo).round()));
  }

  /// A mistake holds the table so there is time to read why.
  Future<void> _scheduleAutoDeal() async {
    if (!autoDeal || tableStack == 0) return;
    final run = _run;
    await _grading;
    if (run != _run) return;
    if (decisions.any((d) => d.grade.index >= Grade.mistake.index)) return;
    if (_autoSkipped) {
      await Future.wait([_read, Future<void>.delayed(winHold * _tempo)]);
    } else {
      await Future<void>.delayed(
          (winHold + winSlide) * _tempo + _resultPause);
    }
    if (held != null) await _whileHeld();
    if (run == _run && autoDeal && (hand?.finished ?? false)) deal();
  }

  void _settle() {
    final h = hand!;
    final net = h.seats[hero].net;
    stack += net;
    tableStack = h.seats[hero].stack;
    _botStacks = [for (final s in h.seats) s.stack];

    sessionHands++;
    sessionNet += net;
    nets.add(net);
    final targets = reached(bestStack, stack);
    bestStack = max(bestStack, stack);
    if (targets.isNotEmpty) onReached?.call([...targets.map(targetTitle)]);
    if (stack == 0) _award(const {Feat.broke});
    // Winning the hand can make a queued refill unnecessary.
    if ((rekrabQueued || autoRefill) && canRekrab) {
      _refill();
      // Automatic ones are too many for the graph.
      if (rekrabQueued) rekrabs.add(nets.length);
    }
    if (rebuyQueued) _topUp();
    rekrabQueued = rebuyQueued = false;
    final (hands, total) = results[stakes.name] ?? (0, 0);
    results[stakes.name] = (hands + 1, total + net);
    final record = HandRecord(
          number: _handNumber,
          date: DateTime.now(),
          stakes: stakes.name,
          position: positionName(h.positionOf(hero)),
          hole: h.seats[hero].hole,
          board: h.board,
          net: net,
          log: _log(h),
          decisions: decisions,
          types: _typesKnown ? _playing : const [],
        );
    history.insert(0, record);
    unawaited(_grading.then((_) {
      // The data may have been cleared meanwhile.
      if (history.contains(record)) _award(featsOf(record));
    }));
    if (history.length > _historyLimit) history.removeLast();
  }

  void _award(Set<Feat> done) {
    final fresh = done.difference(feats);
    if (_disposed || fresh.isEmpty) return;
    feats.addAll(fresh);
    onReached?.call([for (final feat in fresh) t(feat.title)]);
    _changed();
  }

  List<String> _log(HoldemHand h) {
    final lines = <String>[];
    var street = Street.preflop;
    void deal(Street s) {
      final cards = h.board.take(s.index + 2).toList();
      final name = s.name[0].toUpperCase() + s.name.substring(1);
      lines.add('$name: ${cardsText(cards)}');
    }

    for (final e in h.events) {
      while (street.index < e.street.index) {
        street = Street.values[street.index + 1];
        deal(street);
      }
      lines.add(eventText(e, playerNames[e.seat]));
    }
    while (street.index < h.street.index) {
      street = Street.values[street.index + 1];
      deal(street);
    }
    if (!h.finished) return lines..add('${playerNames[hero]} left the table');
    for (final i in h.showdown ? h.liveSeats : const <int>[]) {
      lines.add('${playerNames[i]} shows '
          '${cardsText(h.seats[i].hole)}, ${describe(h.scoreOf(i))}');
    }
    for (var i = 0; i < 6; i++) {
      if (h.seats[i].won > 0) {
        lines.add('${playerNames[i]} wins '
            '${h.seats[i].won}');
      }
    }
    return lines;
  }

  // ---- Saving ----

  void _changed() {
    save?.write(_toJson());
    notifyListeners();
  }

  void _load() {
    try {
      final json = save?.read();
      if (json != null) _fromJson(json);
    } on Object {
      history.clear();
      results.clear();
      nets.clear();
      rekrabs.clear();
      save!.setAside();
    }
  }

  Map<String, dynamic> _toJson() => {
        'notesSeen': _notesSeen,
        'stack': stack,
        'bestStack': bestStack,
        'feats': [for (final feat in feats) feat.name],
        'stakes': stakesIndex,
        'newStakes': true,
        // Versions before 1.0.35 need this one.
        'levels': [for (final l in types.skip(1)) l!.name],
        'newLineups': true,
        'lineups': [
          for (final lineup in _lineups)
            [for (final type in lineup.skip(1)) type!.name]
        ],
        'useTypes': useTypes,
        'names': names,
        'gradeLive': gradeLive,
        'autoDeal': autoDeal,
        'skipFolded': skipFolded,
        'autoRefill': autoRefill,
        'volume': volume,
        'language': language.name,
        'zoom': zoom,
        'keys': keys.toJson(),
        'alwaysOnTop': alwaysOnTop,
        'opacity': opacity,
        'autoUpdate': autoUpdate,
        'effort': effort.name,
        'coach': coach,
        'keepAwake': keepAwake,
        'gameSpeed': speed,
        'resultPause': resultPause,
        'handNumber': _handNumber,
        'results': {
          for (final e in results.entries) e.key: [e.value.$1, e.value.$2]
        },
        'nets': nets,
        'rekrabs': rekrabs,
        'history': [for (final h in history) h.toJson()],
      };

  void _fromJson(Map<String, dynamic> j) {
    _notesSeen = j['notesSeen'] as String? ?? beforeNotes;
    stack = j['stack'] as int;
    final moved = j['newStakes'] == null;
    stakesIndex = j['stakes'] as int;
    if (moved) stakesIndex = max(0, stakesIndex - _goneStakes);
    if (j['lineups'] case final List saved) {
      _lineups = [
        for (final (i, lineup) in saved.indexed)
          if (j['newLineups'] == null &&
              _oldLineups.elementAtOrNull(i) == (lineup as List).join(' '))
            _mixed
          else
            [
              null,
              for (final name in lineup as List)
                PlayerType.values.byName(name as String)
            ]
      ];
      if (moved) {
        // 10/20 was the highest, with only regulars.
        final kept = [
          for (final (i, lineup) in _lineups.skip(_goneStakes).indexed)
            i == 1 && listEquals(lineup, _regulars) ? _mixed : lineup
        ];
        _lineups = [...kept, ..._defaultLineups.skip(kept.length)];
      }
    }
    useTypes = j['useTypes'] as bool? ??
        (j['levels'] as List).any((name) => name != PlayerType.reg.name);
    names = (j['names'] as List?)?.cast<String>() ?? playerNames;
    names = [
      for (final (seat, name) in names.indexed)
        oldNames[name] == seat ? playerNames[seat] : name
    ];
    gradeLive = j['gradeLive'] as bool;
    autoDeal = j['autoDeal'] as bool;
    skipFolded = j['skipFolded'] as bool? ?? false;
    autoRefill = j['autoRefill'] as bool? ?? false;
    volume = (j['volume'] as num? ?? (j['sound'] == false ? 0 : .5)).toDouble();
    language = Language.values.asNameMap()[j['language']] ?? Language.en;
    zoom = (j['zoom'] as num? ?? 1).toDouble();
    keys.load(j['keys'] as Map<String, dynamic>? ?? const {});
    alwaysOnTop = j['alwaysOnTop'] as bool? ?? false;
    opacity = (j['opacity'] as num? ?? 1).toDouble().clamp(minOpacity, 1);
    autoUpdate = j['autoUpdate'] as bool? ?? false;
    effort = Effort.values.asNameMap()[j['effort']] ?? Effort.standard;
    coach = j['coach'] as bool? ?? true;
    keepAwake = j['keepAwake'] as bool? ?? false;
    // Until 1.0.39 the usual speed was called 1.5, and 1 was the default.
    final old = (j['speed'] as num? ?? 1).toDouble();
    speed = (j['gameSpeed'] as num?)?.toDouble() ??
        (old == 1 ? 1 : (old / 1.5 * 4).round() / 4).clamp(.5, 2).toDouble();
    resultPause = (j['resultPause'] as num? ?? 2.5).toDouble();
    _handNumber = j['handNumber'] as int;
    (j['results'] as Map<String, dynamic>).forEach((k, v) {
      results[k] = ((v as List)[0] as int, v[1] as int);
    });
    history.addAll([
      for (final h in j['history'] as List)
        HandRecord.fromJson(h as Map<String, dynamic>)
    ]);
    rekrabs.addAll((j['rekrabs'] as List? ?? const []).cast<int>());
    nets.addAll((j['nets'] as List?)?.cast<int>() ??
        [for (final h in history.reversed) h.net]);
    bestStack = j['bestStack'] as int? ?? _bestBefore();
    if (j['feats'] case final List saved) {
      feats.addAll([
        for (final feat in Feat.values)
          if (saved.contains(feat.name)) feat
      ]);
    } else {
      try {
        feats.addAll(history.expand(featsOf));
      } on Object {
        // An odd old hand is no reason to lose the save.
        feats.clear();
      }
    }
  }

  /// Versions before 1.5.0 did not save it. Automatic refills are not in the
  /// save, so it can come out too low.
  int _bestBefore() {
    var now = bankroll, best = max(bankroll, stack);
    for (final (i, net) in nets.indexed) {
      if (rekrabs.contains(i)) now = bankroll;
      now = max(0, now + net);
      best = max(best, now);
    }
    return best;
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    super.dispose();
  }
}
