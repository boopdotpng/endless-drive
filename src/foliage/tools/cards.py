"""Last step of tests/foliage_bake.gd: /tmp/plant_cards_{0,1,2}.png -> textures/cards.png and cards_n.png."""
import os
import numpy as np
from PIL import Image

PX = 256
here = os.path.join(os.path.dirname(__file__), "..", "textures")
raw = [np.asarray(Image.open(f"/tmp/plant_cards_{k}.png")).astype(np.float32) / 255 for k in range(3)]


def spread(im):
    """Divide by cover, then fill the empty part of each cell from ever coarser averages."""
    h, w = im.shape[:2]
    c = im.reshape(h // PX, PX, w // PX, PX, 4).transpose(0, 2, 1, 3, 4)
    out = np.zeros(c.shape[:-1] + (3,), np.float32)
    done = np.zeros(c.shape[:-1], bool)
    s, lv = PX, c
    while s >= 1:
        a = lv[..., 3:]
        k = PX // s
        col = np.repeat(np.repeat(lv[..., :3] / np.maximum(a, 1e-4), k, 2), k, 3)
        ok = np.repeat(np.repeat(a[..., 0] > (.12 if s == PX else .004), k, 2), k, 3)
        out = np.where((ok & ~done)[..., None], col, out)
        done |= ok
        if s > 1:
            lv = lv.reshape(lv.shape[0], lv.shape[1], s // 2, 2, s // 2, 2, 4).mean((3, 5))
        s //= 2
    return out.transpose(0, 2, 1, 3, 4).reshape(h, w, 3)


col, nor = spread(raw[0]), spread(raw[1])
nor[raw[1].reshape(raw[1].shape)[..., 3].sum() == 0] = .5
save = lambda a, n: Image.fromarray(np.clip(a * 255 + .5, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(here, n))
save(np.concatenate([col, raw[0][..., 3:]], -1), "cards.png")
save(np.concatenate([nor[..., :2], raw[2][..., 3:], np.ones_like(raw[0][..., 3:])], -1), "cards_n.png")
print("wrote cards", raw[0].shape)
