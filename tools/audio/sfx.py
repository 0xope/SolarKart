# Solar Kart sound effects: engine, tyres, boost, pickups, impacts, UI, horns, ambience.
import sys
import numpy as np
from dsp import *
from instruments import *

OUT = '/home/claude/work/Game/Assets/audio/'
g = np.random.default_rng(11)

# loudness per sound (LUFS): one consistent mix, the game only sets bus levels
TARGET = {
    'ui_hover': -27, 'ui_tick': -28, 'ui_click': -21, 'ui_back': -22, 'ui_error': -21, 'ui_toast': -21,
    'ui_purchase': -18, 'ui_whoosh': -24,
    'coin': -17, 'nitro_cell': -16, 'nitro_boost': -14, 'impact_light': -16, 'impact_heavy': -14,
    'countdown_beep': -15, 'countdown_go': -13, 'oob_warning': -17, 'teleport_whoosh': -17, 'teleport_drop': -17,
    'siren': -18, 'lap': -16, 'position_up': -19, 'position_down': -21, 'finish_line': -13, 'shift': -22, 'blowoff': -21,
    'medal_dev': -15, 'medal_gold': -15, 'medal_silver': -15.5, 'medal_bronze': -16, 'record': -15,
    'boost_loop': -17, 'wind_loop': -19, 'skid_loop': -17,
}
def save(name, x, peak=-1.0, loop=False, folder='sfx', lufs_target=None, ogg=False):
    x = biquad(np.asarray(x, float), 'hp', 20.0) if not loop else circ_filter(np.asarray(x, float), lambda v: biquad(v, 'hp', 20.0))
    if lufs_target is None:
        lufs_target = TARGET.get(name, -16.0 if folder == 'horns' else None)
    if lufs_target is not None: x = to_lufs(x, lufs_target)
    if np.abs(x).max() > db(peak) or lufs_target is None: x = peak_norm(x, peak) if lufs_target is None else limit(x, peak)
    if not loop:
        x = fade(x, 0.0, min(0.02, len(x) / SR / 4))
    path = OUT + folder + '/' + name + ('.ogg' if ogg else '.wav')
    if ogg: write_ogg(path, x, 5)
    else: write_wav(path, x, (0, len(x)) if loop else None)
    print('%-22s %5.2fs  peak %5.1f dB  %s' % (name, len(x) / SR, 20 * np.log10(np.abs(x).max() + 1e-9), 'LOOP' if loop else ''))

def periodic_noise(n, fn=None):
    x = g.standard_normal(n)
    return circ_filter(x, fn) if fn else x

# ================================================================== ENGINE
ENGINE_PERIODS = [1470, 802, 518]   # 30.0, 55.0, 85.1 Hz firing rate at 44.1 kHz
def engine_layer(period, cycles, bright, body, rasp, seed):
    rg = np.random.default_rng(seed)
    n = period * cycles
    # firing impulses with small cycle-to-cycle variation (periodic over the loop)
    imp = np.zeros(n)
    for c in range(cycles):
        at = c * period + int(rg.normal(0, period * 0.012)) % period
        imp[at % n] += 1.0 + rg.normal(0, 0.12)
    # exhaust resonances excited by each firing (circular convolution keeps the loop seamless)
    L = min(period, 2048); t = np.arange(L) / SR
    forms = [(140 * body, 0.014, 1.0), (330, 0.009, 0.8 * bright), (760, 0.006, 0.55 * bright), (1650, 0.0035, 0.35 * bright), (3100, 0.002, 0.18 * bright)]
    ir = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, d, a in forms)
    ir *= np.clip(t / 0.0006, 0, 1)
    pulses = np.real(np.fft.ifft(np.fft.fft(imp) * np.fft.fft(np.concatenate([ir, np.zeros(n - L)]))))
    # tone: harmonic series of the firing rate (whole cycles -> seamless)
    ph = np.arange(n) / period
    tone = sum(np.sin(2 * np.pi * k * ph + k * 1.3) / k ** 0.9 for k in range(1, 9)) * 0.35
    tone += 0.25 * np.sin(np.pi * ph)        # half-order lump: the 4-stroke "chug"
    # exhaust breath: noise gated by each firing
    fire_env = (0.5 + 0.5 * np.cos(2 * np.pi * ph)) ** 6
    breath = periodic_noise(n, lambda v: bp(v, 900 * bright, 0.7)) * fire_env * rasp
    hiss = periodic_noise(n, lambda v: hp(v, 3500)) * (0.25 + 0.75 * fire_env) * rasp * 0.15 * bright
    x = pulses * 1.0 + tone * 0.55 + breath * 0.9 + hiss
    x = sat(x * 1.6, 1.4)
    x = circ_filter(x, lambda v: eq(v, ('hp', 22, 0, .7), ('peak', 200 * body, 2.0, 1.0), ('peak', 2500, -2, 1.0), ('lp', 9000, 0, .7)))
    return x

