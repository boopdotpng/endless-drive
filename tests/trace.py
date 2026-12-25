"""Scores and plots tests/trace.gd recordings. No dependencies beyond numpy and pillow."""
import csv, sys, math
import numpy as np
from PIL import Image, ImageDraw
runs = {}
for p in sys.argv[2:]:
    for r in csv.DictReader(open(p)): runs.setdefault((r['car'], r['move'], int(r['kmh'])), []).append(r)
col = lambda R, k: np.array([float(r[k]) for r in R])
bad = 0
for (car, move, kmh), R in sorted(runs.items()):
    t, s, yaw, ax, drift, roll = (col(R, k) for k in ('t', 'stick', 'yaw', 'ax', 'drift', 'roll'))
    line = f'{car:6} {move:7}{kmh:4}'
    if move == 'corner':
        i = (t > .5) & (t < 2.1); steady = yaw[(t > 1.5) & (t < 2.1)].mean()
        bite = t[i][np.argmax(yaw[i] > .9 * steady)] - .5; over = yaw[i].max() / steady - 1
        after = np.abs(yaw) > .06 * abs(steady); out = t[after].max() - 2.1
        g = np.abs(ax[(t > 1.5) & (t < 2.1)]).mean()
        ok = bite < .3 and over < .2 and out < .45
        line += f'  {g:4.2f} g  bite {bite:4.2f}s  overshoot {over*100:3.0f}%  straight again {out:4.2f}s'
    else:
        end = {'lane': 1.2, 'esses': 3.9, 'jab': .62}[move]
        left = np.abs(yaw[t > end + .5]).max(); w = yaw[t > end]; w = w[np.abs(w) > .4]
        flips = int((np.sign(w[1:]) != np.sign(w[:-1])).sum()) if len(w) > 1 else 0
        ok = left < 1.5 and flips <= 1 and np.abs(drift).max() < 11
        line += f'  left over after 0.5s {left:4.1f} deg/s  swings {flips}'
    line += f'  tail {np.abs(drift).max():4.1f}  roll {np.abs(roll).max():3.1f}'
    bad += not ok
    print('ok  ' if ok else 'BAD ', line)
print('TRACE', 'OK' if not bad else f'{bad} BAD')
cars = sorted({k[0] for k in runs}); moves = ['corner', 'lane', 'esses', 'jab']; W, H = 560, 250
im = Image.new('RGB', (W * 3, H * 4), '#17101f'); d = ImageDraw.Draw(im)
C = ['#ff6f9c', '#4fe3f0', '#ffc46b', '#9dff8a']
for y, m in enumerate(moves):
    for x, k in enumerate((70, 130, 200)):
        ox, oy = x * W, y * H + H // 2; d.text((ox + 8, y * H + 6), f'{m} at {k} km/h: white = stick, colour = turn rate', fill='#bbb')
        d.line([(ox, oy), (ox + W, oy)], fill='#443a50')
        for j, c in enumerate(cars):
            R = runs.get((c, m, k)); 
            if not R: continue
            t, yaw, s = col(R, 't'), col(R, 'yaw'), col(R, 'stick'); T = 5.0; top = max(np.abs(yaw).max(), 1)
            if j == 0: d.line([(ox + a / T * W, oy - b * 90) for a, b in zip(t, s)], fill='#ffffff')
            d.line([(ox + a / T * W, oy - b / top * 90) for a, b in zip(t, yaw)], fill=C[j % 4], width=2)
im.save(sys.argv[1])
