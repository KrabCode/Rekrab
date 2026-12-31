# Rekrab

Offline 6-max no-limit hold'em cash game trainer. Flutter, Windows for now,
other platforms later. The point is to see good and bad decisions, during a
hand or in the review afterwards. See `README.md` for the folder layout.

## Workflow

- Check: `flutter analyze` and `flutter test`. Set `REKRAB_SHOTS` to a folder
  to save a picture of every screen, and look at the ones you changed.
- Screenshots: `flutter test tool/screenshots_test.dart` takes the ones in the
  README, with made-up hands. Run it only for a release, and look at them.
- Build: `flutter build windows --release`. Close the running app first, since
  it locks the exe. The bankroll and history are saved after every hand.
- Browser version: `pwsh tool/web.ps1` builds it into `docs/`, next to the
  screenshots, for GitHub Pages. It has no isolates, so `grading.dart` works in
  small pieces there. It uses Roboto, since Bahnschrift may not be shared.
  `web/sw.js` makes it installable and saves what it loaded, to start offline. Online
  it always asks for the newest files. The menu has an Install button while the
  browser offers it (`beforeinstallprompt`), which Firefox and iPhones never do. `browser.dart` has its full screen button, which iPhones do not allow.
- Release: bump `version` in `pubspec.yaml` (both parts), check, screenshots, build, run
  `pwsh tool/package.ps1`, push, then `gh release create vX.Y.Z` with the zip.
- Pushing and releasing need the owner's go-ahead.
- The app updates itself from the latest GitHub release (`lib/game/updater.dart`).
  It needs the tag `vX.Y.Z`, a zip ending in `-windows-x64.zip` and a `Rekrab`
  folder inside, so keep those names. The version inside has to match the tag.
  It stays offline unless asked, or automatic updates are on (off by default).

## Decisions

- Dark, minimal UI. Labels only: no taglines, hints, tooltips or disclaimers.
  The exceptions are the info tooltips on "Keep Bluetooth awake" and "Coach".
  When a colour already says it, there are no words for it.
- Opponent types are a switch in the main menu, off for new players: everyone is
  then a Reg, nothing shows types and the menu only has their portraits and names. The
  coach always grades against who is really playing.
- With types on, everyone has the same type at every stake, except for five Regs at
  10/20. The player can change them for each stake.
  Names belong to the seats and never change with it.
- Types are always spelled out, as a chip on the portrait.
- Player types use cool colours. Grades use green to red, and crab red is for
  the crab and warnings. Keep the groups apart. The PFR chip is a darker red.
- Screens are laid out at 1280x720 and scaled (`canvas.dart`). Portrait windows get
  their own layouts, 440 wide, and the table also has one for a phone on its side.
  Places at the table are in `table_layout.dart`. `test/phone_test.dart` walks every
  screen at four sizes.
- Fold, call and raise look the same, so nothing hints at an answer.
- Folded cards are never shown. Pocket cards go high to low.
- Buy-in is 100 big blinds, or the whole bankroll if that is less. The crab
  refills the bankroll to 1000 and only shows below 1000. Re-buy tops up the
  table stack and shows when the bankroll is 1000 or more. Both are small icons next
  to the chip count, a crab and a chip with an arrow up to a line, with a ring while they wait for the hand to end.
  The menu says "Refill chips" next to the crab. A setting refills
  after every hand, which does not count as a Rekrab in the graph.
- Numbers from 10000 on are short, like 10.4k. The action bar, where you pick an
  amount, and the saved logs stay exact.
- The table has no table: the opponents are a row at the top, clockwise from the hero,
  with their bets under them, then the pot, the board and the hero. Every screen size
  uses it, and so do the menu and the small pictures in the review. Bets
  sit right under their player, well above the pot. They fade in there and never travel.
- Portraits are sea creatures in `portrait.dart`, one per seat, and turn grey on a fold.
  Cards take their place at showdown, and the chips move below. Only the winning five
  cards stay bright. No whale or shark, which mean something in
  poker. The octopus and the oyster were hard to recognize.
  Use Fluent's as they are, never our own drawings. They are pictures and not emoji text, to look the same everywhere.
- Only the hero's position is written out, big and left of their cards, since quick
  decisions depend on it. The others just have the dealer button.
- The winnings graph restarts at 0 on each Rekrab but stays visible. It is only
  hidden when there is no hand history.
- `lib/engine` and `lib/bots` stay pure Dart, so `tool/` can compile them.
- Ask before adding dependencies. `audioplayers` is the only one so far.
- The values of every option show with each grade, as the same bars as in the review
  (`ev_bars.dart`): left of the board, or next to the coach's text on phones.

