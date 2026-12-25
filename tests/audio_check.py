"""Objective checks on rendered audio: clipping, DC, loop seams, balance, spectrum."""
import sys, glob, os, wave
import numpy as np
d = sys.argv[1] if len(sys.argv) > 1 else "/tmp/audio_check"
fails = 0
def load(p):
    w = wave.open(p); x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, w.getnchannels()) / 32768.0
    return x, w.getframerate()
def bands(m, sr):
    s = np.abs(np.fft.rfft(m * np.hanning(len(m)))) ** 2; f = np.fft.rfftfreq(len(m), 1 / sr); t = s.sum() + 1e-20
    e = [0, 60, 250, 1000, 4000, 10000, 23000]
    return [100 * s[(f >= a) & (f < b)].sum() / t for a, b in zip(e, e[1:])], (f * s).sum() / t
def lufsish(x, sr):
    # RMS over 400 ms blocks after a gentle 100 Hz high pass, louder half only.
    m = x.mean(1); S = np.fft.rfft(m); f = np.fft.rfftfreq(len(m), 1 / sr); m = np.fft.irfft(S * (f**2 / (f**2 + 100**2)), len(m))
    n = int(.4 * sr); r = np.array([np.sqrt((m[i:i + n] ** 2).mean()) for i in range(0, len(m) - n, n)]); r = np.sort(r)[len(r) // 2:]
    return 20 * np.log10(np.sqrt((r ** 2).mean()) + 1e-9)
def check(ok, msg):
    global fails
    if not ok: fails += 1; print("   FAIL", msg)
loud = {}
for p in sorted(glob.glob(d + "/*.wav")):
    x, sr = load(p); n = os.path.basename(p)[:-4]; m = x.mean(1); b, c = bands(m, sr)
    pk = np.abs(x).max(); dc = np.abs(x.mean(0)).max(); step = np.abs(np.diff(x, axis=0))
    print(f"{n:16s} {len(x)/sr:6.1f}s peak {pk:.2f} rms {np.sqrt((x**2).mean()):.3f} dc {dc:.4f} centroid {c:6.0f} Hz  bands% " + " ".join(f"{v:4.0f}" for v in b))
    check(pk < 0.985, "clipping"); check(dc < 0.005, "dc")
    if n.startswith("loop"):
        seam = np.abs(x[0] - x[-1]).max(); lim = np.quantile(step, 0.9999)
        # Second difference catches a slope break as well.
        y = np.concatenate([x[-3:], x[:3]]); s2 = np.abs(np.diff(y, 2, axis=0)).max(); l2 = np.quantile(np.abs(np.diff(x, 2, axis=0)), 0.9999)
        print(f"   seam {seam:.4f} (p99.99 step {lim:.4f})  curve {s2:.4f} ({l2:.4f})"); check(seam <= lim and s2 <= l2, "seam")
    if n.startswith("radio"):
        loud[n] = lufsish(x, sr)
        j = step.max(); print(f"   loudness {loud[n]:.1f} dB  max step {j:.3f}  stereo corr {np.corrcoef(x[:,0], x[:,1])[0,1]:.2f}")
        q = [np.sqrt((x[i:i + sr] ** 2).mean()) for i in range(0, len(x) - sr, sr)]
        check(min(q[2:]) > 0.005, "silent second"); check(c < 4500, "too bright")
if loud:
    s = max(loud.values()) - min(loud.values()); print(f"station spread {s:.1f} dB"); check(s < 2.0, "stations unbalanced")
print("AUDIO", "OK" if not fails else f"{fails} FAILED"); sys.exit(fails > 0)
