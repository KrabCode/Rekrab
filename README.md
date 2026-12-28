# Rekrab

Offline 6-max no-limit hold'em cash game trainer for Windows. Play chips only.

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

- **Station** calls far too much, **Nit** plays few hands, **TAG** is tight and aggressive, **LAG** is loose and aggressive.
- **Reg** plays close to theory: the preflop charts, then betting, bluffing and defending at balanced rates. It never
  adjusts to you, and it is the hardest type to exploit.

## Stats

**Stats** in the main menu covers your last 500 hands: how tight and aggressive you are, which type that matches, and
what your mistakes have in common. Click a kind of mistake to review those hands.

## How decisions are graded

Every decision is Good, Close, a Mistake or a Blunder. The coach only uses what you could see at the time, plus the
opponents' types. It never looks at their cards or at how the hand ended.

**Before the flop** your play is compared to a chart for your position and what happened before you: first in, over
limpers, facing a raise, facing a re-raise, or facing both. Against a raiser who plays much tighter or looser than usual,
a chart that fits their range is used instead. The further a hand is from the chart, the worse the grade. Spots without
a chart, such as limping and then facing a raise, use a ranking of all starting hands.

**After the flop**, and before it when a call costs a large part of your stack, every option is played out:

1. The options are folding, checking or calling, betting 33%, 67% or 100% of the pot, all in when that is not far above
   the pot, and the size you chose.
2. Opponents are dealt hands that fit their type and what they have done so far.
3. The rest of the hand is played 2400 times for each option, with the same cards for every option. Opponents play like
   the bots, and you carry on as a solid tight-aggressive player.
4. The grade is how many chips your choice loses on average against the best option, as a share of the pot: up to 5% is
   Good, up to 15% Close, up to 40% a Mistake, and more is a Blunder. A gap that could be chance does not count.

A bet with a weak hand is called a good bluff when it earns at least as much as not betting, and opponents fold
often enough to pay for it.

Clear mistakes are reliable, close spots are not. This is not a solver: it finds what works against these opponents,
not balanced play that nobody could exploit.

## Preflop chart sources

- *The Course* by Ed Miller: the starting point for opening and facing a raise
- [Quintace solver articles](https://quintace-external.github.io/articles/ad-hoc/books/book-1/): opening sizes and defending the big blind
- [PokerStrategy 6-max ranges](https://www.pokerstrategy.com/strategy/bss/no-limit-6-max-preflop-ranges/): opening, facing a raise and facing a re-raise
- [BetterPoker on cold 4-bets](https://betterpoker.vercel.app/learn/preflop-mastery/facing-3bets-and-4-betting/cold-4bets-and-cold-calls): facing a raise and a re-raise

The charts are for stacks of 100 big blinds, blended from these and tested against the bots. They are not copied from a solver.

## Development

- `lib/engine`: hand evaluator and betting rules, pure Dart
- `lib/bots`: the five player types, plus the coach that grades your decisions
- `lib/game`: table flow, history, stats, saving to `%APPDATA%\Rekrab\save.json` and updates
- `lib/ui`: lobby, table, review and stats screens
- `lib/l10n.dart`: Czech and Ukrainian

`flutter test` runs everything, including bot simulations (about half a minute).
`dart run tool/duel.dart <seed> <big blind> tag lag` pits two player types against each other.
`dart run tool/exploit.dart 60 8 .3 1 reg tag` measures how much can be won from each type after the flop, and where.

Sounds are from Casino Audio by Kenney (www.kenney.nl), CC0.

Code is under the MIT licence, see `LICENSE`.
