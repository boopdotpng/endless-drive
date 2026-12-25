#!/usr/bin/env python
"""Draw the cumulus panorama, palm frond and pine textures for src/worlds/keys. All procedural.
Usage: tools/.venv/bin/python tools/mapdata/keys/make_textures.py
clouds.png: 360 degrees wide, 0 to 22.5 degrees high. RG = normal (right, up), B = self-shadow, A = coverage."""
import math, os
import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "src", "worlds", "keys", "textures")
rng = np.random.default_rng(12)
IMPORT = """[remap]
importer="texture"
type="CompressedTexture2D"
[deps]
source_file="res://src/worlds/keys/textures/%s"
[params]
compress/mode=0
mipmaps/generate=true
process/fix_alpha_border=%s
detect_3d/compress_to=0
"""


def save(im, name, fix="true"):
    im.save(os.path.join(OUT, name))
    open(os.path.join(OUT, name + ".import"), "w").write(IMPORT % (name, fix))


def fbm(h, w, beta, seed, lo=1):
    r = np.random.default_rng(seed)
    n = max(h, w)
    k = np.hypot(np.fft.fftfreq(h)[:, None] * n, np.fft.fftfreq(w)[None] * n)
    a = np.where(k < lo, 0, 1 / np.maximum(k, 1) ** beta)
    v = np.fft.ifft2(a * np.exp(2j * math.pi * r.random((h, w)))).real
    return v / v.std()


# ---------------------------------------------------------------- clouds
W, H = 8192, 512
PX = W / 360.0                                  # pixels per degree, the same both ways


def balls(kind, w, h):
    """Spheres (x, y, z, r) of one cloud in pixels, base at y = 0, z towards the viewer."""
    out = []
    lumps = []
    if kind == "storm":
        for t in np.linspace(0, 0.84, 15):              # leaning trunk
            for q in (-1, 0, 1):
                lumps.append((w * (0.10 * t + rng.normal(0, 0.025) + q * (0.15 - 0.10 * t)), h * t, 0, w * rng.uniform(0.09, 0.15)))
        for k in range(8):
            u = rng.uniform(-0.5, 0.45)
            lumps.append((u * w, rng.uniform(0.02, 0.42 - 0.7 * abs(u)) * h, 0, w * rng.uniform(0.07, 0.12)))
    else:
        n = int(rng.integers(5, 10))
        top = rng.uniform(-0.25, 0.25)
        for k in range(n):
            u = (k + 0.5) / n - 0.5 + rng.uniform(-0.06, 0.06)
            tall = h * (1 - (1.5 * abs(u - top)) ** 1.5) * rng.uniform(0.55, 1.0)
            r = w * rng.uniform(0.10, 0.19)
            y = 0.0
            while y < max(tall, h * 0.12):
                rr = r * (1 - 0.5 * y / max(h, 1))
                lumps.append((u * w + rng.normal(0, 0.03) * w, y + rr * 0.3, 0, rr))
                y += rr * 0.8
    for x, y, z, r in lumps:
        out.append((x, y, z, r))
        flat = kind == "storm" and y > h * 0.88
        n1 = 5 if flat else 13
        for a in range(n1):                              # cauliflower: balls on balls
            d = rng.normal(size=3)
            d[2] = abs(d[2])
            if flat:
                d[1] *= 0.25
            d /= np.linalg.norm(d)
            r1 = r * rng.uniform(0.28, 0.5)
            c = np.array([x, y, z]) + d * r * 0.86
            out.append((*c, r1))
            if r1 > 5 and not flat:
                for b in range(9):
                    e = rng.normal(size=3)
                    e[2] = abs(e[2])
                    e = e / np.linalg.norm(e) + d * 0.6
                    e /= np.linalg.norm(e)
                    c2 = c + e * r1 * 0.88
                    r2 = r1 * rng.uniform(0.28, 0.5)
                    out.append((*c2, r2))
                    if r2 > 9:
                        for g in range(6):
                            f = rng.normal(size=3)
                            f[2] = abs(f[2])
                            f = f / np.linalg.norm(f) + e * 0.6
                            f /= np.linalg.norm(f)
                            out.append((*(c2 + f * r2 * 0.88), r2 * rng.uniform(0.3, 0.5)))
    return np.array(out)