def engine_set():
    specs = [(0.75, 1.2, 0.6, 1), (1.0, 1.0, 0.75, 2), (1.25, 0.9, 0.9, 3)]
    layers = []
    for (bright, body, rasp, seed), period, cycles in zip(specs, ENGINE_PERIODS, [30, 55, 85]):
        layers.append(circ_filter(engine_layer(period, cycles, bright, body, rasp, seed), lambda v: biquad(v, 'hp', 20.0)))
    # equal loudness across layers
    ref = lufs(layers[1])
    for i, (x, name) in enumerate(zip(layers, ['engine_low', 'engine_mid', 'engine_high'])):
        x = to_lufs(x, -15.0); x = x / max(1.0, np.abs(x).max() / db(-1))
        q = np.convolve(np.abs(x), np.ones(64), 'same'); x = np.roll(x, -int(np.argmin(q)))
        write_wav(OUT + 'sfx/' + name + '.wav', x, (0, len(x)))
        print('%-22s %5.2fs  period %d  LOOP' % (name, len(x) / SR, ENGINE_PERIODS[i]))
    # off-throttle: softer, darker, with exhaust crackle (periodic random pops)
    period, cycles = 1103, 48
    x = engine_layer(period, cycles, 0.55, 1.1, 0.35, 9) * 0.6
    n = len(x); pops = np.zeros(n)
    for _ in range(14):
        at = g.integers(0, n); L = secs(0.03); tt = np.arange(L) / SR
        pop = (g.standard_normal(L) * 0.7 + np.sin(2 * np.pi * 180 * tt)) * np.exp(-tt / 0.006) * g.uniform(0.6, 1.4)
        idx = (at + np.arange(L)) % n; pops[idx] += pop
    x = x + bp(pops, 1100, 0.6) * 1.2
    x = circ_filter(x, lambda v: biquad(v, 'hp', 20.0)); x = to_lufs(x, -19.0); x = x / max(1.0, np.abs(x).max() / db(-1))
    write_wav(OUT + 'sfx/engine_decel.wav', x, (0, len(x))); print('engine_decel           period 1103 LOOP')

# ================================================================== LOOPS
def boost_loop():
    n = secs(2.0)
    roar = periodic_noise(n, lambda v: lp(v, 1400, 0.9)) * 1.2
    rumble = periodic_noise(n, lambda v: lp(v, 160, 1.2)) * 1.6
    hiss = periodic_noise(n, lambda v: bp(v, 5200, 0.8)) * 0.35
    flutter = 1 + 0.12 * np.sin(2 * np.pi * 13 * np.arange(n) / SR)   # 26 whole cycles in 2 s
    x = sat((roar + rumble + hiss) * flutter * 0.7, 1.5)
    xs = np.stack([x, np.roll(x, secs(0.37))], 1)
    save('boost_loop', xs, -1.0, loop=True)

def wind_loop():
    n = secs(4.0); t = np.arange(n) / SR
    sweep = 900 + 500 * np.sin(2 * np.pi * 0.5 * t) + 250 * np.sin(2 * np.pi * 1.25 * t)
    out = []
    for ch in range(2):
        w = g.standard_normal(n)
        w = circ_filter(w, lambda v: bp(v, np.tile(sweep, 3) * (1.0 + 0.08 * ch), 0.9))
        w += circ_filter(g.standard_normal(n), lambda v: lp(v, 300)) * 0.8
        out.append(w)
    save('wind_loop', np.stack(out, 1), -1.0, loop=True)

def skid_loop():
    n = secs(2.0); t = np.arange(n) / SR
    # squeal: narrowband noise around a wobbling pitch + harmonic
    f = 980 + 60 * np.sin(2 * np.pi * 3 * t) + 25 * np.sin(2 * np.pi * 11 * t)
    s1 = circ_filter(g.standard_normal(n), lambda v: bp(v, np.tile(f, 3), 18.0)) * 3.0
    s2 = circ_filter(g.standard_normal(n), lambda v: bp(v, np.tile(f * 2.03, 3), 14.0)) * 1.4
    scrub = circ_filter(g.standard_normal(n), lambda v: bp(v, 2600, 0.7)) * 0.35
    rumble = circ_filter(g.standard_normal(n), lambda v: lp(v, 220)) * 0.4
    x = sat(s1 + s2 + scrub + rumble, 1.3)
    save('skid_loop', np.stack([x, np.roll(x, secs(0.21))], 1), -1.0, loop=True)

# ================================================================== RACE ONE-SHOTS
def nitro_boost():
    d = 1.1; n = secs(d); t = np.arange(n) / SR; k = t / d
    thump = np.sin(2 * np.pi * np.cumsum(48 + 70 * np.exp(-t / 0.04)) / SR) * np.exp(-t / 0.18)
    ignite = bp(noise(n), 1800, 0.6) * np.exp(-t / 0.05) * 1.5
    whoosh = bp(noise(n), 400 * 12 ** (k ** 0.6), 1.4) * np.sin(np.pi * np.clip(k * 1.1, 0, 1)) * 1.4
    tone = sine(220 * 3 ** k) * 0.18 * np.sin(np.pi * np.clip(k, 0, 1))
    x = st(sat(thump * 1.2 + ignite, 1.4)) + width(st(whoosh + tone), 1) * 0.9
    x = width(np.stack([x[:, 0], np.roll(x[:, 1], secs(0.008))], 1), 1.3)
    save('nitro_boost', reverb(x, 0.15, 0.9))

