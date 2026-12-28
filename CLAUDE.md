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
- The app updates itself from the latest GitHub release (`lib/game/updater.dart`).
  It needs the tag `vX.Y.Z`, a zip ending in `-windows-x64.zip` and a `Rekrab`
  folder inside, so keep those names. The version inside has to match the tag.
  It stays offline unless asked, or automatic updates are on (off by default).

## Decisions

- Dark, minimal UI. Labels only: no taglines, hints, tooltips or disclaimers.
  When a colour already says it, there are no words for it.
- Player types use cool colours. Grades use green to red, and crab red is for
  the crab and warnings. Keep the groups apart. The PFR chip is a darker red.
- Fold, call and raise look the same, so nothing hints at an answer.
- Folded cards are never shown. Pocket cards go high to low.
- Buy-in is 100 big blinds, or the whole bankroll if that is less. The crab
  refills the bankroll to 1000 and only shows below 1000. Re-buy tops up the
  table stack and shows when the bankroll is 1000 or more.
- The winnings graph restarts at 0 on each Rekrab but stays visible. It is only
  hidden when there is no hand history.
- `lib/engine` and `lib/bots` stay pure Dart, so `tool/` can compile them.
- Ask before adding dependencies. `audioplayers` is the only one so far.

## Coach

- It only uses what the player could see, plus the opponents' types. Never
  their cards or the result.
- Preflop, up to one re-raise: graded against `lib/bots/charts.dart`. Limping or
  calling and then facing a raise, and pots with three raises, still use the
  older hand ranking in `ranges.dart`.
- A raiser much tighter or looser than a TAG is looked up in the chart of the
  position that opens about as much, such as UTG for a station on the BTN. A nit
  who re-raises has a chart of their own, "Tight".
- Postflop: deals opponents hands that fit their actions, plays every option
  to the end many times and grades the chips lost against the best one. A gap
  has to be bigger than chance to count.
- "Good bluff" needs a Good bet that beats not betting, under 70% of a fair
  share of equity, and enough folds to pay for it without any equity.
- The charts assume 100 big blinds. A call of 25% of the stack or more is played
  out with the real stacks instead. At 40 big blinds small pairs still earn.
- Assumes the player continues as a TAG and opponents play like the bots. Clear
  mistakes are reliable, close spots are not. It is not a solver.

## Charts

- Started from "The Course" by Ed Miller, then sized to published 100 big blind
  six-max ranges: [solver opening sizes](https://quintace-external.github.io/articles/ad-hoc/books/book-1/)
  and [PokerStrategy](https://www.pokerstrategy.com/strategy/bss/no-limit-6-max-preflop-ranges/).
- First in is the most reliable part, except SB, where sources disagree. The
  exact hands at the edges are judgment calls.
- Facing a raise there is a chart per raiser. Sources disagree most on the BB:
  PokerStrategy defends 8% against UTG and 25% against CO, the solver about 36%
  and 40 to 52%. The charts sit between, closer to the solver.
- `tool/hand_values.dart` backs up the calls: they earn chips in every chart.
  Do not use it for 3-bets, it likes too many of them against the bots. Its
  4-bets are fair since the bots stopped folding too much to them. Running
  `again` takes about 5 minutes for one pass.
- Facing a re-raise starts from PokerStrategy, which lists every pair of
  positions. KQo and most AJo came out, they lose chips against the bots.
- The sources are listed in `README.md`, along with how grading works.
- Small pairs stay in as calls: they earn well against the bots, though
  published ranges mostly fold them against tight raises.

## Bots

- How much they defend depends on the raiser's position and the raise size, in
  `ranges.dart`. `tool/fold_rates.dart` counts folds by spot. TAGs in the BB
  should fold about 40% to BTN, 48% to CO and 64% to UTG, like the solver.
- After a 3-bet, TAGs and LAGs fold about 45% to a 4-bet. Against an unknown
  4-bettor they allow for bluffs, or they give up on the flop too often. Junk
  4-bets then break even against a TAG and still win a little from a LAG.
- Stations put you on any two cards, except against bets of 60% pot or more on
  the turn and river, or about pot on the flop.

- The Reg (`reg.dart`) is there to teach theory, so it never adjusts to the
  player. It plays the coach's charts, then value bets, bluffs and defends at
  balanced rates. New players start against five of them.
- `tool/exploit.dart` learns the best answers to a type and scores them on other
  deals, after the flop only. At effort .3 it wins 14 bb/100 from the Reg, 36
  from TAG, 58 from LAG, 69 from Nit and 578 from Station. Compare versions with
  the same seed and seconds, since more hands teach it more.
- Betting strong hands 65% of the time instead of 85% took the Reg from 21 to 14.
  Bigger turn and river bets, defending less before the river and bluffing fewer
  medium hands did not help.
- `thinker.dart` plays options out like the coach. It wins by exploiting, not by
  theory, so only `tool/tournament.dart` uses it.

## Stats

- The quadrant borders, 30% of hands played and 62% raises among raises and
  calls, put each bot in its own corner. Nit and TAG are close, 60% and 64%.
- `leakOf` in `lib/game/stats.dart` reads the English labels of a decision.

## Languages

- `lib/l10n.dart` has Czech and Ukrainian: colloquial, with poker terms in
  English. Coach notes and hand logs are saved in English and translated when
  shown, so keep translations of old wording for saved hands.

## Keys

- `lib/game/keybinds.dart` has them all, and the settings change them. They go
  by the place on the keyboard, so they work in every layout. The runner only
  switches full screen when Dart asks it to.

## Gotchas

- `WidgetsFlutterBinding.ensureInitialized()` must run before the sounds load,
  or everything is silent without an error.
- Keep sound clips loaded. Reopening them for each action crackles. Load them one
  at a time, or some players stay silent without an error.
- `tool/hand_values.dart` deals until the raiser fits the chart. A chart that no
  player type fits would never end.
- Fullscreen, window placement and always on top live in `windows/runner`.

## Ideas

- Settle how TAG, LAG and Nit rank. Stations are clearly the weakest.