def blur(a, r):
    """Three box passes, close enough to a Gaussian."""
    k = max(int(r), 1)
    for axis in (0, 1):
        for _ in range(3):
            p = np.pad(a, [(k + 1, k) if q == axis else (0, 0) for q in (0, 1)], mode="edge").cumsum(axis)
            n = p.shape[axis]
            a = (p.take(range(2 * k + 1, n), axis) - p.take(range(0, n - 2 * k - 1), axis)) / (2 * k + 1)
    return a


def draw_cloud(sky, az, base, w, h, kind):
    b = balls(kind, w, h)
    pad = 8
    x0, x1 = int((b[:, 0] - b[:, 3]).min()) - pad, int((b[:, 0] + b[:, 3]).max()) + pad
    y1 = int((b[:, 1] + b[:, 3]).max()) + pad
    X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(-pad, y1) + 0.5)
    depth = np.full(X.shape, -1e9)
    nx, ny, big, cov = (np.zeros(X.shape) for _ in range(4))
    for x, y, z, r in b:
        i0, i1 = max(int(x - r - x0) - 1, 0), min(int(x + r - x0) + 2, X.shape[1])
        j0, j1 = max(int(y - r + pad) - 1, 0), min(int(y + r + pad) + 2, X.shape[0])
        if i0 >= i1 or j0 >= j1:
            continue
        s = (slice(j0, j1), slice(i0, i1))
        u, v = (X[s] - x) / r, (Y[s] - y) / r
        q = u * u + v * v
        zz = z + r * np.sqrt(np.maximum(1 - q, 0))
        cov[s] = np.maximum(cov[s], np.clip((1 - np.sqrt(q)) * r / 1.3, 0, 1))
        m = (q < 1) & (zz > depth[s])
        depth[s] = np.where(m, zz, depth[s])
        nx[s], ny[s] = np.where(m, u, nx[s]), np.where(m, v, ny[s])
    # Self-shadow: how far this point sits behind its blurred surroundings, plus the dark flat base.
    solid = np.where(cov > 0, depth, 0)
    im = np.where(cov > 0, solid, solid[cov > 0].min() if (cov > 0).any() else 0)
    ao = np.zeros(X.shape)
    for rad in (2.5, 7, 18):
        bl = blur(im, rad)
        ao += np.clip((bl - solid) / (rad * 1.5), -0.35, 1)
    ao = np.clip(1 - 0.33 * ao, 0.25, 1)
    ao *= 0.55 + 0.45 * np.clip(Y / max(h * 0.42, 3), 0, 1)
    # Large form on top of the lumps.
    gx = np.clip(X / max(w * 0.55, 1), -1, 1)
    gy = np.clip((Y - h * 0.4) / max(h * 0.7, 1), -1, 1)
    m = np.maximum(cov, 1e-3)
    mix = lambda v: 0.42 * blur(v * m, 1) / blur(m, 1) + 0.38 * blur(v * m, 5) / np.maximum(blur(m, 5), 1e-3) + 0.3 * blur(v * m, 14) / np.maximum(blur(m, 14), 1e-3)
    nx, ny = mix(nx) + gx * 0.32, mix(ny) + gy * 0.25
    soft = max(1.5, h * 0.03)
    cov = cov * np.clip((Y + soft * 0.4) / soft, 0, 1)
    # Fray the edges.
    H1, W1 = X.shape
    f1 = np.roll(FRAY[0], rng.integers(0, 2048), 1)[:H1, :W1] if W1 <= 2048 else np.tile(FRAY[0], (1, 4))[:H1, :W1]
    f2 = np.roll(FRAY[1], rng.integers(0, 2048), 1)[:H1, :W1] if W1 <= 2048 else np.tile(FRAY[1], (1, 4))[:H1, :W1]
    k = min(2.6, 0.8 + h * 0.012)
    jj = np.clip(np.arange(H1)[:, None] + f1 * k, 0, H1 - 1).round().astype(int)
    ii = np.clip(np.arange(W1)[None] + f2 * k, 0, W1 - 1).round().astype(int)
    nx, ny, ao, cov = nx[jj, ii], ny[jj, ii], ao[jj, ii], cov[jj, ii]
    # Composite, wrapping round the compass.
    cx = az * PX
    cols = (np.arange(x0, x1) + int(cx)) % W
    rows = H - 1 - (np.arange(-pad, y1) + int(base * PX))
    ok = (rows >= 0) & (rows < H)
    R, C = np.meshgrid(rows[ok], cols, indexing="ij")
    a = cov[ok][..., None]
    src = np.stack([nx, ny, ao], -1)[ok]
    old = sky[R, C]
    new_a = a + old[..., 3:] * (1 - a)
    rgb = (src * a + old[..., :3] * old[..., 3:] * (1 - a)) / np.maximum(new_a, 1e-4)
    sky[R, C] = np.concatenate([rgb, new_a], -1)


