import 'updater.dart' show isNewer;

/// What changed, shown once after an update, newest first. Every release needs
/// an entry, translated in l10n.dart.
const patchNotes = <(String, List<String>)>[
  (
    '1.4.0',
    [
      'The coach grades the river much better, most of all on Accurate.',
      'The opponents play the river better, and they are harder to bluff with raises over raises.',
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
