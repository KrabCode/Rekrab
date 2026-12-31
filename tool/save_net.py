"""Writes a network from tool/train_values.py to lib/bots/net_weights.dart, or
several to tracked_net_weights.dart.

python tool/save_net.py <net>.npz
python tool/save_net.py tracked <net>.npz...
"""
import base64, sys
import numpy as np


def text(path):
    net = np.load(path)
    layers = [net[f'w{i}'] for i in range(3)]
    sizes = [layers[0].shape[0]] + [w.shape[1] for w in layers]
    parts = [np.array(sizes, np.float32), net['mean'], net['std']]
    for i, w in enumerate(layers):
        parts += [w.T.ravel(), net[f'b{i}']]
    code = base64.b64encode(np.concatenate(parts).astype('<f4').tobytes()).decode()
    print(path, sizes, len(code) // 1024, 'KB')
    return '\n'.join(f"    '{code[i:i + 76]}'" for i in range(0, len(code), 76))


def save(name, body):
    open(f'lib/bots/{name}.dart', 'w', newline='\n').write(
        '// Made by tool/save_net.py from flops solved with GTOpen. Do not edit.\n\n'
        f'/// See solver_net.dart for how to read it.\n{body}')


if sys.argv[1] == 'tracked':
    nets = ',\n'.join(text(p) for p in sys.argv[2:])
    save('tracked_net_weights', f'const trackedNetWeights = [\n{nets},\n];\n')
else:
    save('net_weights', f'const netWeights =\n{text(sys.argv[1])};\n')