FRAY = [fbm(512, 2048, 1.6, 31, 10), fbm(512, 2048, 1.6, 32, 10)]
def anvil(sky, az, base, w, h):
    """Smooth ice sheet blown out of the top of a storm: long fibres, soft edges, thick over the trunk."""
    hw, hh = int(w * 1.25), int(h * 0.17)
    X, Y = np.meshgrid(np.arange(-hw, hw) + 0.5, np.arange(-hh, hh) + 0.5)
    u, v = X / hw, Y / hh
    r = np.random.default_rng(int(az))
    wob = np.interp(X, np.linspace(-hw, hw, 60), blur(r.normal(0, 1, (1, 60)), 2)[0] * 3)
    thick = np.clip(1 - np.abs(u - 0.12) ** 1.4, 0, 1) ** 0.6 * (0.62 + 0.03 * wob)
    top = np.where(v > 0.25, (v - 0.25) / 0.5, (0.25 - v) / 1.15)
    fib = fbm(2 * hh, 2 * hw, 1.7, int(az) + 9, 3)
    f2 = blur(np.asarray(fib), 1)
    for _ in range(2):
        f2 = (f2 + np.roll(f2, 7, 1) + np.roll(f2, -7, 1) + np.roll(f2, 13, 1)) / 4
    a = np.clip((thick - top) * 2.6 + f2 * 0.45, 0, 1)
    a = a * a * (3 - 2 * a) * np.clip((1 - np.abs(u)) * 3.5, 0, 1) * 0.94
    ny = np.clip((v - 0.15) * 1.0 + f2 * 0.12, -0.9, 0.9)
    ao = np.clip(0.80 + 0.35 * v + f2 * 0.05, 0.4, 1)
    rows = H - 1 - (np.arange(-hh, hh) + int(base * PX + h * 0.97))
    cols = (np.arange(-hw, hw) + int(az * PX + w * 0.1)) % W
    ok = (rows >= 0) & (rows < H)
    R, C = np.meshgrid(rows[ok], cols, indexing="ij")
    al = a[ok][..., None]
    src = np.stack([u * 0.35, ny, ao], -1)[ok]
    old = sky[R, C]
    na = al + old[..., 3:] * (1 - al)
    sky[R, C] = np.concatenate([(src * al + old[..., :3] * old[..., 3:] * (1 - al)) / np.maximum(na, 1e-4), na], -1)


SUN = 263.0                                     # where the sun sets, degrees from north; keep it open


def clouds():
    sky = np.zeros((H, W, 4))
    gap = lambda az: abs((az - SUN + 180) % 360 - 180)
    for k in range(150):                        # far fleet, hugging the horizon
        az = rng.uniform(0, 360)
        h = rng.uniform(0.5, 1.9) * (0.55 if gap(az) < 9 else 1)
        draw_cloud(sky, az, 0.45, rng.uniform(2.2, 6) * PX, h * PX, "cu")
    for az, w, h in ((222, 13, 11.5), (301, 15, 13.0), (96, 14, 12.0), (150, 10, 9.0), (28, 12, 10.5)):
        draw_cloud(sky, az, 0.7, w * PX, h * PX, "storm")
        anvil(sky, az, 0.7, w * PX, h * PX)
    for k in range(46):                         # towering cumulus
        az = rng.uniform(0, 360)
        g = gap(az)
        if g < 13:
            continue
        h = rng.uniform(1.6, 5.5) * (0.6 if g < 25 else 1)
        draw_cloud(sky, az, 1.5, h * rng.uniform(1.0, 2.0) * PX, h * PX, "cu")
    for k in range(17):                         # a few close ones
        az = rng.uniform(0, 360)
        if gap(az) < 22:
            continue
        h = rng.uniform(3.5, 8.5)
        draw_cloud(sky, az, 3.4, h * rng.uniform(1.2, 2.2) * PX, h * PX, "cu")
    out = np.stack([sky[..., 0] * 0.5 + 0.5, sky[..., 1] * 0.5 + 0.5, sky[..., 2], sky[..., 3]], -1)
    out[..., :3] = np.where(sky[..., 3:] < 0.004, [0.5, 0.6, 0.8], out[..., :3])
    save(Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)), "clouds.png")
    # Preview with light from the upper left.
    n = sky[..., :2]
    nz = np.sqrt(np.clip(1 - (n ** 2).sum(-1), 0.02, 1))
    lit = np.clip((n[..., 0] * -0.55 + n[..., 1] * 0.6 + nz * 0.55) * 0.6 + 0.4, 0, 1) * sky[..., 2]
    g = np.linspace(0, 1, H)[:, None, None] ** 0.7
    bg = np.array([70, 120, 190]) * (1 - g) + np.array([175, 200, 220]) * g
    c = np.array([95, 110, 140]) * (1 - lit[..., None]) + np.array([255, 250, 240]) * lit[..., None]
    im = c * sky[..., 3:] + bg * (1 - sky[..., 3:])
    Image.fromarray(im.astype(np.uint8)).save("/tmp/keys/clouds_preview.png")


