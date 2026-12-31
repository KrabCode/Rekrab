# Making the coach better

Notes for whoever works on the coach next, most likely an AI. The coach is the
point of the app: one wrong "Blunder" costs more trust than ten right ones earn.
Read this before changing `lib/bots`. The dated files next to
this one have what was done and measured.

## How it works now

There is one well trained player, the Reg. Everything else is built on it.

| Part | File | What it does |
|---|---|---|
| Quick network | `solver_net.dart`, `net_weights.dart` | Heads-up after the flop: what each option is worth and how often a solver picks it. Knows both ranges from the play before the flop |
| Three tracked networks | same, `tracked_net_weights.dart` | The same, plus what both can still have after every action. The mildest grade of the three and their average counts |
| Huge bets | `solver_net.dart`, `isHuge` | Over 1.6 pots nothing was solved. The Reg calls as much of its range as the price asks for, and `_hugeValue` works out what such a bet is worth |
| Tracked ranges | `tracked_ranges.dart` | Weighs all 1326 hands by how often that type makes each move |
| River solver | `river.dart` | CFR+ on the river, from the tracked ranges |
| Habits | `habits.dart` | How each type strays from the Reg, and how the player best carries on against it |
| Play-outs | `coach.dart`, `playOut` | Against anyone but one Reg: plays every option to the end against the biased Reg |
| Several players | `reg.dart` | Rules by hand, with numbers for each type. The weakest part |

The three levels in the settings, against one Reg: Fast is the quick network,
Medium the tracked ones, Accurate looks at more hands and averages in the river
solver. Against the
other types they set how many hands are played out.

## How to improve it

GTOpen has to be running for the first step, and only for that one.

1. `solve_postflop.dart` solves random flops and saves what every move is worth
   with thousands of hands, in `coach/data/postflop_spots.jsonl`. It only ever adds.
2. `value_data.dart` turns them into numbers, and again with `tracked`.
3. `train_values.py` trains, with numpy only. Every sixth flop is an exam.
4. `save_net.py` puts a network into the app, and `save_net.py tracked` several.

The data is in `coach/data/`, which git ignores, so it is only on the owner's PC.
`final.jsonl` is what the networks in the app learned from, and `networks/` has the
networks themselves. `postflop_spots.jsonl` has more flops
than the networks in the app learned from. Do not delete it, it took hours.

The tracked network learns from ranges made by the quick one, so a new quick
network means new tracked data and a new tracked network.

## How to measure

- **`check_coach.dart`** is the main one: unseen flops, the solver's own values.
  Look at *fine marked down* first (trust), then *bad let through*, then *gaps
  off*. "Favourite loses" hides a lot, since most options are close anyway.
- **`check_grades.py`** says what the grade limits do. Set the limits from it and
  not by feel.
- **`exploit.dart`** finds holes that copying the solver well does not show. Give
  it 60,000 hands or more, and the same number for both versions.
- **`pokerbench.dart`** comes from another solver with other ranges and sizes. Use
  it to find weak kinds of moves, not as a score to chase.
- **`check_effort.dart`** is for the levels of the slider against other types.
- **`rollouts` in `check_coach.dart`** has the Reg play itself. If it disagrees
  with the network, the Reg's play and its values do not fit together.
- **`tune_answers.dart`** shows whether a type's leak can be punished, and how.

## Do not trust a test because it is green

- The first check of the coach used a Reg with leaks to say what was right. It
  called a flop check with the nuts a blunder, which a solver makes 99% of the
  time. **Never grade the coach with the bots it uses.** Ask the solver.
- Old tests held wrong beliefs, like a "good" small bluff against a Nit where a
  big one earns far more. When a test fails, find out what is true in that spot
  before you change either side.
- A few spots prove nothing. 328 decisions looked perfect at 0% fine moves marked
  down. Always look at how many there were.
- Rows where the solver itself loses over 5% of the pot are left out. It never
  goes there, so it never learned to play there.
- **A network is only as good as what it was shown.** The final one had the best exam
  yet and called far too many shoves of many times the pot, because no solved flop
  had any. The exam comes from the same flops, so it cannot notice what is missing.
  An earlier network did not have this hole, so run `exploit.dart` after every
  retraining, not just once.
- Time limits are part of the training. Do not run anything heavy next to it.

## Tried, and not worth trying again

- Decision trees for the Reg. Easy to exploit and coarse.
- Playing hands out against a Reg to grade a spot against a Reg. The network is
  three times closer and takes no time.
- Starting from the network's value and playing out only the *difference* a type
  makes, with the same cards and dice. Both games drift apart after one different
  move, and it gets noisier. Weighing hands by how likely each player has them is
  much worse still.
- Bigger networks. Twice as wide was no better. Longer training, more hands on the
  river and several networks together all helped.
- Many more flops for the same networks. From 89 to 237 helped little, because the
  errors on seen and unseen flops were already alike.

## Next steps, best first

1. **Solve flops with all ins and huge bets as options** (`a` as a size in GTOpen),
   train on them, and drop the rule for huge bets.
2. **Solve pots with three players**, or at least play them better. They still use
   rules by hand, and the coach leans on them.
3. **The river.** It is the least certain street. Better inputs would help more than
   more data, such as which cards block the hands that call.
4. **More solver play in rare lines**, such as raises on the turn and river, which
   are few in the data.
5. **Solve against the biased types** by locking the opponent's play in the
   solver, to check the play-outs with something that is not a bot.
6. **Type habits from real hands** instead of numbers picked by hand.
7. **Preflop for the types** is still a ranking of hands per type.
8. Idea from the owner, for later: a picture of how the villain's range narrows
   with every action, on request in the review. `trackRanges` already has it.