def coin():
    # bright two-note chime, SGA coin
    x = np.zeros((secs(0.7), 2))
    for i, (m, at) in enumerate([(88, 0.0), (95, 0.07)]):
        n = secs(0.6); t = np.arange(n) / SR; f = mtof(m)
        s = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t / 0.05) + 0.2 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t / 0.02))
        s *= np.clip(t / 0.001, 0, 1) * np.exp(-t / (0.12 if i == 0 else 0.25))
        place(x, pan(s, -0.2 if i == 0 else 0.25), at, 0.8)
    save('coin', reverb(x, 0.2, 1.0, bright=9000))

def nitro_cell():
    x = np.zeros((secs(0.9), 2))
    for i, m in enumerate([76, 81, 88]):
        place(x, pluck(m, 0.12, cut=7000, decay=0.06, bright=1.3), i * 0.05, 0.7, p=(i - 1) * 0.4)
    n = secs(0.6); t = np.arange(n) / SR
    zap = sine(600 * 6 ** (t / 0.6)) * np.exp(-t / 0.12) * 0.25
    place(x, st(zap), 0.0, 1.0)
    place(x, st(bp(noise(n), 6000, 1) * np.exp(-t / 0.08) * 0.3), 0.0)
    save('nitro_cell', reverb(x, 0.22, 1.2, bright=9000))

def impact(heavy):
    d = 0.6 if heavy else 0.3; n = secs(d); t = np.arange(n) / SR
    body = np.sin(2 * np.pi * np.cumsum((60 if heavy else 95) + 120 * np.exp(-t / 0.02)) / SR) * np.exp(-t / (0.12 if heavy else 0.06))
    crunch = bp(noise(n), 1400 if heavy else 2200, 0.7) * np.exp(-t / (0.05 if heavy else 0.025)) * 1.3
    rattle = np.zeros(n)
    for _ in range(9 if heavy else 4):
        at = secs(g.uniform(0.01, d * 0.6)); L = min(secs(0.02), n - at); tt = np.arange(L) / SR
        rattle[at:at + L] += bp(noise(L), g.uniform(2500, 5000), 3) * np.exp(-tt / 0.004) * g.uniform(0.2, 0.6)
    plastic = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / 0.03) for f in (430, 1130, 1870)) * 0.25
    x = sat(body * 1.3 + crunch + rattle + plastic, 1.6)
    save('impact_heavy' if heavy else 'impact_light', reverb(width(np.stack([x, np.roll(x, 40)], 1), 1.2), 0.12, 0.6))

def countdown(go):
    if not go:
        n = secs(0.55); t = np.arange(n) / SR
        f = mtof(69)
        s = square(const(f, n), 0.5) * 0.4 + np.sin(2 * np.pi * f * t) * 0.6 + np.sin(2 * np.pi * f * 2 * t) * 0.2
        s = lp(s, 4000) * np.clip(t / 0.003, 0, 1) * np.exp(-t / 0.16)
        thump = np.sin(2 * np.pi * 70 * t) * np.exp(-t / 0.06) * 0.5
        save('countdown_beep', reverb(st(s + thump), 0.2, 1.2))
    else:
        n = secs(1.8); x = np.zeros((n, 2))
        place(x, brass([69, 76, 81, 85], 0.9, r=0.7, bright=1.4), 0, 1.0)
        place(x, supersaw([81, 85, 88], 0.9, cutoff=6000, a=0.002, r=0.7), 0, 0.45)
        place(x, kick(punch=1.2), 0, 0.8); place(x, crash(1.8), 0, 0.55)
        place(x, riser(0.5, 2000, 9000, tone=False)[::-1].copy(), 0, 0.3)
        save('countdown_go', reverb(x, 0.22, 1.6))

def oob_warning():
    n = secs(0.5); t = np.arange(n) / SR; x = np.zeros(n)
    for at in (0.0, 0.16):
        s = secs(at); L = secs(0.12); tt = np.arange(L) / SR
        x[s:s + L] += (square(const(mtof(81), L), 0.3) * 0.5 + np.sin(2 * np.pi * mtof(81) * tt) * 0.5) * np.exp(-tt / 0.06)
    save('oob_warning', reverb(st(lp(x, 5000)), 0.15, 0.8))

def teleport_whoosh():
    d = 0.6; n = secs(d); t = np.arange(n) / SR; k = t / d
    x = bp(noise(n), 300 * 15 ** k, 2.0) * np.sin(np.pi * k) * 1.6
    shim = sum(np.sin(2 * np.pi * f * (1 + k) * t) for f in (1200, 1800, 2700)) * 0.06 * k
    xs = np.stack([x * (1 - k * 0.6) + shim, x * (0.4 + k * 0.6) + shim], 1)
    save('teleport_whoosh', reverb(xs, 0.25, 1.4))

