"""Learns what every option is worth and how often the solver plays it from
tool/value_data.dart, for the coach and the regular.

python tool/train_values.py <data>.bin <seconds> <size> <seed> <out>.npz [<all>]
  Every sixth flop is only used to score it, unless <all> is given.
  WIDTH is how many numbers a decision has. INIT is a network to start from,
  which can know fewer numbers about the spot, and RATE how fast to learn.
  Needs numpy and nothing else.
"""
import os
os.environ.setdefault('OPENBLAS_NUM_THREADS', '6')
import sys, time
import numpy as np

META, OPTIONS, EACH = 5, 6, 7
SHARP = 10


def load(path):
    flops = open(path + '.flops').read().split('\n')
    raw = np.fromfile(path, np.float32)
    width = WIDTH if WIDTH else None
    if width is None or raw.size % width:
        raise SystemExit('unexpected width')
    raw = raw.reshape(-1, width)
    spots = raw[:, META:width - OPTIONS * EACH]
    options = raw[:, width - OPTIONS * EACH:].reshape(-1, OPTIONS, EACH)
    return flops, raw[:, :META], spots, options


WIDTH = int(os.environ.get('WIDTH', 111))


class Net:
    def __init__(self, inputs, size, rng):
        sizes = [inputs, size, size, 2]
        self.w = [rng.normal(0, np.sqrt(2 / a), (a, b)).astype(np.float32)
                  for a, b in zip(sizes, sizes[1:])]
        self.w[-1] *= .1
        self.b = [np.zeros(b, np.float32) for b in sizes[1:]]

    def forward(self, x, keep=False):
        acts = [x]
        for i, (w, b) in enumerate(zip(self.w, self.b)):
            x = x @ w + b
            if i < len(self.w) - 1:
                x = np.maximum(x, .01 * x)
            acts.append(x)
        return acts if keep else x

    def backward(self, acts, grad):
        gw, gb = [], []
        for i in reversed(range(len(self.w))):
            if i < len(self.w) - 1:
                grad = grad * np.where(acts[i + 1] > 0, 1, .01).astype(np.float32)
            gw.append(acts[i].T @ grad)
            gb.append(grad.sum(0))
            grad = grad @ self.w[i].T
        return gw[::-1], gb[::-1]

    def params(self):
        return self.w + self.b


def inputs(spots, options, mean, std):
    """One row per option that is not a fold, which is always worth 0."""
    there = (options[:, :, 0] > 0) & (options[:, :, 3] >= 0)
    row, col = np.nonzero(there)
    x = np.concatenate([(spots[row] - mean) / std, options[row, col, 3:]], 1)
    return x.astype(np.float32), row, col


def predict(net, spots, options, mean, std, step=40000):
    """The value of every option, and how often to play it."""
    there = options[:, :, 0] > 0
    out = np.where(there, 0, -np.inf).astype(np.float32)
    mix = np.where(there, 0, -np.inf).astype(np.float32)
    for s in range(0, len(spots), step):
        x, row, col = inputs(spots[s:s + step], options[s:s + step], mean, std)
        y = net.forward(x)
        out[s + row, col], mix[s + row, col] = y[:, 0], y[:, 1]
    return out, softmax(mix)


def softmax(x):
    e = np.exp(x - x.max(1, keepdims=True))
    return e / e.sum(1, keepdims=True)


def score(guessed, options, meta, name=''):
    """The same measures as tool/check_coach.dart."""
    values, mix = guessed
    there = options[:, :, 0] > 0
    truth = np.where(there, options[:, :, 2], -np.inf)
    loss = truth.max(1, keepdims=True) - truth
    guess = values.max(1, keepdims=True) - values
    pick = values.argmax(1)
    lines = []
    for street, label in [(1, 'flop'), (2, 'turn'), (3, 'river'), (0, 'all')]:
        on = np.ones(len(meta), bool) if street == 0 else meta[:, 1] == street
        if not on.any():
            continue
        t, l, g = there[on], loss[on], guess[on]
        fine, bad = t & (l <= .02), t & (l > .2)
        regret = l[np.arange(len(l)), pick[on]].mean()
        lost = np.where(t, l, 0)
        lines.append(f'{name}{label:6}{on.sum():7} spots: favourite loses {100*regret:5.2f}%'
                     f'  gaps off {100*np.abs(np.minimum(g[t],3)-np.minimum(l[t],3)).mean():5.2f}%'
                     f'  fine marked down {100*(g[fine] > .15).mean():5.2f}%'
                     f'  bad let through {100*(g[bad] <= .15).mean():5.2f}%'
                     f'  | mix loses {100*(mix[on]*lost).sum(1).mean():5.2f}%, solver {100*(options[on][:, :, 1]*lost).sum(1).mean():5.2f}%'
                     f', mix off {50*np.abs(mix[on]-options[on][:, :, 1]).sum(1).mean():5.1f}%')
    return '\n'.join(lines)


