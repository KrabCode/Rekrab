# Rekrab

Offline 6-max no-limit hold'em cash game trainer. Flutter, Windows for now,
other platforms later. The point is to see good and bad decisions, during a
hand or in the review afterwards. See `README.md` for the folder layout.

## Workflow

- Check: `flutter analyze` and `flutter test`. Set `REKRAB_SHOTS` to a folder
  to save a picture of every screen, and look at the ones you changed.
- Build: `flutter build windows --release`. Close the running app first, since
  it locks the exe. The bankroll and history are saved after every hand.
- Release: bump `version` in `pubspec.yaml` (both parts), check, build, run
  `pwsh tool/package.ps1`, push, then `gh release create vX.Y.Z` with the zip.
- Pushing and releasing need the owner's go-ahead.

## Decisions

- Dark, minimal UI. Labels only: no taglines, hints or disclaimers.
- Player types use cool colours. Grades use green to red, and crab red is for
  the crab and warnings. Keep the groups apart.
- Fold, call and raise look the same, so nothing hints at an answer.
- Folded cards are never shown. Pocket cards go high to low.
- Buy-in is 100 big blinds, or the whole bankroll if that is less. The crab
  refills the bankroll to 1000 and only shows below 1000. Re-buy tops up the
  table stack and shows when the bankroll is 1000 or more.
- The winnings graph restarts at 0 on each Rekrab.
- `lib/engine` and `lib/bots` stay pure Dart, so `tool/` can compile them.
- Ask before adding dependencies. `audioplayers` is the only one so far.

## Coach

- It only uses what the player could see, plus the opponents' types. Never
  their cards or the result.
- Preflop, up to one raise: graded against `lib/bots/charts.dart`. Re-raised
  pots still use the older hand ranking in `ranges.dart`.
- Postflop: deals opponents hands that fit their actions, plays every option
  to the end many times and grades the chips lost against the best one. A gap
  has to be bigger than chance to count.
- Assumes the player continues as a TAG and opponents play like the bots. Clear
  mistakes are reliable, close spots are not. It is not a solver.

## Charts

- Started from "The Course" by Ed Miller, then sized to published 100 big blind
  six-max ranges: [solver opening sizes](https://quintace-external.github.io/articles/ad-hoc/books/book-1/)
  and [PokerStrategy](https://www.pokerstrategy.com/strategy/bss/no-limit-6-max-preflop-ranges/).
- First in is the most reliable part, except SB, where sources disagree. The
  exact hands at the edges are judgment calls.
- Do not fit ranges to the bots. They fold too much, so `tool/hand_values.dart`
  says to raise even 72o from the SB.
- Small pairs stay in as calls: they earn well against the bots, though
  published ranges mostly fold them against tight raises.

## Gotchas

- `WidgetsFlutterBinding.ensureInitialized()` must run before the sounds load,
  or everything is silent without an error.
- Keep sound clips loaded. Reopening them for each action crackles.
- No UTG raise counts as loose, so HJ never faces `vsLoose`. Dealing at random
  until that spot comes up never ends.
- Fullscreen, window placement and always on top live in `windows/runner`.

## Ideas

- A chart per opener, so BB against BTN and BB against CO are separate.
- Bots that defend their blinds more.
- Charts for re-raised pots.
- Settle how TAG, LAG and Nit rank. Stations are clearly the weakest.
