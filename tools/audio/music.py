# Solar Kart original soundtrack: race theme (+ final-lap version), menu theme, stings.
import sys, time
import numpy as np
from dsp import *
from instruments import *

OUT = '/home/claude/work/Game/Assets/audio/music/'

class Song:
    def __init__(s, bpm, bars, tail=4.0):
        s.bpm = bpm; s.beat = 60.0 / bpm; s.bar = s.beat * 4; s.bars = bars
        s.n = secs(bars * s.bar + tail)
        s.stems = {}
    def stem(s, name):
        if name not in s.stems: s.stems[name] = np.zeros((s.n, 2))
        return s.stems[name]
    def t(s, bar, beat=0.0): return bar * s.bar + beat * s.beat
    def add(s, name, x, bar, beat=0.0, gain=1.0, p=0.0):
        place(s.stem(name), x, s.t(bar, beat), gain, p)

def sidechain(n, times, depth=0.6, rel=0.16, att=0.004):
    g = np.ones(n); tt = np.arange(secs(rel * 4)) / SR
    shape = depth * np.exp(-tt / rel) * np.clip(tt / att, 0, 1) + depth * (tt < att) * (1 - tt / att) * 0
    shape = depth * np.minimum(1.0, np.exp(-(tt - att) / rel))
    duck = np.zeros(n)
    for t0 in times:
        s = secs(t0); e = min(n, s + len(shape)); duck[s:e] = np.maximum(duck[s:e], shape[:e - s])
    return 1 - duck

DEBUG = False
def dbg(name, x):
    if DEBUG: print('   %-6s %6.1f LUFS' % (name, lufs(x)))
    return x

def master(x, target=-15.0, glue=True):
    x = eq(x, ('hp', 30, 0, 0.7), ('peak', 320, -1.5, 0.9), ('highshelf', 10000, 2.0))
    if glue: x = compress(x, -14, 2.0, 0.01, 0.15, 0)
    x = to_lufs(x, target + 1.0)
    x = limit(x, -1.0)
    x = to_lufs(x, target)
    return limit(x, -1.0)

def loopify(x, start_s, end_s):
    """Cut at end_s and fold the ringing tail back onto the loop start: seamless loop."""
    a, b = secs(start_s), secs(end_s)
    y = x[:b].copy(); tail = x[b:]
    k = min(len(tail), b - a)
    y[a:a + k] += tail[:k]
    return y