def main():
    path, seconds, size, seed, out = sys.argv[1], float(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), sys.argv[5]
    flops, meta, spots, options = load(path)
    held = np.array([len(sys.argv) < 7 and int(f.split('-')[1]) % 6 == 0 for f in flops])
    solved = meta[:, 4] <= .05  # Lines the solver hardly takes are not solved well.
    test = held[meta[:, 0].astype(int)]
    # FLOPS uses only so many of them, to see how much more data helps.
    some = meta[:, 0] < int(os.environ.get('FLOPS', len(flops)))
    train = np.nonzero(solved & ~test & some)[0]
    check = np.nonzero(solved & test)[0]
    rng = np.random.default_rng(seed)
    mean, std = spots[train].mean(0), spots[train].std(0) + .02
    net = Net(spots.shape[1] + EACH - 3, size, rng)
    if init := os.environ.get('INIT'):
        old = np.load(init)
        known = len(old['mean'])
        # What is new comes last and does nothing at first.
        mean[:known], std[:known] = old['mean'], old['std']
        w0 = np.zeros_like(net.w[0])
        w0[:known], w0[-(EACH - 3):] = old['w0'][:known], old['w0'][known:]
        net.w = [w0, old['w1'].copy(), old['w2'].copy()]
        net.b = [old[f'b{i}'].copy() for i in range(3)]
        if len(check):
            print(score(predict(net, spots[check], options[check], mean, std), options[check], meta[check], 'before '))
    m = [np.zeros_like(p) for p in net.params()]
    v = [np.zeros_like(p) for p in net.params()]
    average = [p.copy() for p in net.params()]
    start, step, batch = time.time(), 0, 2048
    order, at = rng.permutation(train), 0
    while (now := (time.time() - start) / seconds) < 1:
        if at + batch > len(order):
            order, at = rng.permutation(train), 0
        idx = np.sort(order[at:at + batch])
        at += batch
        opts = options[idx]
        x, row, col = inputs(spots[idx], opts, mean, std)
        acts = net.forward(x, True)
        truth = np.zeros((batch, OPTIONS), np.float32)
        guess = np.zeros((batch, OPTIONS), np.float32)
        there = opts[:, :, 0] > 0
        truth[there] = opts[:, :, 2][there]
        guess[row, col] = acts[-1][:, 0]
        n = there.sum(1, keepdims=True)
        # Grades come from the gaps between options, so those count the most.
        off = (guess - truth) * there
        centred = (off - off.sum(1, keepdims=True) / n) * there
        soft = lambda e, d: np.clip(e, -d, d)
        g = soft(centred, .3)
        g = (g - g.sum(1, keepdims=True) / n) * there + .15 * soft(off, .3)
        # Moves that lose are played less than the solver's noise would have it.
        logits = np.where(there, 0, -np.inf).astype(np.float32)
        logits[row, col] = acts[-1][:, 1]
        best = np.where(there, truth, -np.inf).max(1, keepdims=True)
        want = opts[:, :, 1] * np.exp(-SHARP * np.where(there, best - truth, 0))
        want /= want.sum(1, keepdims=True) + 1e-9
        h = .1 * (softmax(logits) - want)
        both = np.stack([g[row, col], h[row, col]], 1)
        gw, gb = net.backward(acts, (both / batch).astype(np.float32))
        step += 1
        rate = float(os.environ.get('RATE', 2e-3)) * min(1, step / 300) * (.02 + .98 * .5 * (1 + np.cos(np.pi * now)))
        for i, (p, d) in enumerate(zip(net.params(), gw + gb)):
            m[i] += .1 * (d - m[i])
            v[i] += .001 * (d * d - v[i])
            p -= (rate * (m[i] / (1 - .9 ** step)) / (np.sqrt(v[i] / (1 - .999 ** step)) + 1e-8)).astype(np.float32)
            if p.ndim > 1:
                p *= 1 - rate * .02
            average[i] += .002 * (p - average[i])
    layers = len(net.w)
    net.w, net.b = average[:layers], average[layers:]
    np.savez(out, mean=mean, std=std, **{f'w{i}': w for i, w in enumerate(net.w)},
             **{f'b{i}': b for i, b in enumerate(net.b)})
    print(f'{len(train)} decisions, {step} steps of {batch} = {step*batch/len(train):.0f} rounds')
    some = rng.choice(train, min(len(train), 40000), replace=False)
    print(score(predict(net, spots[some], options[some], mean, std), options[some], meta[some], 'seen  '))
    if len(check):
        print(score(predict(net, spots[check], options[check], mean, std), options[check], meta[check], 'unseen '))


if __name__ == '__main__':
    main()