def teleport_drop():
    x = np.zeros((secs(1.0), 2))
    place(x, st(kick(punch=0.9, f0=120, f1=45)), 0, 0.8)
    for i, m in enumerate([81, 88, 93]):
        place(x, steel(m, 0.25), i * 0.035, 0.45, p=(i - 1) * 0.5)
    save('teleport_drop', reverb(x, 0.25, 1.4, bright=9000))

def siren():
    n = secs(1.2); t = np.arange(n) / SR
    f = 740 + 260 * (0.5 + 0.5 * np.sin(2 * np.pi * 1.6 * t - np.pi / 2))
    s = saw(f) * 0.5 + square(f, 0.5) * 0.3
    s = bp(s, 1400, 0.6) * np.clip(t / 0.03, 0, 1) * np.clip((1.2 - t) / 0.25, 0, 1)
    save('siren', reverb(st(s), 0.25, 1.6))

def jingle(notes, step, tail, name, bright=1.0):
    n = secs(step * len(notes) + tail + 0.6); x = np.zeros((n, 2))
    for i, m in enumerate(notes):
        last = i == len(notes) - 1
        d = tail if last else step * 1.4
        place(x, steel(m, d), i * step, 0.55, p=(i / max(len(notes) - 1, 1) - 0.5) * 0.6)
        place(x, pluck(m + 12, d * 0.5, cut=6000 * bright, decay=0.1), i * step, 0.18)
    last_t = step * (len(notes) - 1)
    place(x, ep([notes[-1] - 12, notes[-1] - 8, notes[-1] - 5], tail), last_t, 0.6)
    place(x, crash(tail + 0.5, 1.2), last_t, 0.18 * bright)
    save(name, reverb(x, 0.25, 2.0, bright=9000), ogg=True)

def lap_chime():
    x = np.zeros((secs(1.2), 2))
    for i, m in enumerate([79, 84]):
        place(x, steel(m, 0.4), i * 0.09, 0.6, p=(i - 0.5) * 0.4)
        place(x, pluck(m + 12, 0.15, cut=7000, decay=0.08), i * 0.09, 0.2)
    save('lap', reverb(x, 0.25, 1.4, bright=9000))

def position(up):
    x = np.zeros((secs(0.6), 2))
    ms = [76, 83] if up else [76, 71]
    for i, m in enumerate(ms):
        place(x, pluck(m, 0.1, cut=6000, decay=0.06, bright=1.2 if up else 0.7), i * 0.07, 0.6, p=(i - 0.5) * 0.3)
    save('position_up' if up else 'position_down', reverb(x, 0.18, 0.9))

def finish_line():
    n = secs(2.2); x = np.zeros((n, 2))
    k = np.arange(secs(0.6)) / secs(0.6)
    place(x, st(bp(noise(secs(0.6)), 500 * 10 ** k, 1.5) * np.sin(np.pi * k)), 0, 0.8)
    place(x, brass([72, 79, 84], 1.2, r=0.8, bright=1.3), 0.25, 0.9)
    place(x, crash(2.0), 0.25, 0.5); place(x, kick(), 0.25, 0.7)
    save('finish_line', reverb(x, 0.22, 1.8), ogg=True)

def shift_pop():
    n = secs(0.12); t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 120 * t) * np.exp(-t / 0.02) * 0.8 + bp(noise(n), 900, 0.8) * np.exp(-t / 0.012) * 0.8
    save('shift', st(sat(x, 1.5)), -3.0)

def blowoff():
    d = 0.55; n = secs(d); t = np.arange(n) / SR
    hiss = bp(noise(n), 3800 * (1 - 0.4 * t / d), 1.2) * np.exp(-t / 0.15) * np.clip(t / 0.008, 0, 1)
    flutter = 1 + 0.5 * (np.sin(2 * np.pi * 24 * t) > 0) * np.exp(-t / 0.2)
    x = hiss * flutter + sine(2200 * (1 - 0.5 * t / d)) * np.exp(-t / 0.1) * 0.12
    save('blowoff', reverb(np.stack([x, np.roll(x, 90)], 1), 0.15, 0.7), -2.0)