# ================================================================== RACE THEME
def race_theme(intense=False):
    S = Song(144, 36)
    am, F, C, G, Em = 57, 53, 48, 55, 52
    prog_main = [(am, 'm'), (F, 'M'), (C, 'M'), (G, 'M')]
    prog_bd = [(F, 'M'), (G, 'M'), (Em, 'm'), (am, 'm')]
    def triad(root, q): return [root, root + (3 if q == 'm' else 4), root + 7]
    sections = [('intro', 0, 4), ('A', 4, 8), ('B', 12, 8), ('C', 20, 8), ('D', 28, 8)]
    kick_times = []

    melody = [[(76,1),(81,1),(79,.5),(76,.5),(74,.5),(72,.5)], [(72,1.5),(74,.5),(76,1),(72,1)],
              [(79,1),(76,.5),(79,.5),(81,1),(79,1)], [(74,1.5),(71,.5),(74,1),(79,1)],
              [(76,.5),(76,.5),(81,1),(83,.5),(81,.5),(79,1)], [(81,1.5),(79,.5),(77,1),(76,1)],
              [(76,1),(79,1),(84,1),(83,.5),(79,.5)], [(83,1),(81,1),(79,2)]]
    bd_melody = [[(77,2),(76,1),(74,1)], [(74,2),(76,1),(79,1)], [(79,3),(76,1)], [(76,4)]]

    for name, b0, nb in sections:
        for b in range(b0, b0 + nb):
            i = b - b0
            root, q = (prog_bd if name == 'C' else prog_main)[i % 4]
            ch = triad(root + 12, q)
            # -------- pads
            if name in ('intro', 'B', 'C', 'D'):
                cut = 1800 if name == 'intro' else (2600 if name == 'C' else 3400)
                if name == 'intro':
                    lo = 400 + 3000 * (b / 4); hi = 400 + 3000 * ((b + 1) / 4)
                    ce = lambda n, lo=lo, hi=hi: np.linspace(lo, hi, n)
                    S.add('pad', supersaw(ch, S.bar, cut_env=ce, a=0.05, r=0.2), b, gain=0.55)
                else:
                    S.add('pad', supersaw(ch + [ch[0] + 12], S.bar, cutoff=cut, a=0.03, r=0.25), b, gain=0.5)
            # -------- arp (16ths)
            if name != 'C' or i >= 4:
                pat = [0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2, 1, 0, 2, 1, 3]
                notes = ch + [ch[0] + 12]
                for k in range(16):
                    m = notes[pat[k]] + 12
                    br = 0.55 if name == 'intro' else (1.15 if intense else 0.85)
                    S.add('arp', pluck(m, S.beat / 4 * 0.9, cut=4200, decay=0.07, bright=br), b, k / 4, gain=0.38, p=(0.45 if k % 2 else -0.45))
            # -------- bass (rolling 8ths, octave jumps)
            if name in ('A', 'B', 'D') or (name == 'intro' and b == 3) or (name == 'C' and i >= 4):
                br = root - 12 if root > 50 else root
                pat = [0, 0, 12, 0, 0, 12, 0, 7] if name != 'C' else [0, None, 0, None, 0, None, 12, 0]
                for k, o in enumerate(pat):
                    if o is None: continue
                    S.add('bass', bass(br + o - 12, S.beat / 2 * 0.85, cut=700 if name != 'D' else 900), b, k / 2, gain=0.85)
            # -------- drums
            if name in ('A', 'B', 'D') or (name == 'intro' and b >= 2):
                for k in range(4):
                    S.add('kick', kick(), b, k, gain=1.0); kick_times.append(S.t(b, k))
                if name != 'intro':
                    S.add('snare', snare(), b, 1, gain=0.75); S.add('snare', snare(), b, 3, gain=0.75)
                    S.add('snare', clap(), b, 1, gain=0.35); S.add('snare', clap(), b, 3, gain=0.35)
                for k in range(4):
                    S.add('hats', hat(), b, k + 0.5, gain=0.55, p=0.25)
                if name in ('B', 'D') or intense:
                    for k in range(4): S.add('hats', hat(True), b, k + 0.5, gain=0.25, p=-0.2)
                if intense or name == 'D':
                    for k in range(16):
                        if k % 2: S.add('hats', hat(dur=0.04), b, k / 4, gain=0.22 + 0.1 * (k % 4 == 3), p=0.35)
                    for k in range(8): S.add('perc', shaker(), b, k / 2 + 0.25, gain=0.35, p=-0.4)
            if name == 'C':          # halftime breakdown
                if i < 4:
                    S.add('kick', kick(dur=0.5), b, 0, gain=0.9); kick_times.append(S.t(b, 0))
                    S.add('snare', snare(dur=0.4), b, 2, gain=0.6)
                    for k in range(8): S.add('hats', shaker(), b, k / 2, gain=0.3)
                else:
                    for k in (0, 1, 2, 3):
                        S.add('kick', kick(), b, k, gain=0.85); kick_times.append(S.t(b, k))
                    S.add('snare', clap(), b, 1, gain=0.5); S.add('snare', clap(), b, 3, gain=0.5)
                if i == 7:   # snare roll into the drop
                    for k in range(16): S.add('snare', snare(dur=0.15), b, k / 4, gain=0.25 + 0.5 * k / 16)
            if name == 'intro' and b == 3:
                for k in range(8): S.add('snare', snare(dur=0.15), b, 2 + k / 4, gain=0.3 + 0.4 * k / 8)
            # crashes at phrase starts
            if i % 8 == 0 and name != 'intro':
                S.add('fx', crash(), b, 0, gain=0.55)
            # -------- melody
            if name in ('B', 'D'):
                beat = 0.0
                for m, d in melody[i]:
                    S.add('lead', lead(m, d * S.beat * 0.92), b, beat, gain=0.55)
                    if intense or name == 'D':
                        S.add('lead2', lead(m + 12, d * S.beat * 0.9, cut=6000, square_mix=0.6), b, beat, gain=0.22, p=0.3)
                    beat += d
            if name == 'C':
                beat = 0.0
                for m, d in bd_melody[i % 4]:
                    S.add('lead', lead(m, d * S.beat * 0.95, vib=0.25, cut=3600), b, beat, gain=0.5)
                    beat += d
        # risers into sections
        if name in ('B', 'D'):
            S.add('fx', riser(S.bar * 2), b0 - 2, gain=0.35)
    S.add('fx', riser(S.bar * 2, f0=200), 2, gain=0.4)
    # intense: driving offbeat synth stabs
    if intense:
        for b in range(4, 36):
            if 20 <= b < 24: continue
            root, q = (prog_bd if 20 <= b < 28 else prog_main)[(b - 4) % 4]
            for k in range(4):
                S.add('stab', supersaw(triad(root + 24, q), S.beat * 0.22, cutoff=5200, a=0.002, r=0.06, voices=5), b, k + 0.5, gain=0.18)

    # -------- mix: every instrument set to a loudness target (dB LUFS), then mastered
    n = S.n; sc = sidechain(n, kick_times, 0.55, 0.14)[:, None]
    st_ = S.stems
    bus = {
        'kick':  (eq(st_['kick'], ('peak', 55, 1.5, 1.0), ('peak', 300, -4, 1.0), ('peak', 3500, 2, 1.5)), -19.0),
        'snare': (eq(st_['snare'], ('hp', 160, 0, .7), ('peak', 3500, 2, 1)), -21.5),
        'hats':  (width(eq(st_['hats'], ('hp', 5000, 0, .7)), 1.5), -27.0),
        'bass':  (eq(st_['bass'], ('hp', 38, 0, .7), ('peak', 700, 2, 1), ('lowshelf', 80, -2)) * sc, -20.0),
        'pad':   (width(eq(reverb(st_['pad'], 0.35, 2.4), ('hp', 250, 0, .7), ('peak', 2500, 1.5, 1)), 1.6) * sc, -21.0),
        'arp':   (width(reverb(eq(delay(st_['arp'], S.beat * 0.75, 0.35, 0.3), ('hp', 350, 0, .7), ('highshelf', 6000, 3)), 0.2, 1.6), 1.4) * (0.55 + 0.45 * sc), -21.0),
        'lead':  (reverb(eq(delay(st_['lead'] + st_.get('lead2', 0), S.beat * 0.75, 0.3, 0.22), ('hp', 220, 0, .7), ('peak', 2800, 2.5, 1), ('highshelf', 8000, 2)), 0.22, 2.0), -17.5),
        'fx':    (st_['fx'], -24.0),
    }
    if 'perc' in st_: bus['perc'] = (width(eq(st_['perc'], ('hp', 4000, 0, .7)), 1.5), -28.0)
    if 'stab' in st_: bus['stab'] = (width(reverb(eq(st_['stab'], ('hp', 400, 0, .7)), 0.2, 1.2), 1.4) * sc, -24.0)
    mix = np.zeros((n, 2))
    for k, (x, target) in bus.items():
        mix += dbg(k, to_lufs(x, target))
    mix = master(mix, -14.5)
    return loopify(mix, S.t(4), S.t(36)), S.t(4)

