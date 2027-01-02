import 'updater.dart' show isNewer;

/// What changed, shown once after an update, newest first. Every release needs
/// an entry, translated in l10n.dart.
const patchNotes = <(String, List<String>)>[
  (
    '1.6.1',
    [
      'The winnings graph counts all your hands, also after a Rekrab.',
      'The buttons in the top right corner line up with the text next to them.',
    ]
  ),
  (
    '1.6.0',
    [
      'The coach can be turned off in the settings.',
    ]
  ),
  (
    '1.5.1',
    [
      'The trophy button is as gray as the settings.',
    ]
  ),
  (
    '1.5.0',
    [
      'The trophy opens your achievements. Some are for playing well.',
      'The stakes are now 5/10, 10/20, 25/50 and 50/100.',
      'The table no longer freezes on some rivers with several players.',
    ]
  ),
  (
    '1.4.1',
    [
      'Click a grade or its values to keep them up. The table waits until you click somewhere else.',
      'The coach is right a little more often on the turn with several Regs, on Medium and Accurate.',
    ]
  ),
  (
    '1.4.0',
    [
      'The coach is right more often on the turn and the river, most of all on Accurate.',
      'Opponents work out the river properly, so they no longer fold very strong hands there.',
      'What is new shows up here after an update.',
    ]
  ),
];

/// Versions before 1.4.0 did not save which notes were seen.
const beforeNotes = '1.3.1';

List<(String, List<String>)> notesAfter(String version) => [
      for (final note in patchNotes)
        if (isNewer(note.$1, version)) note
    ];