# ================================================================== UI
def ui():
    n = secs(0.09); t = np.arange(n) / SR
    hover = (np.sin(2 * np.pi * 2093 * t) * 0.6 + np.sin(2 * np.pi * 3136 * t) * 0.25) * np.exp(-t / 0.018) * np.clip(t / 0.001, 0, 1)
    save('ui_hover', reverb(st(hover), 0.12, 0.5, bright=10000), -6.0)
    x = np.zeros((secs(0.35), 2))
    place(x, pluck(84, 0.05, cut=8000, decay=0.03, bright=1.2), 0, 0.6)
    place(x, st(np.sin(2 * np.pi * 180 * np.arange(secs(0.06)) / SR) * np.exp(-np.arange(secs(0.06)) / SR / 0.012)), 0, 0.5)
    place(x, steel(91, 0.08), 0.015, 0.35)
    save('ui_click', reverb(x, 0.14, 0.6, bright=10000))
    x = np.zeros((secs(0.35), 2))
    place(x, pluck(79, 0.05, cut=5000, decay=0.03), 0, 0.6); place(x, pluck(72, 0.06, cut=4000, decay=0.04), 0.05, 0.5)
    save('ui_back', reverb(x, 0.14, 0.6))
    x = np.zeros((secs(0.5), 2))
    for i in range(2):
        L = secs(0.09); tt = np.arange(L) / SR
        place(x, st((square(const(mtof(52), L), 0.4) * 0.5 + np.sin(2 * np.pi * mtof(40) * tt)) * np.exp(-tt / 0.05)), i * 0.11, 0.6)
    save('ui_error', reverb(lp(x[:, 0], 2500)[:, None] * np.ones((1, 2)), 0.12, 0.5))
    x = np.zeros((secs(1.2), 2))
    for i, m in enumerate([72, 76, 79, 84]):
        place(x, steel(m, 0.3 if i < 3 else 0.8), i * 0.06, 0.55, p=(i / 3 - 0.5) * 0.6)
    n = secs(0.5); t = np.arange(n) / SR
    place(x, st(sum(np.sin(2 * np.pi * f * t) * np.exp(-t / 0.15) for f in (2637, 3520, 4186)) * 0.15), 0.18, 1.0)
    save('ui_purchase', reverb(x, 0.25, 1.4, bright=10000))
    x = np.zeros((secs(0.6), 2)); place(x, steel(88, 0.18), 0, 0.5, p=-0.2); place(x, steel(93, 0.3), 0.06, 0.45, p=0.2)
    save('ui_toast', reverb(x, 0.2, 1.0, bright=10000))
    d = 0.35; n = secs(d); t = np.arange(n) / SR; k = t / d
    sw = bp(noise(n), 900 * 6 ** k, 1.3) * np.sin(np.pi * k) * 0.9
    save('ui_whoosh', reverb(np.stack([sw * (1 - k * 0.5), sw * (0.5 + k * 0.5)], 1), 0.12, 0.6), -4.0)
    x = np.zeros((secs(0.25), 2)); place(x, pluck(88, 0.03, cut=9000, decay=0.02), 0, 0.5)
    save('ui_tick', x, -8.0)

# ================================================================== HORNS (cosmetics)
def horns():
    def honk(f, dur, timbre='square', vib=0.0, bendto=None):
        n = secs(dur); t = np.arange(n) / SR
        ff = np.full(n, f) if bendto is None else f * (bendto / f) ** (t / dur)
        ff = ff * (1 + vib * np.sin(2 * np.pi * 6 * t))
        x = (square(ff, 0.35) * 0.6 + saw(ff * 1.25) * 0.4) if timbre == 'square' else saw(ff) * 0.7 + square(ff * 1.5, 0.5) * 0.3
        return x * adsr(n, 0.008, 0.05, 0.9, 0.04)
    H = {}
    x = np.zeros(secs(0.75)); place(x, lp(honk(415, 0.16) + honk(523, 0.16), 3500), 0); place(x, lp(honk(415, 0.26) + honk(523, 0.26), 3500), 0.24); H['classic'] = x
    x = lp(honk(349, 0.9, 'saw') + honk(440, 0.9, 'saw') + honk(523, 0.9, 'saw'), 4500); H['air'] = sat(x * 1.5, 1.3)
    x = np.zeros(secs(0.6))
    for at in (0, 0.22):
        n = secs(0.17); t = np.arange(n) / SR
        q = bp(saw(np.full(n, 520) * (1 + 0.25 * np.exp(-t / 0.05))), 1200 + 1400 * np.exp(-t / 0.06), 3) * adsr(n, 0.005, 0.05, 0.8, 0.04)
        place(x, q, at)
    H['duck'] = x
    x = np.zeros(secs(1.1))
    for at, m, d in [(0, 67, .12), (.14, 67, .12), (.28, 72, .5)]: place(x, brass([m, m + 4, m + 7], d)[:, 0], at)
    H['fanfare'] = x
    n = secs(0.7); t = np.arange(n) / SR
    H['laser'] = sum(square(1800 * (0.25 + 0.75 * np.exp(-(t % 0.23) / 0.06)), 0.5) * (t < 0.65) for _ in [0]) * 0.4 * np.exp(-t / 0.5)
    x = np.zeros(secs(1.3))
    for at, m in [(0, 72), (.18, 76), (.36, 79), (.54, 84)]: place(x, brass([m, m - 12], .5 if m == 84 else .16)[:, 0], at)
    H['royal'] = x
    x = np.zeros(secs(1.2))
    for at in (0, 0.22):
        n = secs(0.9); t = np.arange(n) / SR
        place(x, sum(np.sin(2 * np.pi * f * t) * np.exp(-t / dcy) for f, dcy in [(2350, .5), (3560, .3), (5120, .15), (6890, .08)]) * np.clip(t / 0.001, 0, 1) * 0.4, at)
    H['bell'] = x
    n = secs(1.2); t = np.arange(n) / SR
    H['train'] = lp(sum(saw(np.full(n, f) * (1 + 0.003 * np.sin(2 * np.pi * 5 * t))) for f in (311, 370, 466)) * adsr(n, 0.06, 0.1, 0.9, 0.2), 2200) * 0.5
    x = np.zeros(secs(0.7))
    for at, f in [(0, 440), (0.12, 660), (0.24, 550)]:
        n = secs(0.1); t = np.arange(n) / SR
        place(x, square(np.full(n, f) * (1 + 0.5 * (np.sin(2 * np.pi * 40 * t) > 0)), 0.5) * adsr(n, 0.002, 0.02, 0.8, 0.02) * 0.4, at)
    H['robot'] = lp(x, 5000)
    x = np.zeros(secs(0.9))
    for at, f in [(0, 233), (0.3, 233)]:
        n = secs(0.28); t = np.arange(n) / SR
        place(x, bp(saw(np.full(n, f) * (1 + 0.6 * np.exp(-t / 0.04))), 900, 1.5) * adsr(n, 0.004, 0.05, 0.9, 0.05) * 2, at)
    H['clown'] = x
    for k, x in H.items():
        x = reverb(st(np.asarray(x, float)), 0.12, 0.7)
        save('horn_' + k, x, -1.0, folder='horns')

