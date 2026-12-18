# Instruments for the Solar Kart soundtrack and stings. Each returns a mono or stereo buffer.
import numpy as np
from dsp import *

# ------------------------------------------------------------------ drums
def kick(punch=1.0, dur=0.42, f0=165.0, f1=47.0, click=0.5):
    n = secs(dur); t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.035)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (dur * 0.42))
    cl = hp(noise(n), 2500) * np.exp(-t / 0.004) * 0.35 * click
    k = sat(body * punch + cl, 1.6)
    return k * adsr(n, 0.0005, 0.01, 1, 0.03)

def snare(dur=0.32, tone=195.0, bright=1.0):
    n = secs(dur); t = np.arange(n) / SR
    body = (np.sin(2 * np.pi * tone * t) + 0.5 * np.sin(2 * np.pi * tone * 1.62 * t)) * np.exp(-t / 0.05)
    nz = bp(noise(n), 3200 * bright, 0.8) * np.exp(-t / 0.11) * 1.4
    nz += hp(noise(n), 6000) * np.exp(-t / 0.05) * 0.5
    return sat(body * 0.7 + nz, 1.3)

def clap(dur=0.35):
    n = secs(dur); t = np.arange(n) / SR; x = np.zeros(n)
    nz = bp(noise(n), 1300, 1.2)
    for k, off in enumerate([0, 0.009, 0.019, 0.028]):
        s = secs(off); e = np.zeros(n); e[s:] = np.exp(-(t[:n - s]) / (0.008 if k < 3 else 0.14))
        x += nz * e
    return x * 1.6

def hat(open_=False, dur=None):
    dur = dur or (0.32 if open_ else 0.06); n = secs(dur); t = np.arange(n) / SR
    # metallic: 6 inharmonic squares + noise
    ratios = [2, 3, 4.16, 5.43, 6.79, 8.21]; m = np.zeros(n)
    for r in ratios: m += np.sign(np.sin(2 * np.pi * 40 * r * 1.0 * t * 7.3))
    x = hp(m * 0.15 + noise(n), 7500)
    return x * np.exp(-t / (dur * (0.32 if open_ else 0.28))) * 0.5

def shaker(dur=0.09):
    n = secs(dur); t = np.arange(n) / SR
    env = np.clip(t / 0.018, 0, 1) * np.exp(-np.maximum(t - 0.018, 0) / 0.03)
    return bp(noise(n), 7200, 0.9) * env * 0.6

def crash(dur=2.6, bright=1.0):
    n = secs(dur); t = np.arange(n) / SR
    ratios = [1, 1.41, 1.83, 2.37, 2.91, 3.59, 4.23, 5.11]; m = np.zeros(n)
    for r in ratios: m += np.sign(np.sin(2 * np.pi * 310 * r * t + r))
    x = hp(noise(n) * 0.8 + m * 0.08, 3800 * bright) + hp(noise(n), 9000) * 0.4
    x = x * (np.exp(-t / (dur * 0.33)) * 0.85 + np.exp(-t / 0.05) * 0.4)
    return width(np.stack([x, np.roll(x, 37)], axis=1), 1.3) * 0.45

def tom(freq=110.0, dur=0.4):
    n = secs(dur); t = np.arange(n) / SR
    f = freq * (1 + 0.6 * np.exp(-t / 0.03))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.16) + bp(noise(n), freq * 3, 1) * np.exp(-t / 0.03) * 0.3

def rim(dur=0.08):
    n = secs(dur); t = np.arange(n) / SR
    return (bp(noise(n), 1800, 3) * 1.5 + np.sin(2 * np.pi * 820 * t) * 0.6) * np.exp(-t / 0.018)

def timpani(freq=65.0, dur=2.0):
    n = secs(dur); t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * freq * r * t) * np.exp(-t / (0.9 / r)) * a for r, a in [(1, 1), (1.5, .5), (1.98, .35), (2.44, .2)])
    return sat(x + lp(noise(n), 400) * np.exp(-t / 0.06) * 0.6, 1.2)

