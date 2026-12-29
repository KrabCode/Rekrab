import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';

enum KeyAction {
  fold('Fold'),
  call('Check / Call'),
  raise('Bet / Raise'),
  next('Deal / Skip'),
  zoomIn('Zoom in'),
  zoomOut('Zoom out'),
  zoomReset('Reset zoom'),
  fullscreen('Full screen');

  const KeyAction(this.label);
  final String label;
}

/// A key by its place on the keyboard, so it works in every layout.
@immutable
class KeyBind {
  const KeyBind(this.key, this.printed,
      {this.ctrl = false,
      this.alt = false,
      this.shift = false,
      this.anywhere = false});

  final PhysicalKeyboardKey key;

  /// What it says, for the label.
  final LogicalKeyboardKey printed;
  final bool ctrl, alt, shift;

  /// Also matches [printed] wherever a layout has it, with shift or without.
  final bool anywhere;

  /// The pressed key with its modifiers, or null for a modifier alone.
  static KeyBind? of(KeyEvent event) {
    final held = HardwareKeyboard.instance;
    if (_modifiers.contains(event.physicalKey) || held.isMetaPressed) {
      return null;
    }
    return KeyBind(event.physicalKey, event.logicalKey,
        ctrl: held.isControlPressed,
        alt: held.isAltPressed,
        shift: held.isShiftPressed);
  }

  bool _prints(KeyBind pressed) =>
      anywhere &&
      printed == pressed.printed &&
      ctrl == pressed.ctrl &&
      alt == pressed.alt;

  String get label => [
        if (ctrl) 'Ctrl',
        if (alt) 'Alt',
        if (shift) 'Shift',
        printed == LogicalKeyboardKey.space ? t('Space') : printed.keyLabel,
      ].join('+');

  @override
  bool operator ==(Object other) =>
      other is KeyBind &&
      key == other.key &&
      ctrl == other.ctrl &&
      alt == other.alt &&
      (shift == other.shift || anywhere || other.anywhere);

  @override
  int get hashCode => Object.hash(key, ctrl, alt);

  Map<String, dynamic> toJson() => {
        'key': key.usbHidUsage,
        'printed': printed.keyId,
        'ctrl': ctrl,
        'alt': alt,
        'shift': shift,
        'anywhere': anywhere,
      };

  static KeyBind fromJson(Map<String, dynamic> j) => KeyBind(
      PhysicalKeyboardKey(j['key'] as int),
      LogicalKeyboardKey(j['printed'] as int),
      ctrl: j['ctrl'] as bool,
      alt: j['alt'] as bool,
      shift: j['shift'] as bool,
      anywhere: j['anywhere'] as bool);
}

const _modifiers = [
  PhysicalKeyboardKey.controlLeft, PhysicalKeyboardKey.controlRight, //
  PhysicalKeyboardKey.altLeft, PhysicalKeyboardKey.altRight,
  PhysicalKeyboardKey.shiftLeft, PhysicalKeyboardKey.shiftRight,
  PhysicalKeyboardKey.metaLeft, PhysicalKeyboardKey.metaRight,
  PhysicalKeyboardKey.capsLock,
];

const _defaults = {
  KeyAction.fold: [KeyBind(PhysicalKeyboardKey.keyF, LogicalKeyboardKey.keyF)],
  KeyAction.call: [KeyBind(PhysicalKeyboardKey.keyC, LogicalKeyboardKey.keyC)],
  KeyAction.raise: [KeyBind(PhysicalKeyboardKey.keyR, LogicalKeyboardKey.keyR)],
  KeyAction.next: [
    KeyBind(PhysicalKeyboardKey.space, LogicalKeyboardKey.space)
  ],
  KeyAction.zoomIn: [
    KeyBind(PhysicalKeyboardKey.equal, LogicalKeyboardKey.add,
        ctrl: true, anywhere: true),
    KeyBind(PhysicalKeyboardKey.equal, LogicalKeyboardKey.equal,
        ctrl: true, anywhere: true),
    KeyBind(PhysicalKeyboardKey.numpadAdd, LogicalKeyboardKey.numpadAdd,
        ctrl: true),
  ],
  KeyAction.zoomOut: [
    KeyBind(PhysicalKeyboardKey.minus, LogicalKeyboardKey.minus,
        ctrl: true, anywhere: true),
    KeyBind(PhysicalKeyboardKey.minus, LogicalKeyboardKey.underscore,
        ctrl: true, anywhere: true),
    KeyBind(PhysicalKeyboardKey.numpadSubtract,
        LogicalKeyboardKey.numpadSubtract,
        ctrl: true),
  ],
  KeyAction.zoomReset: [
    KeyBind(PhysicalKeyboardKey.digit0, LogicalKeyboardKey.digit0, ctrl: true),
    KeyBind(PhysicalKeyboardKey.numpad0, LogicalKeyboardKey.numpad0,
        ctrl: true),
  ],
  KeyAction.fullscreen: [
    KeyBind(PhysicalKeyboardKey.f11, LogicalKeyboardKey.f11),
    KeyBind(PhysicalKeyboardKey.enter, LogicalKeyboardKey.enter, alt: true),
  ],
};

class Keybinds {
  Keybinds();

  final _binds = {..._defaults};

  String label(KeyAction action) => _binds[action]!.first.label;

  /// Empty without a second key.
  String secondLabel(KeyAction action) =>
      _binds[action]!.elementAtOrNull(1)?.label ?? '';

  /// What [event] does. The printed key wins over its place.
  KeyAction? of(KeyEvent event) {
    final pressed = event is KeyUpEvent ? null : KeyBind.of(event);
    if (pressed == null) return null;
    return _find((b) => b._prints(pressed)) ?? _find((b) => b == pressed);
  }

  KeyAction? _find(bool Function(KeyBind) test) =>
      KeyAction.values.where((a) => _binds[a]!.any(test)).firstOrNull;

  /// Puts [bind] in the first or second [slot]. An action that loses its only
  /// key gets the replaced one instead. False when there is none to give.
  bool set(KeyAction action, KeyBind bind, [int slot = 0]) {
    bool clashes(KeyBind b) => b == bind || b._prints(bind);
    final mine = [..._binds[action]!];
    final old = mine.elementAtOrNull(slot);
    final had = mine.indexWhere(clashes);
    if (had >= 0 && had != slot) {
      if (old == null) return false;
      mine[had] = old;
    }
    final changed = <KeyAction, List<KeyBind>>{};
    for (final other in KeyAction.values) {
      if (other == action || !_binds[other]!.any(clashes)) continue;
      final left = _binds[other]!.where((b) => !clashes(b)).toList();
      if (left.isEmpty && old == null) return false;
      changed[other] = left.isEmpty ? [old!] : left;
    }
    old == null ? mine.add(bind) : mine[slot] = bind;
    _binds
      ..addAll(changed)
      ..[action] = mine;
    return true;
  }

  void reset() => _binds.addAll(_defaults);

  /// Only what was changed, so new defaults reach everyone else.
  Map<String, dynamic> toJson() => {
        for (final MapEntry(:key, :value) in _binds.entries)
          if (!listEquals(value, _defaults[key]))
            key.name: [for (final b in value) b.toJson()],
      };

  void load(Map<String, dynamic> json) {
    json.forEach((name, binds) {
      final action = KeyAction.values.asNameMap()[name];
      if (action == null) return;
      _binds[action] = [
        for (final b in binds as List) KeyBind.fromJson(b as Map<String, dynamic>)
      ];
    });
  }
}