# ================================================================== AMBIENCE (per track, looping)
def amb(name, layers, dur=16.0):
    n = secs(dur); x = np.zeros((n, 2)); t = np.arange(n) / SR
    for kind, gain in layers:
        if kind == 'waves':        # slow surf swells (periods divide the loop)
            for ch in range(2):
                sw = (0.5 + 0.5 * np.sin(2 * np.pi * t / 8.0 + ch * 1.7)) ** 2 * (0.7 + 0.3 * np.sin(2 * np.pi * t / 4.0 + ch))
                w = circ_filter(g.standard_normal(n), lambda v: lp(v, 1200)) * sw + circ_filter(g.standard_normal(n), lambda v: bp(v, 3500, 0.5)) * sw ** 2 * 0.4
                x[:, ch] += w * gain
        elif kind == 'birds':
            for _ in range(int(dur * 0.9)):
                at = g.uniform(0, dur - 1); f0 = g.uniform(2600, 4200); L = secs(g.uniform(0.06, 0.16)); tt = np.arange(L) / SR
                chirp = np.sin(2 * np.pi * np.cumsum(f0 * (1 + 0.3 * np.sin(2 * np.pi * g.uniform(18, 35) * tt))) / SR) * np.sin(np.pi * tt / tt[-1])
                for r in range(g.integers(1, 4)):
                    place(x, pan(chirp * g.uniform(0.2, 0.5), g.uniform(-0.9, 0.9)), at + r * 0.12, gain)
        elif kind == 'wind':
            for ch in range(2):
                sw = 600 + 350 * np.sin(2 * np.pi * t / dur * 2 + ch) + 200 * np.sin(2 * np.pi * t / dur * 5)
                x[:, ch] += circ_filter(g.standard_normal(n), lambda v: bp(v, np.tile(sw, 3), 1.2)) * gain * (0.6 + 0.4 * np.sin(2 * np.pi * t / dur * 3 + ch))
        elif kind == 'city':
            for ch in range(2):
                x[:, ch] += circ_filter(g.standard_normal(n), lambda v: lp(v, 350)) * gain
                x[:, ch] += circ_filter(g.standard_normal(n), lambda v: bp(v, 1800, 0.6)) * gain * 0.15
            for _ in range(3):   # distant passing cars
                at = g.uniform(0, dur - 4); L = secs(3.5); tt = np.arange(L) / SR
                car = bp(g.standard_normal(L), 500, 0.8) * np.sin(np.pi * tt / 3.5) ** 3
                place(x, pan(car * 0.7, g.uniform(-0.8, 0.8)), at, gain)
        elif kind == 'rumble':
            for ch in range(2):
                x[:, ch] += circ_filter(g.standard_normal(n), lambda v: lp(v, 90, 1.5)) * gain * 2.5
        elif kind == 'crackle':
            for _ in range(int(dur * 6)):
                at = g.uniform(0, dur - 0.1); L = secs(0.02); tt = np.arange(L) / SR
                place(x, pan(g.standard_normal(L) * np.exp(-tt / 0.003) * g.uniform(0.1, 0.5), g.uniform(-1, 1)), at, gain)
        elif kind == 'crowd':
            for ch in range(2):
                v = sum(circ_filter(g.standard_normal(n), lambda v, f=f: bp(v, f, 2.5)) for f in (450, 900, 1600))
                x[:, ch] += v * gain * (0.8 + 0.2 * np.sin(2 * np.pi * t / dur * 4 + ch))
    # loop seam: crossfade the start into the end
    save('amb_' + name, x, -1.0, loop=True, folder='amb', lufs_target=-26.0, ogg=True)

def ambience():
    amb('tropical', [('waves', 1.0), ('birds', 0.5), ('wind', 0.15)])
    amb('canyon', [('wind', 1.0), ('birds', 0.15)])
    amb('downtown', [('city', 1.0), ('crowd', 0.08)])
    amb('frost', [('wind', 1.2)])
    amb('volcano', [('rumble', 1.0), ('crackle', 0.6), ('wind', 0.3)])