# ================================================================== MENU THEME
def menu_theme():
    S = Song(104, 30)
    Bb, C, Am, Dm = 46, 48, 45, 50
    prog = [(Bb, [0, 4, 7, 11]), (C, [0, 4, 7, 9]), (Am, [0, 3, 7, 10]), (Dm, [0, 3, 7, 10])]
    mel = [[(74,.5),(77,.5),(81,.75),(79,.75),(77,.5),(74,1)], [(76,.5),(79,.5),(81,.75),(79,.75),(76,.5),(72,1)],
           [(84,.75),(81,.75),(79,.5),(76,.5),(79,.5),(81,1)], [(77,1.5),(76,.5),(74,2)],
           [(74,.5),(77,.5),(81,.75),(84,.75),(81,.5),(79,1)], [(79,.5),(81,.5),(84,.75),(86,.75),(84,.5),(81,1)],
           [(84,.75),(81,.75),(79,.5),(81,.5),(84,.5),(86,1)], [(84,1.5),(81,.5),(77,2)]]
    sections = [('intro', 0, 2), ('A', 2, 8), ('B', 10, 8), ('C', 18, 4), ('D', 22, 8)]
    kick_times = []
    for name, b0, nb in sections:
        for b in range(b0, b0 + nb):
            i = b - b0
            root, iv = prog[(b - 2) % 4] if b >= 2 else prog[b % 4]
            ch = [root + 12 + x for x in iv]
            S.add('keys', ep(ch, S.bar * 0.98), b, gain=0.8)
            if name != 'intro':
                S.add('pad', supersaw([c + 12 for c in ch[:3]], S.bar, cutoff=2200, a=0.3, r=0.6, voices=5, detune=0.12), b, gain=0.28)
            # plucky offbeat chord chops (tropical house)
            if name in ('A', 'B', 'D'):
                for k in (0.5, 1.5, 2.5, 3.5):
                    for c in ch[1:]:
                        S.add('chop', marimba(c + 12, S.beat * 0.3), b, k, gain=0.32)
            # bass: syncopated
            if name in ('A', 'B', 'D'):
                for beat, o, d in [(0, 0, .75), (.75, 0, .5), (1.5, 12, .4), (2, 0, .75), (2.75, 7, .5), (3.5, 12, .4)]:
                    S.add('bass', bass(root + o - 12, d * S.beat, cut=500, env_amt=700, decay=0.1, sub=1.0, drive=1.2), b, beat, gain=0.9)
            if name == 'C' and i >= 2:
                S.add('bass', bass(root - 12, S.bar * 0.95, cut=400, env_amt=300, sub=1.0, drive=1.1), b, gain=0.8)
            # drums
            if name in ('A', 'B', 'D'):
                for k in range(4):
                    S.add('kick', kick(punch=0.85, dur=0.35, f0=130, f1=50, click=0.2), b, k, gain=0.8); kick_times.append(S.t(b, k))
                S.add('snare', clap(), b, 1, gain=0.45); S.add('snare', clap(), b, 3, gain=0.45)
                S.add('snare', rim(), b, 2.75, gain=0.3, p=0.3)
                for k in range(16):
                    S.add('perc', shaker(), b, k / 4, gain=0.22 + 0.12 * (k % 2), p=-0.3)
                for k in range(4): S.add('perc', hat(), b, k + 0.5, gain=0.3, p=0.3)
            if name == 'C':
                for k in range(8): S.add('perc', shaker(), b, k / 2, gain=0.2)
            if i == 0 and name != 'intro': S.add('fx', crash(2.0, 0.8), b, 0, gain=0.3)
            # steel pan melody
            if name in ('B', 'D'):
                beat = 0.0
                for m, d in mel[i]:
                    S.add('steel', steel(m, d * S.beat), b, beat, gain=0.6)
                    if name == 'D': S.add('steel', steel(m - 12, d * S.beat), b, beat, gain=0.25, p=-0.3)
                    beat += d
            if name == 'C':
                for k, m in enumerate([81, 79, 77, 76][i:i + 1] * 1):
                    S.add('steel', steel(m, S.bar * 0.9), b, 0, gain=0.4)
        if name in ('B', 'D'): S.add('fx', riser(S.bar, f0=500, f1=5000, tone=False), b0 - 1, gain=0.2)
    n = S.n; sc = sidechain(n, kick_times, 0.4, 0.18)[:, None]
    st_ = S.stems
    bus = {
        'kick':  (eq(st_['kick'], ('peak', 65, 1.5, 1), ('peak', 300, -3, 1), ('peak', 3000, 2, 1.5)), -21.0),
        'snare': (eq(st_['snare'], ('hp', 200, 0, .7)), -23.5),
        'perc':  (width(eq(st_['perc'], ('hp', 3500, 0, .7), ('highshelf', 9000, 2)), 1.6), -26.5),
        'bass':  (eq(st_['bass'], ('hp', 38, 0, .7), ('peak', 600, 2, 1)) * sc, -21.0),
        'keys':  (width(reverb(eq(st_['keys'], ('hp', 160, 0, .7), ('peak', 2000, 1.5, 1)), 0.25, 1.8), 1.3) * (0.45 + 0.55 * sc), -21.0),
        'pad':   (width(eq(reverb(st_['pad'], 0.4, 3.0), ('hp', 300, 0, .7)), 1.7) * sc, -25.0),
        'chop':  (width(reverb(eq(delay(st_['chop'], S.beat * 0.75, 0.3, 0.3), ('hp', 400, 0, .7), ('highshelf', 6000, 3)), 0.2, 1.5), 1.5), -23.0),
        'steel': (reverb(eq(delay(st_['steel'], S.beat * 0.75, 0.32, 0.28), ('hp', 250, 0, .7), ('peak', 3000, 2, 1), ('highshelf', 8000, 2.5)), 0.28, 2.2), -18.0),
        'fx':    (st_['fx'], -27.0),
    }
    mix = np.zeros((n, 2))
    for k, (x, target) in bus.items():
        mix += dbg(k, to_lufs(x, target))
    mix = master(mix, -16.0)
    return loopify(mix, S.t(2), S.t(30)), S.t(2)

