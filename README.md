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

Everyone at the table is a Reg until you turn on **Opponent types** in the main menu. Then higher stakes have harder opponents,
from mostly Stations at 1/2 to five Regs at 10/20. You can pick other types for each stake, and the coach grades you
against the types you are playing.

- **Station** calls far too much, **Nit** plays few hands, **TAG** is tight and aggressive, **LAG** is loose and aggressive.
- **Reg** plays close to theory: solved ranges before the flop, and habits learned from a solver after it. It never
  adjusts to you, and it is the hardest type to exploit.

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

**After the flop**, and before it when a call costs a large part of your stack, every option is played out:

1. The options are folding, checking or calling, betting 33%, 67% or 100% of the pot, all in when that is not far above
   the pot, and the size you chose.
2. Opponents are dealt hands that fit their type and what they have done so far.
3. The rest of the hand is played up to 800, 2400 or 8000 times for each option, depending on **Coach** in the settings,
   with the same cards for every option. It stops early once the grade is clear. Opponents play like the bots, and you
   carry on as a solid tight-aggressive player, or as a Reg when only Regs are left.
4. The grade is how many chips your choice loses on average against the best option, as a share of the pot: up to 5% is
   Good, up to 15% Close, up to 40% a Mistake, and more is a Blunder. A gap that could be chance does not count.

**The river against one Reg** is solved instead. No more cards come, so Rekrab works out which hands you both could have
from how a Reg plays them, and finds balanced play for all of them at once, in about a second. The first 5% of the pot
does not count there, because those hands are still a guess.

A bet with a weak hand is called a good bluff when it earns at least as much as not betting, and opponents fold
often enough to pay for it. Other weak bets that are graded Good are just called a bluff.

Clear mistakes are reliable, close spots are not. Apart from that river, this is not a solver: it finds what works against these opponents,
not balanced play that nobody could exploit.

## Preflop solutions

Solved with [GTOpen](https://github.com/MatthewPDingle/GTOpen) by `tool/solve_preflop.dart`, without rake, for opens to
2.5 and 3 big blinds. GTOpen estimates how hands play after the flop, so very close choices are not certain.

## Where the Reg and the coach get their knowledge

[GTOpen](https://github.com/MatthewPDingle/GTOpen) finds balanced play, but it needs a graphics card and several seconds
per flop. Rekrab has to be instant and offline. So the solver does the slow work once, during development, and the app
only ships what was learned from it. Nothing learns while you play.

**Before the flop** there are few enough spots to store the answers. `tool/solve_preflop.dart` solves the game twice, and
saves how often each of the 169 kinds of hands calls and raises in 140 spots, and what that is worth.

**After the flop** there are far too many boards for that, so the Reg was given habits instead, copied from
the solver during development:

1. `tool/solve_postflop.dart` solves flops in common heads-up pots, with the hands a Reg would really have there. It
   follows lines through each one and saves what the solver does with thousands of hands: 89 flops so far.
2. `tool/tune_reg.dart` looks at every saved hand the way the Reg sees it: how strong it is within its own range,
   position, draws on the board, the size of the bet, and so on.
3. It grows a small decision tree for each kind of spot, such as facing a bet on the turn. Each leaf holds how often to
   fold, call or raise with hands like that.
4. A quarter of the flops are kept out of the training and used as an exam, so the trees cannot just remember boards.

Bets between two solved sizes are treated as a mix of both. Much bigger bets, and pots with more players, were not solved
and still use rules written by hand.

**Checks that did not take part in the training:**

- `tool/pokerbench.dart` compares the Reg with solver answers from
  [PokerBench](https://huggingface.co/datasets/RZ412/PokerBench).
- `tool/exploit.dart` looks for ways to beat the Reg. A first version copied the solver well but called every all in, and
  only this check noticed.
- `tool/duel.dart` plays the types against each other.

**The coach** does not follow habits like the Reg. It finds out what each of your options is worth:

- Before the flop it looks up the solver's stored answers. A few rare spots, such as limped pots, use charts made by hand.
- After the flop it plays your hand out hundreds or thousands of times. It knows how each type of opponent plays, so it
  can see which option earns the most.
- On the river against one Reg it solves the hand itself.

`tool/tune_coach.dart` checks how good that is: the solver knows what every option is worth, so it counts how often
the coach marks down a fine move or lets a bad one through, when everyone plays like a Reg. In 611 flop and turn
decisions it let through about 1 in 12 clearly bad moves and marked down about 1 in 20 fine ones. In 552 river decisions,
where it solves the hand itself, it was about 1 in 5 and 1 in 16. Playing those out was worse at both.

## Development

- `lib/engine`: hand evaluator and betting rules, pure Dart
- `lib/bots`: the five player types, plus the coach that grades your decisions
- `lib/game`: table flow, history, stats, saving to `%APPDATA%\Rekrab\save.json` and updates
- `lib/ui`: lobby, table, review and stats screens
- `lib/l10n.dart`: Czech and Ukrainian
- `tool/screenshots_test.dart`: takes the screenshots above, with made-up hands

`flutter test` runs everything, including bot simulations (about half a minute).
`dart run tool/duel.dart <seed> <big blind> tag lag` pits two player types against each other.
`dart run tool/exploit.dart 60 8 .3 1 reg tag` measures how much can be won from each type after the flop, and where.

Sounds are from Casino Audio by Kenney (www.kenney.nl), CC0.

Code is under the MIT licence, see `LICENSE`. The portraits are Microsoft's Fluent Emoji,
also MIT, see `assets/portraits/LICENSE`.