if __name__ == '__main__' and 'v2' not in sys.argv:
    what = sys.argv[1:] or ['engine', 'loops', 'race', 'ui', 'horns', 'amb']
    if 'engine' in what: engine_set()
    if 'loops' in what: boost_loop(); wind_loop(); skid_loop()
    if 'race' in what:
        nitro_boost(); coin(); nitro_cell(); impact(False); impact(True); countdown(False); countdown(True)
        oob_warning(); teleport_whoosh(); teleport_drop(); siren(); lap_chime(); position(True); position(False)
        finish_line(); shift_pop(); blowoff()
        jingle([72, 76, 79, 84, 88, 91], 0.09, 1.4, 'medal_dev', 1.3)
        jingle([72, 76, 79, 84, 88], 0.1, 1.2, 'medal_gold', 1.15)
        jingle([72, 76, 79, 84], 0.11, 1.0, 'medal_silver', 1.0)
        jingle([72, 76, 79], 0.12, 0.9, 'medal_bronze', 0.85)
        jingle([79, 83, 86, 91, 95], 0.065, 1.0, 'record', 1.4)
    if 'ui' in what: ui()
    if 'horns' in what: horns()
    if 'amb' in what: ambience()

# ================================================================== v2: ENGINE (5 layers) + PICKUPS
ENGINE5 = [(1764, 30, 'engine_low'), (1102, 48, 'engine_lowmid'), (760, 70, 'engine_mid'),
           (551, 96, 'engine_highmid'), (420, 126, 'engine_high')]   # 25 / 40 / 58 / 80 / 105 Hz firing

def exhaust_ir(L, fp, bright, rg):
    """Exhaust pipe answer to one firing: odd quarter-wave modes + muffler thump + combustion crack."""
    t = np.arange(L) / SR; ir = np.zeros(L)
    for k in range(1, 8):
        f = fp * (2 * k - 1) * (1 + rg.normal(0, 0.01))
        if f > 9000: break
        a = (1.0 / k ** 0.75) * (bright if k > 2 else 1.0)
        ir += a * np.sin(2 * np.pi * f * t + rg.uniform(0, 6.28)) * np.exp(-t / (0.014 / k ** 0.45))
    ir += 0.9 * np.sin(2 * np.pi * 92 * t) * np.exp(-t / 0.028)                       # muffler body
    crack = bp(rg.standard_normal(L), 2600, 0.7) * np.exp(-t / 0.0022) * 0.55 * bright # ignition crack
    return (ir + crack) * np.clip(t / 0.0004, 0, 1)

def engine_v2(period, cycles, idx, seed, off_load=False):
    rg = np.random.default_rng(seed); n = period * cycles
    load = 0.55 if off_load else 1.0
    bright = (0.75 + 0.14 * idx) * load
    # firing events: slight timing and strength variation per cycle (a real engine is never perfectly even)
    imp = np.zeros(n)
    for c in range(cycles):
        at = (c * period + int(round(rg.normal(0, period * 0.007)))) % n
        imp[at] += max(0.2, 1.0 + rg.normal(0, 0.11))
    L = min(n, 4096)
    ir = exhaust_ir(L, 205.0, bright, rg)
    x = np.real(np.fft.ifft(np.fft.fft(imp) * np.fft.fft(np.concatenate([ir, np.zeros(n - L)]))))
    ph = np.arange(n) / period
    fire_env = (0.5 + 0.5 * np.cos(2 * np.pi * ph)) ** 8
    # intake breath between firings, valve-train tick, sub rumble on the low layers
    intake = circ_filter(rg.standard_normal(n), lambda v: lp(v, 700)) * (1 - fire_env) * 0.10
    tick = circ_filter(rg.standard_normal(n), lambda v: bp(v, 5200, 2.0)) * ((0.5 + 0.5 * np.cos(4 * np.pi * ph + 1.0)) ** 30) * 0.12
    sub = np.sin(2 * np.pi * ph) * 0.35 * max(0.0, 1.0 - idx * 0.22)
    x = x / (np.abs(x).max() + 1e-9) + intake + tick + sub
    drive = (1.6 + 0.35 * idx) * load
    x = np.tanh(x * drive + 0.12) - np.tanh(0.12)              # asymmetric: warm even harmonics
    x = circ_filter(x, lambda v: eq(v, ('hp', 28, 0, .7), ('peak', 110, 2.5, 0.9), ('peak', 420, -2.0, 1.0),
                                       ('peak', 1700, 2.0 * load, 0.8), ('lp', 7500, 0, .7)))
    x = circ_filter(x, lambda v: biquad(v, 'hp', 20.0))
    q = np.convolve(np.abs(x), np.ones(64), 'same'); x = np.roll(x, -int(np.argmin(q)))   # start the loop quietly
    return x