# ------------------------------------------------------------------ tonal
def supersaw(midis, dur, voices=7, detune=0.18, cutoff=3200.0, a=0.02, r=0.3, q=0.8, spread=1.0, cut_env=None):
    n = secs(dur + r); L = np.zeros(n); R = np.zeros(n)
    for m in np.atleast_1d(midis):
        for v in range(voices):
            off = (v - (voices - 1) / 2) / ((voices - 1) / 2) * detune
            f = const(mtof(m + off), n)
            s = saw(f, phase0=rng.random())
            p = (v / (voices - 1) - 0.5) * 2 * spread
            L += s * np.cos((p + 1) * np.pi / 4); R += s * np.sin((p + 1) * np.pi / 4)
    env = adsr(n, a, 0.2, 0.8, r, hold=dur)
    c = cutoff if cut_env is None else cut_env(n)
    L = lp(L, c, q) * env; R = lp(R, c, q) * env
    return np.stack([L, R], axis=1) / (voices * len(np.atleast_1d(midis))) * 2.2

def pluck(m, dur, cut=5200.0, decay=0.18, detune=0.06, r=0.08, bright=1.0):
    n = secs(dur + r); t = np.arange(n) / SR
    f = mtof(m)
    x = saw(const(f * 2 ** (detune / 12), n)) + saw(const(f * 2 ** (-detune / 12), n)) + 0.5 * square(const(f / 2, n), 0.5)
    c = 300 + cut * bright * np.exp(-t / decay)
    x = lp(x, c, 1.2) * adsr(n, 0.002, decay * 1.5, 0.25, r, hold=dur)
    return x * 0.45

def bass(m, dur, cut=900.0, env_amt=1400.0, decay=0.12, sub=0.9, r=0.04, drive=1.6):
    n = secs(dur + r); t = np.arange(n) / SR; f = mtof(m)
    x = saw(const(f, n)) * 0.7 + square(const(f * 1.003, n), 0.5) * 0.25
    x = lp(x, cut + env_amt * np.exp(-t / decay), 1.4)
    x = sat(x * drive, 1.2) + np.sin(2 * np.pi * f * t) * sub
    return x * adsr(n, 0.003, 0.05, 0.9, r, hold=dur) * 0.55

def lead(m, dur, vib=0.18, cut=4800.0, glide_from=None, r=0.12, square_mix=0.35):
    n = secs(dur + r); t = np.arange(n) / SR; f = np.full(n, mtof(m))
    if glide_from is not None:
        g = np.exp(-t / 0.035); f = mtof(m) * (2 ** ((glide_from - m) / 12)) ** g
    vibe = 1 + (2 ** (vib * np.sin(2 * np.pi * 5.6 * t) / 12) - 1) * np.clip((t - 0.18) / 0.25, 0, 1)
    f = f * vibe
    x = saw(f) * (1 - square_mix) + square(f * 1.002, 0.45) * square_mix + saw(f * 2 ** (0.08 / 12)) * 0.4
    x = lp(x, cut * (0.7 + 0.5 * np.exp(-t / 0.15)), 1.0)
    return x * adsr(n, 0.008, 0.15, 0.75, r, hold=dur) * 0.42

def steel(m, dur, r=0.35):
    """steel pan: FM body + inharmonic shimmer"""
    n = secs(dur + r); t = np.arange(n) / SR; f = mtof(m)
    idx = 2.2 * np.exp(-t / 0.08) + 0.35
    mod = np.sin(2 * np.pi * f * 1.0 * t) * idx
    x = np.sin(2 * np.pi * f * t + mod)
    x += 0.35 * np.sin(2 * np.pi * f * 2.0 * t + mod * 0.5) * np.exp(-t / 0.25)
    x += 0.18 * np.sin(2 * np.pi * f * 3.02 * t) * np.exp(-t / 0.12)
    env = np.clip(t / 0.003, 0, 1) * np.exp(-t / 0.55)
    env *= np.clip((dur + r - t) / r, 0, 1)
    return x * env * 0.5

