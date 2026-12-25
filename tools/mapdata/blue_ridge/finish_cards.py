#!/usr/bin/env python
"""Shrink the raw card render (shots/br_cards_raw.png) and bleed colour under the cut-out edge."""
import os
import numpy as np
from PIL import Image
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
a = np.asarray(Image.open(os.path.join(ROOT, "shots", "br_cards_raw.png")).convert("RGBA")).astype(float)
h, w = a.shape[:2]
al = a[..., 3:] / 255
small = lambda q: q.reshape(h // 2, 2, w // 2, 2, -1).mean((1, 3))
rgb, al = small(a[..., :3] * al), small(al)
fill, wgt = rgb.copy(), al.copy()
for r in (1, 2, 4, 8, 16, 32):
    b, c = fill.copy(), wgt.copy()
    for ax in (0, 1):
        b = (np.roll(b, r, ax) + b + np.roll(b, -r, ax)) / 3; c = (np.roll(c, r, ax) + c + np.roll(c, -r, ax)) / 3
    need = np.clip(1 - wgt * 3, 0, 1)
    fill += b * need; wgt += c * need
out = np.dstack([np.clip(fill / np.maximum(wgt, 1e-4), 0, 255), al * 255]).astype(np.uint8)
Image.fromarray(out).save(os.path.join(ROOT, "src", "worlds", "blue_ridge", "textures", "cards.png"))
bg = Image.new("RGB", (w // 2, h // 2), (150, 170, 200)); im = Image.fromarray(out); bg.paste(im.convert("RGB"), mask=im.split()[3]); bg.save(os.path.join(ROOT, "shots", "br_cards.png"))
print("cards.png", im.size, "coverage %.2f" % al.mean())