# ---------------------------------------------------------------- plants
def down(im, k=4):
    a = np.asarray(im, np.float32)
    al = a[..., 3:] / 255
    h, w = a.shape[0] // k, a.shape[1] // k
    s = np.concatenate([a[..., :3] * al, a[..., 3:]], -1).reshape(h, k, w, k, 4).mean((1, 3))
    rgb = s[..., :3] / np.maximum(s[..., 3:] / 255, 1e-3)
    fill = (a[..., :3] * al).sum((0, 1)) / al.sum()
    rgb = np.where(s[..., 3:] < 4, fill, rgb)
    return Image.fromarray(np.clip(np.concatenate([rgb, s[..., 3:]], -1), 0, 255).astype(np.uint8))


def shade(c, k):
    return tuple(int(np.clip(v * k, 0, 255)) for v in c) + (255,)


def frond():
    """Coconut frond, stem at the left edge, leaflets swept towards the tip."""
    w, h = 2048, 1024
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)
    for k in range(150):
        t = k / 150
        x = 120 + 1840 * t
        l = 470 * math.sin(math.pi * min(0.18 + t * 0.86, 1)) ** 0.7
        for s in (-1, 1):
            a = math.radians(68 - 38 * t + rng.normal(0, 4))
            ex, ey = x + math.cos(a) * l * rng.uniform(0.85, 1.05), h / 2 + s * math.sin(a) * l * rng.uniform(0.9, 1.03)
            nx, ny = -(ey - h / 2), ex - x
            m = math.hypot(nx, ny) + 1e-6
            q = 9.5 / m
            c = shade((116, 128, 52), rng.uniform(0.62, 1.2))
            mx, my = x + (ex - x) * 0.45, h / 2 + (ey - h / 2) * 0.45
            d.polygon([(x, h / 2), (mx + nx * q, my + ny * q), (ex, ey), (mx - nx * q, my - ny * q)], fill=c)
    d.polygon([(0, h / 2 - 17), (w - 60, h / 2 - 2), (w - 60, h / 2 + 2), (0, h / 2 + 17)], fill=shade((150, 134, 74), 1))
    return down(im)


def pine():
    """Australian pine: a tall ragged plume of drooping needles."""
    w, h = 1024, 2048
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)
    d.polygon([(500, h), (530, h), (518, 80), (512, 80)], fill=(92, 78, 66, 255))
    for k in range(120):
        t = rng.random() ** 0.85
        y = h * 0.86 - t * h * 0.82
        reach = (45 + 400 * (1 - t) ** 0.8 * min(1, 0.45 + t * 2.2)) * rng.uniform(0.35, 1.1)
        s = rng.choice([-1, 1])
        ex, ey = 512 + s * reach, y - reach * rng.uniform(0.1, 0.55)
        d.line([512, y, ex, ey], fill=(88, 76, 62, 255), width=4)
        for q in range(30):
            u = rng.uniform(0.2, 1.05)
            px, py = 512 + (ex - 512) * u, y + (ey - y) * u
            l = rng.uniform(35, 105)
            a = math.pi / 2 - s * rng.uniform(-0.15, 0.75)
            d.line([px, py, px + math.cos(a) * l, py + math.sin(a) * l], fill=shade((82, 96, 66), rng.uniform(0.55, 1.25)), width=4)
    return down(im)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save(frond(), "frond.png")
    save(pine(), "pine.png")
    clouds()
    print("ok")
