#!/usr/bin/env python
"""Draw the plant cards and tileable noise used by src/worlds/route. All procedural.
Usage: tools/.venv/bin/python tools/mapdata/routes/make_textures.py"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "src", "worlds", "route", "textures")
IMPORT = """[remap]
importer="texture"
type="CompressedTexture2D"
[deps]
source_file="res://src/worlds/route/textures/%s"
[params]
compress/mode=%d
compress/normal_map=%d
mipmaps/generate=true
process/fix_alpha_border=%s
detect_3d/compress_to=0
"""
rng = np.random.default_rng(4)


def save(im, name, mode=0, normal=0):
    im.save(os.path.join(OUT, name))
    open(os.path.join(OUT, name + ".import"), "w").write(IMPORT % (name, mode, normal, "false" if name == "noise.png" else "true"))


def down(im, k=4):
    a = np.asarray(im, np.float32)
    al = a[..., 3:] / 255
    pre = np.concatenate([a[..., :3] * al, a[..., 3:]], -1)
    h, w = a.shape[0] // k, a.shape[1] // k
    s = pre.reshape(h, k, w, k, 4).mean((1, 3))
    rgb = s[..., :3] / np.maximum(s[..., 3:] / 255, 1e-3)
    fill = (a[..., :3] * al).sum((0, 1)) / al.sum()
    rgb = np.where(s[..., 3:] < 4, fill, rgb)
    return Image.fromarray(np.clip(np.concatenate([rgb, s[..., 3:]], -1), 0, 255).astype(np.uint8))


def shade(c, k):
    return tuple(int(np.clip(v * k, 0, 255)) for v in c) + (255,)


def spray(d, x, y, ang, length, w, col, dens=1.0):
    """One twig with needles both sides."""
    n = int(length / 5 * dens)
    for i in range(n):
        t = i / n
        px, py = x + math.cos(ang) * length * t, y + math.sin(ang) * length * t
        for s in (-1, 1):
            a = ang + s * rng.uniform(0.7, 1.15)
            l = w * (1 - 0.65 * t) * rng.uniform(0.7, 1.1)
            d.line([px, py, px + math.cos(a) * l, py + math.sin(a) * l], fill=shade(col, rng.uniform(0.6, 1.35)), width=5)
    d.line([x, y, x + math.cos(ang) * length, y + math.sin(ang) * length], fill=shade((70, 52, 36), 1), width=6)


def branch():
    """Conifer branch: grows left to right."""
    im = Image.new("RGBA", (1024, 1024))
    d = ImageDraw.Draw(im)
    d.line([0, 512, 960, 540], fill=(66, 48, 34, 255), width=16)
    for i in range(46):
        t = i / 46
        x, y = 20 + 930 * t, 512 + 28 * t
        s = 1 if i % 2 else -1
        l = (120 + 330 * math.sin(math.pi * min(t * 0.9 + 0.16, 1))) * rng.uniform(0.8, 1.05)
        spray(d, x, y, s * rng.uniform(0.75, 1.1), l, 46, (58, 78, 46))
    return down(im)


def leaves(col, n, size, flat=1.0):
    """Leaf mass for oaks, cypress and shrubs."""
    im = Image.new("RGBA", (1024, 1024))
    d = ImageDraw.Draw(im)
    for i in range(16):
        a = rng.uniform(0, 2 * math.pi)
        d.line([512, 540, 512 + math.cos(a) * 380, 512 + math.sin(a) * 380 * flat], fill=(60, 46, 36, 255), width=9)
    for i in range(n):
        r = 480 * math.sqrt(rng.random()) * rng.uniform(0.75, 1)
        a = rng.uniform(0, 2 * math.pi)
        r *= 0.8 + 0.2 * math.sin(a * 5 + 1)
        x, y = 512 + math.cos(a) * r, 512 + math.sin(a) * r * flat
        b = rng.uniform(0, math.pi)
        s = size * rng.uniform(0.6, 1.2)
        k = rng.uniform(0.55, 1.1) * (1.25 - 0.45 * y / 1024) * (0.65 + 0.5 * i / n)
        c, q = math.cos(b), math.sin(b)
        d.polygon([(x - c * s, y - q * s), (x + q * s * 0.45, y - c * s * 0.45), (x + c * s, y + q * s), (x - q * s * 0.45, y + c * s * 0.45)], fill=shade(col, k))
    return down(im)


def conifer_far():
    im = Image.new("RGBA", (1024, 2048))
    d = ImageDraw.Draw(im)
    d.polygon([(496, 2048), (528, 2048), (515, 60), (509, 60)], fill=(64, 46, 34, 255))
    y = 1800
    while y > 30:
        t = (1800 - y) / 1770
        w = 300 * (1 - t) ** 0.8 + 16
        for s in (-1, 1):
            l = w * rng.uniform(0.45, 1.2)
            for k in range(3):
                spray(d, 512, y + rng.uniform(-14, 14), math.pi / 2 - s * rng.uniform(1.25, 1.75), l, 34 * (1.1 - t * 0.6), (50, 68, 40), 1.4)
        y -= 40 - 16 * t
    return down(im)


def fbm(n, beta, seed, lo=1):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(n) * n
    k = np.hypot(*np.meshgrid(f, f))
    a = np.where(k < lo, 0, 1 / np.maximum(k, 1) ** beta)
    v = np.fft.ifft2(a * np.exp(2j * math.pi * r.random((n, n)))).real
    return v / v.std()


def norm01(v, s=2.2):
    return np.clip(v / (2 * s) + 0.5, 0, 1)


def normal_map(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    n = np.stack([-gx, gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8))


os.makedirs(OUT, exist_ok=True)
save(branch(), "branch.png")
save(leaves((88, 104, 54), 1500, 26), "leaves.png")
save(leaves((60, 80, 50), 2600, 19, 0.6), "cypress.png")
save(leaves((112, 116, 74), 1700, 17), "shrub.png")
save(conifer_far(), "conifer_far.png")
n = 1024
soft, fine, mid = fbm(n, 1.7, 1), fbm(n, 0.9, 2, 20), fbm(n, 1.4, 3, 4)
crack = -np.minimum(np.abs(fbm(n, 1.75, 5, 3)), np.abs(fbm(n, 1.6, 6, 6)) * 1.3)
crack = crack / crack.std()
rock = crack * 0.75 + mid * 0.5 + fine * 0.18
save(Image.fromarray((np.stack([norm01(soft), norm01(rock - rock.mean()), norm01(fine), norm01(mid)], -1) * 255).astype(np.uint8)), "noise.png")
save(normal_map(rock, 2.2), "rock_n.png", 0, 1)
save(normal_map(fine * 0.8 + mid * 0.6, 1.5), "ground_n.png", 0, 1)
print("ok")