def marimba(m, dur, r=0.2):
    n = secs(dur + r); t = np.arange(n) / SR; f = mtof(m)
    x = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 3.99 * t) * np.exp(-t / 0.05) + 0.1 * np.sin(2 * np.pi * f * 9.9 * t) * np.exp(-t / 0.02)
    return x * np.clip(t / 0.002, 0, 1) * np.exp(-t / 0.35) * 0.5

def ep(midis, dur, r=0.4):
    """soft electric piano (rhodes-ish FM)"""
    n = secs(dur + r); t = np.arange(n) / SR; out = np.zeros(n)
    for m in np.atleast_1d(midis):
        f = mtof(m)
        mod = np.sin(2 * np.pi * f * 14.0 * t) * 0.6 * np.exp(-t / 0.05) + np.sin(2 * np.pi * f * t) * 1.2 * np.exp(-t / 0.6)
        out += np.sin(2 * np.pi * f * t + mod) * np.exp(-t / 1.6)
    trem = 1 + 0.12 * np.sin(2 * np.pi * 4.5 * t)
    return pan(out * adsr(n, 0.003, 0.3, 0.8, r, hold=dur) * 0.25, 0) * np.stack([trem, 2 - trem], axis=1)

def brass(midis, dur, r=0.25, bright=1.0):
    n = secs(dur + r); t = np.arange(n) / SR; out = np.zeros((n, 2))
    for i, m in enumerate(np.atleast_1d(midis)):
        f = mtof(m) * (1 + 0.004 * np.sin(2 * np.pi * 5 * t) * np.clip(t / 0.3, 0, 1))
        x = saw(f) + saw(f * 1.004) * 0.8 + saw(f * 0.996) * 0.8
        x = lp(x, (900 + 3500 * bright * (1 - np.exp(-t / 0.05))) * (0.75 + 0.25 * np.exp(-t / 0.4)), 1.1)
        out += pan(x, (i / max(len(np.atleast_1d(midis)) - 1, 1) - 0.5) * 0.7)
    return out * adsr(n, 0.02, 0.2, 0.75, r, hold=dur)[:, None] * 0.22

# ------------------------------------------------------------------ fx
def riser(dur, f0=300, f1=6000, tone=True):
    n = secs(dur); t = np.arange(n) / SR; k = (t / dur)
    c = f0 * (f1 / f0) ** (k ** 1.5)
    x = bp(noise(n), c, 2.0) * (k ** 1.4)
    if tone: x += sine(110 * 2 ** (k * 3)) * 0.15 * k ** 2
    return width(np.stack([x, np.roll(x, 211)], axis=1), 1.2) * 0.6

def downlifter(dur=1.2, f0=7000, f1=200):
    n = secs(dur); t = np.arange(n) / SR; k = t / dur
    c = f0 * (f1 / f0) ** k
    x = bp(noise(n), c, 1.5) * (1 - k) ** 1.5
    return st(x) * 0.6

def impact(dur=2.5):
    n = secs(dur); t = np.arange(n) / SR
    boom = np.sin(2 * np.pi * np.cumsum(38 + 80 * np.exp(-t / 0.05)) / SR) * np.exp(-t / 0.7)
    return st(sat(boom, 1.5)) * 0.8 + crash(dur)[:n] * 0.7

def place(buf, x, t, gain=1.0, p=0.0):
    """mix x into buf at time t (seconds)"""
    s = secs(t)
    if s >= len(buf): return
    x = st(x) if buf.ndim == 2 else x
    if buf.ndim == 2 and x.ndim == 2 and p != 0.0:
        a = (p + 1) * np.pi / 4; x = x * np.array([np.cos(a), np.sin(a)]) * np.sqrt(2)
    e = min(len(buf), s + len(x))
    buf[s:e] += x[:e - s] * gain
