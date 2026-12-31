# 2026-12-31, afternoon: several players and all ins

The networks now cover everything after the flop. The rules by hand for pots with
several players, for huge bets and for guessing hands from bets are gone.

## Is it better?

Against the solver, on flops that nothing had learned from. The new one is Medium.

| | Good moves marked down | Bad moves let through | Error in the gap | Decision spots |
|---|---|---|---|---|
| Three players, 1.2.0 | 19.9% | 15.7% | 16.3% of the pot | 325 |
| Three players, new | 0.6% | 12.5% | 4.7% | 331 |
| With all ins, 1.2.0 | 13.3% | 32.2% | 13.3% | 419 |
| With all ins, new | 0.5% | 2.8% | 4.6% | 793 |
| Usual heads-up exam, 1.2.0 | 0.1% | 16.3% | 1.7% | 394 |
| Usual heads-up exam, new | 0.0% | 14.3% | 1.6% | 736 |

So 1.2.0 still got pots with all ins and with several players wrong too often.

- **The Reg** loses 8.6 ± 1.9 bb/100 to someone who studied 112,000 hands. It was
  6.3 ± 1.9 in 1.2.0, which is too close to tell apart. It no longer calls too many
  shoves, without a rule for it.
- **Against other types**, the levels match a very long count 73%, 82% and 87% of the
  time, on 115 decisions. With several opponents it is 59%, 70% and 86%, on 37.
  None of them called a good move a mistake.
- **The order of the types** over 870,000 seats dealt at 100 big blinds: Nit +11, Reg +10,
  TAG +6, LAG -1, Station -26 bb/100, all ± 2 to 4.

## Also changed

- **LAG** is less wild after the flop. With the networks in every pot it lost more
  than the Station.
- **Stats:** the border between tight and loose is 33% of hands played, not 30%. The
  TAG sat right on it.
- **A crash** in the new code when two opponents could only be dealt the same card.
  The table would have waited forever for the grade.
- **The test with deep stacks** no longer compares winnings. Over so few hands that
  was luck.

## What it is still bad at

- **Several players:** 75% of the grades match the solver's exactly, against 84%
  heads-up. Four players and re-raised pots were never solved.
- **The river**, as before.
- **Time:** with other types in a pot with several players, Accurate takes about 8
  seconds of work for a typical decision and 25 for a slow one, spread over six
  workers.
- **Numbers by hand** are left in the habits of the types and in how they play
  before the flop.

## 1.3.1: folding full houses

1.3.0 folded an ace on 7h Ah 8d 7s Ac up to 67% of the time to a raise over a raise,
where the solver never does. The coach then recommended bluffs that only worked because
of it. The training data had almost no such rivers.

- `solve_postflop.dart <seed> <seconds> rivers` solves rivers alone, about 3 a second.
  The heads-up networks learned from 680 of them, and the river has its own quick network.
- River folds against a TAG that the solver makes over 97% of the time, graded a Mistake or
  worse: 36% before, 19% after. That hand folds up to 39% now, so it is better, not solved.
- Ordinary grades did not change, and the Reg loses 1.0 ± 2.4 bb/100 to `exploit.dart`.