def engine_set_v2():
    for i, (period, cycles, name) in enumerate(ENGINE5):
        x = engine_v2(period, cycles, i, 100 + i)
        x = to_lufs(x, -16.0); x = x / max(1.0, np.abs(x).max() / db(-1))
        write_wav(OUT + 'sfx/' + name + '.wav', x, (0, len(x)))
        print('%-16s %5.0f Hz  %.2fs  LUFS %.1f  LOOP' % (name, SR / period, len(x) / SR, lufs(x)))
    # off-throttle: softer burble with backfire pops and crackle (placed around the loop, seamless)
    period, cycles = 1103, 120; rg = np.random.default_rng(55)      # 3 s: pops don't fall into a pattern
    x = engine_v2(period, cycles, 1, 77, off_load=True)
    x = x / (np.abs(x).max() + 1e-9) * 0.55
    n = len(x); pops = np.zeros(n)
    for _ in range(9):
        at = rg.integers(0, n); big = rg.random() < 0.25
        L = secs(0.05 if big else 0.018); tt = np.arange(L) / SR
        pop = (rg.standard_normal(L) * 0.8 + np.sin(2 * np.pi * (140 if big else 260) * tt) * (1.2 if big else 0.5)) * np.exp(-tt / (0.012 if big else 0.004))
        pops[(at + np.arange(L)) % n] += pop * rg.uniform(0.5, 1.0) * (1.6 if big else 0.8)
    x = x + circ_filter(pops, lambda v: bp(v, 1300, 0.5)) * 0.9
    x = circ_filter(x, lambda v: biquad(v, 'hp', 20.0))
    x = to_lufs(x, -20.0); x = x / max(1.0, np.abs(x).max() / db(-1))
    write_wav(OUT + 'sfx/engine_decel.wav', x, (0, len(x))); print('engine_decel     off-throttle + pops  LOOP')

def coin_v2(variant):
    rg = np.random.default_rng(300 + variant); dur = 0.9; x = np.zeros((secs(dur), 2))
    for i, (m, at, d) in enumerate([(83, 0.0, 0.07), (88, 0.055, 0.42)]):      # B5 -> E6, the classic pickup leap
        n = secs(d + 0.05); t = np.arange(n) / SR; f = mtof(m)
        body = lp(square(const(f, n), 0.5), 6500) * 0.35 + np.sin(2 * np.pi * f * t) * 0.8
        glass = (np.sin(2 * np.pi * f * 2.0 * t) * 0.35 + np.sin(2 * np.pi * f * 3.01 * t) * 0.18) * np.exp(-t / 0.08)
        env = np.clip(t / 0.0015, 0, 1) * np.exp(-t / (0.05 if i == 0 else 0.16))
        place(x, pan((body + glass) * env, -0.15 if i == 0 else 0.15), at, 0.75)
    for k in range(7):                                                           # sparkle grains
        at = 0.06 + rg.uniform(0, 0.28); f = rg.uniform(4200, 9000); L = secs(0.03); tt = np.arange(L) / SR
        place(x, pan(np.sin(2 * np.pi * f * tt) * np.exp(-tt / 0.008) * rg.uniform(0.08, 0.2), rg.uniform(-0.9, 0.9)), at)
    n = secs(0.05); t = np.arange(n) / SR                                       # soft physical "tok"
    place(x, st(np.sin(2 * np.pi * 380 * t) * np.exp(-t / 0.01) * 0.35), 0.0)
    x = reverb(x, 0.18, 0.9, predelay=0.008, bright=10000)
    save('coin' if variant == 0 else 'coin_%d' % (variant + 1), x, lufs_target=-17.0)

def nitro_cell_v2():
    x = np.zeros((secs(1.1), 2))
    for i, m in enumerate([81, 85, 88, 93]):                                     # A5 C#6 E6 A6 rising
        place(x, pluck(m, 0.09 if i < 3 else 0.3, cut=7500, decay=0.06 if i < 3 else 0.14, bright=1.3), i * 0.045, 0.6, p=(i - 1.5) * 0.35)
        place(x, pan(square(const(mtof(m + 12), secs(0.05)), 0.25) * np.exp(-np.arange(secs(0.05)) / SR / 0.02) * 0.12, (1.5 - i) * 0.3), i * 0.045)
    n = secs(0.32); t = np.arange(n) / SR; k = t / 0.32                          # energy sweep
    sweep = bp(noise(n), 800 * 10 ** k, 2.0) * k ** 1.2 * 0.9
    zap = np.sin(2 * np.pi * np.cumsum(300 * 8 ** k) / SR + 3 * np.sin(2 * np.pi * 90 * t)) * np.sin(np.pi * k) * 0.25
    place(x, np.stack([sweep + zap, np.roll(sweep, 60) + zap], 1), 0.0, 0.8)
    n = secs(0.12); t = np.arange(n) / SR                                       # punch as it lands
    place(x, st(np.sin(2 * np.pi * np.cumsum(60 + 90 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.05) * 0.8), 0.135)
    n = secs(0.5); t = np.arange(n) / SR
    place(x, st(sum(np.sin(2 * np.pi * f * t) for f in (1760, 2217, 2637)) * np.exp(-t / 0.18) * 0.12), 0.135)
    x = reverb(x, 0.22, 1.2, bright=10000)
    save('nitro_cell', x, lufs_target=-16.0)

if __name__ == '__main__' and 'v2' in sys.argv:
    engine_set_v2()
    for v in range(3): coin_v2(v)
    nitro_cell_v2()
