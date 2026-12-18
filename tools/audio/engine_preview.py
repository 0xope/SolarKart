# Simulates ArcadeAudio's engine mix (gearbox, RPM layers, decel, shift pops) -> a listenable preview.
import numpy as np, soundfile as sf, sys
from dsp import *
D = '/home/claude/work/Game/Assets/audio/sfx/'
def ld(n):
    x, _ = sf.read(D + n + '.wav'); return x if x.ndim == 1 else x.mean(1)
names = sys.argv[1].split(',') if len(sys.argv) > 1 else ['engine_low', 'engine_lowmid', 'engine_mid', 'engine_highmid', 'engine_high']
periods = [int(p) for p in sys.argv[2].split(',')] if len(sys.argv) > 2 else [1764, 1102, 760, 551, 420]
layers = [ld(n) for n in names]; decel = ld('engine_decel'); shift = ld('shift')
base = [SR / p for p in periods]; DEC = SR / 1103
GEARS = [0.2, 0.38, 0.57, 0.78, 10]
blk = 441; T = 14.0; nb = int(T * SR / blk)
# script: idle 1.5 s, full throttle 8 s (speed rises), lift 2.5 s, brief blip, cruise
speed = 0.0; thr_s = 0.0; rpm = 0.2; gear = 0; dip = 0.0
phases = [0.0] * len(layers); dph = 0.0
out = np.zeros(nb * blk); events = []
f_lo, f_hi = float(sys.argv[3]) if len(sys.argv) > 3 else 25.0, float(sys.argv[4]) if len(sys.argv) > 4 else 104.0
for b in range(nb):
    t = b * blk / SR; dt = blk / SR
    thr = 0.0 if t < 1.5 else (1.0 if t < 9.5 else (0.0 if t < 12.0 else 0.7))
    if t < 1.5: thr = 0.35 if 0.6 < t < 1.0 else 0.0      # rev on the grid
    acc = 0.11 * thr * (1.1 - speed) if t >= 1.5 else 0.0
    speed = max(0.0, min(1.05, speed + acc * dt * 1.6 - (0.05 * dt if thr < 0.1 else 0)))
    thr_s += np.clip(thr - thr_s, -6 * dt, 6 * dt); dip = max(0.0, dip - dt)
    r = speed
    if r > GEARS[gear] and gear < 4: gear += 1; dip = 0.12; events.append(b * blk)
    elif gear > 0 and r < GEARS[gear - 1] - 0.04: gear -= 1
    lo = 0 if gear == 0 else GEARS[gear - 1]; hi = min(GEARS[gear], 1.25)
    ig = np.clip((r - lo) / max(hi - lo, 0.01), 0, 1.15); target = 0.32 + 0.68 * ig
    if r < 0.04: target = 0.2 + 0.45 * thr_s
    rpm += np.clip(target - rpm, -2.0 * dt, 3.5 * dt)
    f = f_lo + (f_hi - f_lo) * rpm
    load = 0.5 + 0.5 * thr_s; dipg = 1 - 0.5 * dip / 0.12
    mix = np.zeros(blk)
    for i, L in enumerate(layers):
        c = base[i]; w = 1.0
        if f < c and i > 0: w = np.clip((f - base[i - 1]) / (c - base[i - 1]), 0, 1)
        elif f > c and i < len(base) - 1: w = np.clip((base[i + 1] - f) / (base[i + 1] - c), 0, 1)
        w = np.sqrt(w) * load * dipg
        if w < 1e-3: phases[i] = (phases[i] + blk * min(max(f / c, 0.5), 2.2)) % len(L); continue
        rate = min(max(f / c, 0.5), 2.2); idx = (phases[i] + np.arange(blk) * rate) % len(L)
        i0 = idx.astype(int); fr = idx - i0
        mix += (L[i0] * (1 - fr) + L[(i0 + 1) % len(L)] * fr) * w
        phases[i] = (phases[i] + blk * rate) % len(L)
    wd = (1 - thr_s) * min(1, r * 2) * 0.9
    rate = min(max(f / DEC, 0.5), 2.2); idx = (dph + np.arange(blk) * rate) % len(decel); i0 = idx.astype(int)
    mix += decel[i0] * wd; dph = (dph + blk * rate) % len(decel)
    out[b * blk:(b + 1) * blk] = mix * db(-3)
for e in events:
    s = shift * db(-5); out[e:e + len(s)] += s[:len(out) - e]
out = fade(out, 0.05, 0.4)
sf.write('/tmp/engine_preview.wav', np.stack([out, out], 1) * 0.9, SR)
print('peak %.1f dB  LUFS %.1f  shifts %d' % (20 * np.log10(np.abs(out).max()), lufs(out), len(events)))
