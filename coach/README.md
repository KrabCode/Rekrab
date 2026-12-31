# Making the coach better

Notes for whoever works on the coach next, most likely an AI. The coach is the
point of the app: one wrong "Blunder" costs more trust than ten right ones earn.
Read this before changing `lib/bots`. The dated files next to
this one have what was done and measured.

## How it works now

There is one well trained player, the Reg. Everything else is built on it.

| Part | File | What it does |
|---|---|---|
| Quick network | `solver_net.dart`, `net_weights.dart` | Heads-up on the flop: what each option is worth and how often a solver picks it. Knows both ranges from the play before the flop |
| Three tracked networks | same, `tracked_net_weights.dart` | The same, plus what both can still have after every action. The mildest grade of the three and their average counts |
| Turn and river networks | same, `late_net_weights.dart` | The same two kinds again, one set for each street, heads-up only. `lateFeatures` tells them more about bets on the street, blockers and the best hands |
| Tracked ranges | `tracked_ranges.dart` | Weighs all 1326 hands by how often that type makes each move |
| River solver | `river.dart` | CFR+ from the start of the river, from the tracked ranges. Opponents play heads-up rivers with it, and the coach grades them with it against types with a habit |
| Habits | `habits.dart` | How each type strays from the Reg, and how the player best carries on against it |
| Play-outs | `coach.dart`, `playOut` | Against anyone but Regs, except on heads-up rivers: plays every option to the end against the biased Reg |
| Networks for several opponents | same, `crowd_net_weights.dart`, `tracked_crowd_net_weights.dart` | The opponents count as one, who holds the best of their hands. So the inputs are the same as heads-up, and nine more say how many there are and who still has to act. They learned from pots with three players, starting from the heads-up networks |

The three levels in the settings, against Regs: Fast is the quick network,
Medium the tracked ones, Accurate looks at more hands and, against one Reg, averages
in the river solver. Against the
other types they set how many hands are played out.

## How to improve it

GTOpen has to be running for the first step, and only for that one.

1. `solve_postflop.dart` solves random flops and saves what every move is worth
   with thousands of hands, in `coach/data/postflop_spots.jsonl`. It only ever adds.
   `shoves` as the last argument allows all ins everywhere. `turns` and `flops` are
   for three players. `rivers` and `late_turns` are heads-up from that street on, for
   lines that whole flops hardly ever reach.
2. `value_data.dart` turns them into numbers, and again with `tracked`. Add `late` for
   the turn and river networks.
3. `train_values.py` trains, with numpy only. Every sixth flop is an exam.
4. `save_net.py` puts a network into the app, and `save_net.py tracked` several.
   `crowd` and `tracked_crowd` are the ones for several opponents, `late` the ones for
   the turn and the river.

Set `WIDTH` to 120 or 140 for several opponents. `INIT` starts from another network,
which helped only a little.

The data is in `coach/data/`, which git ignores, so it is only on the owner's PC.
`final.jsonl` and the flops 601 in `postflop_spots.jsonl` are what the heads-up networks
in the app learned from, `three_*.jsonl` is for the others, and `networks/` has the
networks themselves. `postflop_spots.jsonl` has more flops
than the networks in the app learned from. Do not delete it, it took hours.

The tracked network learns from ranges made by the quick one, so a new quick
network means new tracked data and a new tracked network.

## How to measure

- **`check_coach.dart`** is the main one: unseen flops, the solver's own values.
  Look at *fine marked down* first (trust), then *bad let through*, then *gaps
  off*. "Favourite loses" hides a lot, since most options are close anyway.
- **`find_flaws.dart`** sorts solved spots by street, bets, board, hand and stack, and lists
  where the bots and the coach are the furthest off. Run it after every retraining.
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
- **Averages hide what is rare.** 1.3.0 had the best numbers yet and folded a full house
  that only quads beat, two times out of three, to a raise over a raise. Few solved
  flops ever get there. A strange screenshot found it, not a test.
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
- Whole flops with three players. They only fit on the graphics card with some of
  everyone's hands and one bet size. Turns with all hands take 6 seconds each, and
  hundreds of different boards taught much more than many turns of a few flops.
- Rules by hand for huge bets. They marked down 13% of the good moves after all ins,
  and the networks 0.5% once they had seen some.
- Many more flops for the same networks. From 89 to 237 helped little, because the
  errors on seen and unseen flops were already alike.

- Solving the river from the decision on. It trusts the networks about every bet before
  it, and graded worse than they do alone. From the start of the river it is better.
- More late turns and rivers for the same networks. From 2.5 to 4.6 million decisions
  changed nothing on unseen boards.
- Tracking ranges with the tracked networks instead of the quick one. The river solver got
  4% closer, the grades did not, and it took 40% longer. The rivers and turns that were
  solved on their own started from the quick ranges, so they cannot judge this. Use rivers
  from whole flops.

## Next steps, best first

1. **Turn and river networks for several opponents**, half done. Rivers with several Regs
   are the weakest spot: 67% of grades match the solver, and 3.7% of the good moves are
   marked down. The networks had seen only 106,000 decisions there. `three_rivers.jsonl`
   now has 680,000 more, from boards solved on their own (`solve_postflop.dart` with
   `three_rivers`, 1.5 seconds each), and nothing has learned from them yet. The tracked
   turn networks learned from new turns and are in the app since 1.4.1
   (`crowd_turn_net_weights.dart`): 76.8% of the grades right instead of 74.8%. The quick
   one was no better, so it is not. `coach/data/networks/several_wip/` has all of them and
   a patch for `solver_net.dart` that uses quick and river ones too.
   Make the data with `late`, train the rivers, and save with `save_net.py crowd_late`.
   Heads-up is probably near its ceiling. Check how often two solves of the same spot with
   other bet sizes agree before spending more time there.
2. **Four players and re-raised pots with several.** Nothing like them was solved. The
   networks go by what they know from three.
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
