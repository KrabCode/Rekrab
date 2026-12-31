"""How often a network gives the grade the solver's own values would give, on
flops it was not trained on.

python tool/check_grades.py <data>.bin <net>.npz [<good> <close> <mistake> <often>]
  Limits are shares of the pot. A move the solver plays more than <often> of
  the time is good whatever its value.
"""
import sys
import numpy as np
import train_values as t

path, name = sys.argv[1:3]
limits = [float(x) for x in sys.argv[3:7]] or [.03, .08, .25, .15]
flops, meta, spots, options = t.load(path)
saved = np.load(name)
net = t.Net.__new__(t.Net)
net.w, net.b = [saved[f'w{i}'] for i in range(3)], [saved[f'b{i}'] for i in range(3)]
held = np.array([int(f.split('-')[1]) % 6 == 0 for f in flops])
on = (meta[:, 4] <= .02) & held[meta[:, 0].astype(int)]
meta, spots, options = meta[on], spots[on], options[on]
values, mix = t.predict(net, spots, options, saved['mean'], saved['std'])
there = options[:, :, 0] > 0
truth = np.where(there, options[:, :, 2], -np.inf)
grade = lambda v, m: np.where(m > limits[3], 0, np.digitize(v.max(1, keepdims=True) - v, limits[:3], right=True))
real, given = grade(truth, options[:, :, 1]), grade(values, mix)
names = ['good', 'close', 'mistake', 'blunder']
for street in (1, 2, 3):
    s = there & (meta[:, 1] == street)[:, None]
    print(['', 'flop', 'turn', 'river'][street], 'options', s.sum())
    for r in range(4):
        row = s & (real == r)
        if row.any():
            print(f'  really {names[r]:8}{100 * row.sum() / s.sum():5.1f}% of options, graded',
                  '  '.join(f'{names[g]} {100 * (given[row] == g).mean():5.1f}%' for g in range(4)))
# What a player sees: of the moves called a mistake or worse, how many are fine.
bad = there & (given >= 2)
print(f'called a mistake or blunder: {bad.sum()}, of which really good {100*(real[bad]==0).mean():.1f}%, close {100*(real[bad]==1).mean():.1f}%')
good = there & (given == 0)
print(f'called good: really mistake {100*(real[good]==2).mean():.2f}%, blunder {100*(real[good]==3).mean():.2f}%')
