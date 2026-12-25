"""Bakes tileable noise PNGs into a folder; bake_noise.gd turns them into .res textures with mipmaps."""
import sys, numpy as np
from PIL import Image
out = sys.argv[1]
rng = np.random.default_rng(7)

def spectral(n, beta, lo, hi=1e9):
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n))
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 1e-6) ** (-beta / 2), 0)
    return np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * amp))

def equalise(a):  # uniform distribution, so a threshold t covers a fraction t of the area
    r = np.empty(a.size); r[np.argsort(a, axis=None)] = np.linspace(0, 1, a.size)
    return r.reshape(a.shape)

def cracks(n, cells, warp):
    p = rng.random((cells, 2)) * n
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x = x + spectral_norm(n, 2.6, 4) * warp; y = y + spectral_norm(n, 2.6, 4) * warp
    f1 = np.full((n, n), 1e9, np.float32); f2 = f1.copy()
    for px, py in p:
        dx = (x - px + n / 2) % n - n / 2; dy = (y - py + n / 2) % n - n / 2
        d = np.sqrt(dx * dx + dy * dy)
        f2 = np.where(d < f1, f1, np.minimum(f2, d)); f1 = np.minimum(f1, d)
    return np.clip(1 - (f2 - f1) / 3.5, 0, 1)

def spectral_norm(n, beta, lo):
    a = spectral(n, beta, lo); return (a / a.std()).astype(np.float32)

def normals(h, k):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    l = np.sqrt(dx * dx + dy * dy + 1)
    return -dx / l * .5 + .5, -dy / l * .5 + .5

def save(name, *ch):
    Image.fromarray((np.clip(np.dstack(ch), 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(f"{out}/{name}.png")

save("noise", equalise(spectral(1024, 3.0, 1)), equalise(spectral(1024, 2.4, 10)),
     cracks(1024, 90, 14), equalise(spectral(1024, 0.6, 40)))
# Asphalt: stones in binder.
h = equalise(spectral(512, 0.4, 40, 130)); h = np.clip((h - .35) * 1.8, 0, 1) ** .6
nx, ny = normals(h, 0.9)
save("asphalt", nx, ny, h, equalise(spectral(512, 1.2, 4)))
# Wind sea: directional spectrum with sharpened crests.
n = 512; fx, fy = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n); f = np.hypot(fx, fy)
d = 0.25 + (np.maximum(fx, 0) / np.maximum(f, 1e-6)) ** 2
w = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * np.where(f >= 3, np.maximum(f, 1e-6) ** -1.7, 0) * d))
w = np.exp(w / w.std() * .35); w = (w - w.min()) / (w.max() - w.min())
nx, ny = normals(w, 14.0)
save("waves", nx, ny, w, equalise(spectral(512, 1.6, 6)))
