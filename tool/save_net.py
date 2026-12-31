"""Writes a network from tool/train_values.py to lib/bots/net_weights.dart, or
several to tracked_net_weights.dart.

python tool/save_net.py <net>.npz
python tool/save_net.py late <turn>.npz <river>.npz <tracked turn>.npz... <tracked river>.npz...
  As many tracked ones for the turn as for the river. The same with crowd_late.
python tool/save_net.py crowd_turn <tracked turn>.npz...
python tool/save_net.py tracked <net>.npz...
python tool/save_net.py crowd <net>.npz
python tool/save_net.py tracked_crowd <net>.npz...
  The last two are for several opponents.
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


kind = sys.argv[1]
if kind.startswith('tracked'):
    nets = ',\n'.join(text(p) for p in sys.argv[2:])
    name = 'Crowd' if kind == 'tracked_crowd' else ''
    save(kind + '_net_weights', f'const tracked{name}NetWeights = [\n{nets},\n];\n')
elif kind == 'crowd_turn':
    some = ',\n'.join(text(p) for p in sys.argv[2:])
    save('crowd_turn_net_weights', f'const trackedCrowdTurnNetWeights = [\n{some},\n];\n')
elif kind in ('late', 'crowd_late'):
    crowd = kind == 'crowd_late'
    start, middle = ('crowdTurn', 'Crowd') if crowd else ('turn', '')
    river_name = 'crowdRiver' if crowd else 'river'
    turn, river, *tracked = sys.argv[2:]
    half = len(tracked) // 2
    body = f'const {start}NetWeights =\n{text(turn)};\n\nconst {river_name}NetWeights =\n{text(river)};\n'
    for name, nets in ('Turn', tracked[:half]), ('River', tracked[half:]):
        some = ',\n'.join(text(p) for p in nets)
        body += f'\nconst tracked{middle}{name}NetWeights = [\n{some},\n];\n'
    save(f'{kind}_net_weights', body)
elif kind == 'crowd':
    save('crowd_net_weights', f'const crowdNetWeights =\n{text(sys.argv[2])};\n')
else:
    save('net_weights', f'const netWeights =\n{text(sys.argv[1])};\n')