## Coach

- The Coach slider sets how long it thinks (`Effort` in `grading.dart`): up to 800,
  2400 or 8000 hands per option, stopping from a quarter on once the grade is clear.
  Browsers start on Fast, Windows on Accurate. The percentages in its tooltip were
  measured on 185 decisions against 16000 hands, so measure again if the counts change.
- It only uses what the player could see, plus the opponents' types. Never
  their cards or the result.
- Preflop: graded by the big blinds lost in the solved data, `solved.dart`.
  Limped pots and a nit who re-raises have charts by hand in `charts.dart`.
  Limping or calling and then facing a raise, and other unsolved spots, use the
  older hand ranking in `ranges.dart`.
- A raiser much tighter or looser than a TAG is looked up as the position that
  opens about as much, such as UTG for a station on the BTN.
- Calling a raise or a re-raise with a pair is Good unless the raiser is a Reg.
  The solver mostly folds small pairs, but they earn well against the bots.
- Postflop: deals opponents hands that fit their actions, plays every option
  to the end many times and grades the chips lost against the best one. A gap
  has to be bigger than chance to count.
- The river against one Reg is solved in `lib/bots/river.dart` (CFR+), in about a
  second. Both ranges come from the Reg's trees. It ignores the first 5% of the pot
  (`solverDoubt`), or it marks down too many calls on PokerBench, where players
  have other ranges. Check changes against both GTOpen's spots and PokerBench.
- "Good bluff" needs a Good bet that beats not betting, under 70% of a fair
  share of equity, and enough folds to pay for it without any equity. Any other Good
  bet that weak says "Bluff", so the player knows the coach noticed.
- The solved data assumes 100 big blinds. A call of 25% of the stack or more is played
  out with the real stacks instead. At 40 big blinds small pairs still earn.
- `tool/tune_coach.dart` compares it with the solver. Harsher grading marks down
  twice as many fine moves. Working out a Reg's hands from its trees was tried
  and did not help.
- Assumes the player continues as a TAG, or as a Reg when only Regs are left, and
  opponents play like the bots. Clear
  mistakes are reliable, close spots are not. It is not a solver.

## Solved preflop

- `tool/solve_preflop.dart` makes `lib/bots/solved.dart` with GTOpen (Apache 2.0),
  which has to be running. Takes about two minutes on the GPU. Never edit the
  data by hand.
- Solved with the bots' raise sizes, no rake, opens to 2.5 and 3 big blinds, and
  no limping. Values of limping from the SB come from a smaller three-player game.
- GTOpen estimates play after the flop with a neural net, so close hands are not
  certain. Hands with several good moves are Good either way.
- The charts have no page in the app.
- `tool/hand_values.dart` plays hands out against the bots instead. Do not use it
  for 3-bets, it likes too many of them.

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
  player. It mixes like the solved data, then follows habits learned from a solver. New players start against five of them.
- Heads-up after the flop the Reg follows the decision trees in
  `reg_solved.dart`, made by `tool/solve_postflop.dart` (30 minutes) and
  `tool/tune_reg.dart score`, then `fit write`. Never edit them by hand. Bets far
  beyond the solved sizes and multiway pots use the rules in `reg.dart`.
- Always run `tool/exploit.dart` after changing the trees. The first ones matched
  the solver and still lost 100 bb/100, because they called all ins they had
  never seen.
- `tool/exploit.dart` learns the best answers to a type and scores them on other
  deals, after the flop only. At effort .3 it wins 10 bb/100 from the Reg.
  Compare versions with the same seed and seconds, since more hands teach it more.
- Value moves with GTOpen's `exploit` call, not `node`. The solver's own values
  are far too low for moves it never makes.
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

- The mouse's back and forward buttons work on review, settings and stats, which open
  as a `ScreenRoute`. They never leave the table or close a dialog. Browsers use their own.
- `lib/game/keybinds.dart` has them all, and the settings change them. They go
  by the place on the keyboard, so they work in every layout. The runner only
  switches full screen when Dart asks it to.

## Gotchas

- `WidgetsFlutterBinding.ensureInitialized()` must run before the sounds load,
  or everything is silent without an error.
- Keep sound clips loaded. Reopening them for each action crackles. Load them one
  at a time, or some players stay silent without an error.
- With "Keep Bluetooth awake" on, `quiet.wav` loops at the table. Some headphones
  doze off without it and crackle at the next sound.
- `tool/hand_values.dart` deals until the raiser fits the chart. A chart that no
  player type fits would never end.
- Fullscreen, window placement and always on top live in `windows/runner`.

## Ideas

- Settle how TAG, LAG and Nit rank. Stations are clearly the weakest.
