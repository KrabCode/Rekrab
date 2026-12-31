# Rekrab

A 6-max no-limit hold'em cash game trainer that grades every decision you make. Play chips only.

**[Play it in the browser](https://krabcode.github.io/Rekrab/)**, on a computer or a phone, or [download it for Windows](#download)
and play offline.

The browser version can be installed too, and then it also starts offline: use **Install** in the main menu, or
**Add to Home screen** in the browser's own menu if the button is not there.

![At the table, with a grade for the last decision](docs/screenshots/table.png)

## Screenshots

**Main menu:** pick your stakes and opponents. Rekrab refills your bankroll up to 1000 chips. Anything over that is
your personal achievement.

![Main menu](docs/screenshots/menu.png)

**Review:** go back over your hands and see what every option was worth, including the one you should have picked.

![Review](docs/screenshots/review.png)

**Achievements:** the trophy lists them. Some are for playing well, others for winning with 72.

**Stats:** find out what kind of player you are, and which mistakes you keep making.

![Stats](docs/screenshots/stats.png)

**Settings:** set the pace, and how long the coach thinks.

![Settings](docs/screenshots/settings.png)

## Download

You need 64-bit Windows 10 or 11.

1. Open the [latest release](https://github.com/KrabCode/Rekrab/releases/latest).
2. Under **Assets**, download `Rekrab-<version>-windows-x64.zip`. The "Source code" files are not the app.
3. Right-click the zip, choose **Extract All**, and put the `Rekrab` folder somewhere permanent, such as Documents.
4. Open the folder and run `rekrab.exe`. Keep all the files together.

Windows may say it protected your PC, because the app is not signed. Choose **More info**, then **Run anyway**.

## Update

Go to **Settings > Check for updates**, or turn on **Update automatically** there. Rekrab goes online only for this.
Versions before 1.0.10 have to be replaced by hand with a new download.

Your bankroll and history are kept in `%APPDATA%\Rekrab`, so updating or moving the app does not lose them.

## Player types

Everyone at the table is a Reg until you turn on **Opponent types** in the main menu. Then everyone has a type of their own,
except at 50/100, where all five stay Regs. You can pick other types for each stake, and the coach grades you
against the types you are playing.

- **Reg** plays close to theory: solved ranges before the flop, and a small neural network that learned from a solver
  after it. It never adjusts to you, and it is the hardest type to exploit.
- The others have their own starting hands, and after the flop they are the Reg with a bad habit. **Station** calls far
  too much, **Nit** folds too much and rarely bluffs, **TAG** is tight and aggressive with small leaks, and **LAG** bets,
  raises and bluffs too much.

## Stats

**Stats** in the main menu covers your last 500 hands: how tight and aggressive you are, which type that matches, and
what your mistakes have in common. Click a kind of mistake to review those hands.

## How decisions are graded

Every decision is Good, Close, a Mistake or a Blunder. The coach only uses what you could see at the time, plus the
opponents' types. It never looks at their cards or at how the hand ended.

**Before the flop** your play is compared to a solved game with stacks of 100 big blinds: opening, facing a raise, a
re-raise or both, and facing a 4-bet. The grade is how many big blinds your choice loses against the best one. Hands with
more than one good move are Good either way. Against a raiser who plays much tighter or looser than usual, a position with
a range like theirs is used instead, and calling with a pair is always fine unless the raiser is a Reg. Limped pots, and
raises from a Nit who re-raises, use simple charts or a ranking of all starting hands.

**After the flop against Regs**, a neural network answers what folding, checking or calling, and each bet size is worth.
It learned that from a solver. The grade is how much your choice loses against the best option, as a share of the pot: up
to 3% is Good, up to 8% Close, up to 25% a Mistake, and more is a Blunder. A move that the solver itself makes more than
15% of the time is Good too, and so is checking the flop to a Reg who raised before it. **Coach** in the settings sets
how closely it looks:

- **Fast** asks one quick network.
- **Medium** first works out which hands you both could still have after everything you did. Then three networks judge
  each option, and the mildest grade counts.
- **Accurate** looks at more hands and boards, and on the river against one Reg it also solves the street from its start
  and takes the middle of both.

**On the river against one opponent of another type** nothing is left to chance. The coach solves the street with every
hand both of you could have, gives the opponent their type's bad habit, and works out exactly what each option earns.
The opponents play the river the same way, so they have no holes there that theory would not have.

**After the flop against anyone else**, and before it when a call costs a large part of your stack, every option is played out:

1. The options are folding, checking or calling, betting 33%, 67% or 100% of the pot, all in when that is not far above
   the pot, and the size you chose.
2. Opponents are dealt hands that fit their type and what they have done so far.
3. The rest of the hand is played up to 800, 2400 or 8000 times for each option, depending on **Coach**, with the same
   cards for every option. It stops early once the grade is clear. Opponents play like their types. You carry on in
   the way that wins the most from their types.
4. The grade is how many chips your choice loses on average against the best option, as a share of the pot: up to 5% is
   Good, up to 15% Close, up to 40% a Mistake, and more is a Blunder. A gap that could be chance does not count.

When an opponent's type is the reason for a grade, the coach says so.

A bet with a weak hand is called a good bluff when it earns at least as much as not betting, and opponents fold
often enough to pay for it. Other weak bets that are graded Good are just called a bluff.

Clear mistakes are reliable, close spots are not. Against a Reg the coach goes by theory. Against the other types it finds
what works against them, not balanced play that nobody could exploit. Pots with several players are the least certain.

## Preflop solutions

Solved with [GTOpen](https://github.com/MatthewPDingle/GTOpen) by `tool/solve_preflop.dart`, without rake, for opens to
2.5 and 3 big blinds. GTOpen estimates how hands play after the flop, so very close choices are not certain.

## Where the Reg and the coach get their knowledge

[GTOpen](https://github.com/MatthewPDingle/GTOpen) finds balanced play, but it needs a graphics card and several seconds
per flop. Rekrab has to be instant and offline. So the solver does the slow work once, during development, and the app
only ships what was learned from it. Nothing learns while you play.

**Before the flop** there are few enough spots to store the answers. `tool/solve_preflop.dart` solves the game twice, and
saves how often each of the 169 kinds of hands calls and raises in 140 spots, and what that is worth.

**After the flop** there are far too many boards for that, so small neural networks learned from the solver instead:

1. `tool/solve_postflop.dart` solves flops in common heads-up pots, with different stacks and bet sizes up to all in, and
   the hands a Reg would really have there. It does the same with three players, where most start on the turn, since
   whole flops hardly fit on a graphics card. It follows lines through each one and saves what every move is worth and
   how often the solver makes it. Whole flops rarely get to raises over raises on the river, so it also solves hundreds
   of rivers alone, half of them with pairs on the board. The networks learned from about 550 flops, 680 rivers and
   1.7 million decisions heads-up, and 370 boards and 424,000 decisions with three players.
2. `tool/value_data.dart` describes each decision in numbers: how the hand does against what the opponent could have, now
   and on the cards to come, plus position, stacks, bets and the board.
3. `tool/train_values.py` trains the networks. Every sixth board is kept out and used as an exam, so they cannot just
   remember boards.

Several opponents count as one, who holds the best of their hands. That way the networks for them could start from what
the others learned heads-up, and work with any number of players.

**Checks:**

- `tool/check_coach.dart` compares the coach with the solver on boards the networks have never seen. Only 3 to 4% of
  the moves that Medium calls a mistake or worse were really good, heads-up, after all ins and with three players.
- `tool/find_flaws.dart` sorts solved spots by street, bets, board and hand, and lists where the opponents and the coach
  are the furthest from the solver. An average hides what is rare.
- `tool/exploit.dart` looks for ways to beat the Reg. It found that the Reg called far too many huge bets, which nothing
  else had noticed.
- `tool/pokerbench.dart` compares the coach and the Reg with solver answers from
  [PokerBench](https://huggingface.co/datasets/RZ412/PokerBench).
- `tool/tune_answers.dart` measures what works best against each type, and `tool/duel.dart` plays them against each other.

`coach/README.md` has how to improve the coach further, and what did not work.

## Development

- `lib/engine`: hand evaluator and betting rules, pure Dart
- `lib/bots`: the five player types, plus the coach that grades your decisions
- `coach`: how to improve the coach, and what was measured
- `lib/game`: table flow, history, stats, saving to `%APPDATA%\Rekrab\save.json` and updates
- `lib/ui`: lobby, table, review and stats screens
- `lib/l10n.dart`: Czech and Ukrainian
- `tool/screenshots_test.dart`: takes the screenshots above, with made-up hands

`flutter test` runs everything, including bot simulations (a few minutes).
`dart run tool/duel.dart <seed> <big blind> tag lag` pits two player types against each other.
`dart run tool/exploit.dart 60 8 .3 1 reg tag` measures how much can be won from each type after the flop, and where.

Sounds are from Casino Audio by Kenney (www.kenney.nl), CC0.

Code is under the MIT licence, see `LICENSE`. The portraits and the trophy are Microsoft's Fluent Emoji,
also MIT, see `assets/portraits/LICENSE`.