# ================================================================== STINGS
def sting_win():
    bpm = 150; bt = 60 / bpm; n = secs(5.0); x = np.zeros((n, 2))
    for k, m in enumerate([67, 72, 76]):                      # triplet pickup G C E
        place(x, brass([m, m - 12], bt / 3 * 0.9), k * bt / 3, 0.8)
        place(x, snare(0.15), k * bt / 3, 0.35)
    place(x, brass([72, 76, 79, 84], bt * 0.45), bt, 0.9)      # stab
    place(x, brass([74, 77, 81, 86], bt * 0.45), bt * 1.5, 0.9)
    place(x, brass([72, 76, 79, 84, 60], bt * 4.5, r=1.0), bt * 2, 1.0)   # big C
    place(x, supersaw([72, 76, 79, 84], bt * 4.5, cutoff=4200, r=1.2), bt * 2, 0.5)
    for k in range(8): place(x, pluck([84, 88, 91, 96][k % 4], 0.12, bright=1.2), bt * 2 + k * bt / 4, 0.25, p=(k % 2 - 0.5))
    place(x, timpani(65, 2.5), bt * 2, 0.6); place(x, kick(), bt * 2, 0.7); place(x, crash(3.0), bt * 2, 0.6)
    place(x, timpani(49, 1.5), bt * 1, 0.3)
    x = reverb(x, 0.28, 2.4)
    x = fade(x, 0, 1.2)
    return limit(to_lufs(x, -13), -1.0)

def sting_finish():
    bpm = 120; bt = 60 / bpm; n = secs(4.0); x = np.zeros((n, 2))
    for k, (ch, m) in enumerate([([65, 69, 72], 77), ([67, 71, 74], 79), ([64, 67, 72, 76], 84)]):
        place(x, ep(ch, bt * (1 if k < 2 else 3)), k * bt, 0.9)
        place(x, steel(m, bt * (1 if k < 2 else 2.5)), k * bt, 0.6)
    place(x, supersaw([64, 67, 72], bt * 3, cutoff=2400, a=0.2, r=1.0, voices=5), 2 * bt, 0.35)
    place(x, crash(2.5, 0.7), 2 * bt, 0.3)
    x = reverb(x, 0.3, 2.2)
    return limit(to_lufs(fade(x, 0, 1.0), -15), -1.0)

def sting_final_lap():
    bpm = 160; bt = 60 / bpm; n = secs(2.6); x = np.zeros((n, 2))
    for k, m in enumerate([69, 69, 69]):
        place(x, brass([m, m + 7, m + 12], bt * 0.3, bright=1.2), k * bt * 0.5, 0.8)
        place(x, snare(0.15), k * bt * 0.5, 0.45)
    place(x, brass([72, 76, 79, 84], bt * 2.5, r=0.6, bright=1.3), bt * 1.5, 1.0)
    place(x, crash(2.0), bt * 1.5, 0.5); place(x, kick(), bt * 1.5, 0.6)
    x = reverb(x, 0.22, 1.8)
    return limit(to_lufs(fade(x, 0, 0.6), -13), -1.0)

if __name__ == '__main__':
    what = sys.argv[1:] or ['race', 'race_final', 'menu', 'stings']
    for w in what:
        t0 = time.time()
        if w == 'race':
            x, lo = race_theme(False); write_ogg(OUT + 'race_theme.ogg', x, 5); print('race', len(x) / SR, 'loop', lo)
        elif w == 'race_final':
            x, lo = race_theme(True); write_ogg(OUT + 'race_theme_final_lap.ogg', x, 5); print('race final', len(x) / SR, 'loop', lo)
        elif w == 'menu':
            x, lo = menu_theme(); write_ogg(OUT + 'menu_theme.ogg', x, 5); print('menu', len(x) / SR, 'loop', lo)
        elif w == 'stings':
            write_ogg(OUT + 'sting_win.ogg', sting_win(), 6)
            write_ogg(OUT + 'sting_finish.ogg', sting_finish(), 6)
            write_ogg(OUT + 'sting_final_lap.ogg', sting_final_lap(), 6)
        print(w, 'took %.0fs' % (time.time() - t0), flush=True)
