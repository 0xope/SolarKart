# Solar Kart offline audio toolkit: oscillators, filters, envelopes, reverb, mastering.
# Everything renders at 44.1 kHz float64; stereo buffers are shape (n, 2).
import numpy as np
from numba import njit
from scipy import signal
import soundfile as sf
import subprocess, os

SR = 44100
rng = np.random.default_rng(7)

def secs(n): return int(round(n * SR))
def mtof(m): return 440.0 * 2.0 ** ((np.asarray(m, dtype=float) - 69.0) / 12.0)
def db(x): return 10 ** (x / 20.0)

# ------------------------------------------------------------------ oscillators
@njit(cache=True)
def _blep(t, dt):
    if t < dt:
        t /= dt
        return t + t - t * t - 1.0
    if t > 1.0 - dt:
        t = (t - 1.0) / dt
        return t * t + t + t + 1.0
    return 0.0

@njit(cache=True)
def saw(freq, phase0=0.0):
    n = freq.shape[0]; out = np.empty(n); ph = phase0
    for i in range(n):
        dt = freq[i] / 44100.0
        out[i] = 2.0 * ph - 1.0 - _blep(ph, dt)
        ph += dt
        if ph >= 1.0: ph -= 1.0
    return out

@njit(cache=True)
def square(freq, pw=0.5, phase0=0.0):
    n = freq.shape[0]; out = np.empty(n); ph = phase0
    for i in range(n):
        dt = freq[i] / 44100.0
        v = 1.0 if ph < pw else -1.0
        v += _blep(ph, dt)
        t2 = ph - pw
        if t2 < 0.0: t2 += 1.0
        v -= _blep(t2, dt)
        out[i] = v
        ph += dt
        if ph >= 1.0: ph -= 1.0
    return out

def sine(freq, phase0=0.0):
    f = np.broadcast_to(np.asarray(freq, float), np.shape(freq) if np.ndim(freq) else (1,))
    return np.sin(2 * np.pi * (np.cumsum(freq) / SR + phase0))

def tri(freq):
    ph = np.cumsum(freq) / SR % 1.0
    return 4 * np.abs(ph - 0.5) - 1

def const(v, n): return np.full(n, float(v))

def noise(n): return rng.standard_normal(n)

def pink(n):
    w = rng.standard_normal(n)
    b, a = [0.049922035, -0.095993537, 0.050612699, -0.004408786], [1, -2.494956002, 2.017265875, -0.522189400]
    return signal.lfilter(b, a, w) * 3.5

# ------------------------------------------------------------------ filters
@njit(cache=True)
def svf(x, cutoff, q, mode):
    """TPT state-variable filter with per-sample cutoff. mode 0=lp 1=bp 2=hp."""
    n = x.shape[0]; y = np.empty(n); ic1 = 0.0; ic2 = 0.0
    k = 1.0 / q
    for i in range(n):
        fc = min(max(cutoff[i], 20.0), 20000.0)
        g = np.tan(np.pi * fc / 44100.0)
        a1 = 1.0 / (1.0 + g * (g + k)); a2 = g * a1; a3 = g * a2
        v3 = x[i] - ic2
        v1 = a1 * ic1 + a2 * v3
        v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2.0 * v1 - ic1; ic2 = 2.0 * v2 - ic2
        if mode == 0: y[i] = v2
        elif mode == 1: y[i] = v1 * k
        else: y[i] = x[i] - k * v1 - v2
    return y

def lp(x, fc, q=0.707): return svf(np.ascontiguousarray(x, float), np.broadcast_to(np.asarray(fc, float), x.shape).copy(), q, 0)
def bp(x, fc, q=1.0):   return svf(np.ascontiguousarray(x, float), np.broadcast_to(np.asarray(fc, float), x.shape).copy(), q, 1)
def hp(x, fc, q=0.707): return svf(np.ascontiguousarray(x, float), np.broadcast_to(np.asarray(fc, float), x.shape).copy(), q, 2)

def biquad(x, kind, fc, gain_db=0.0, q=0.707):
    A = 10 ** (gain_db / 40); w = 2 * np.pi * fc / SR; al = np.sin(w) / (2 * q); c = np.cos(w)
    if kind == 'peak':
        b = [1 + al * A, -2 * c, 1 - al * A]; a = [1 + al / A, -2 * c, 1 - al / A]
    elif kind == 'lowshelf':
        sq = 2 * np.sqrt(A) * al
        b = [A * ((A + 1) - (A - 1) * c + sq), 2 * A * ((A - 1) - (A + 1) * c), A * ((A + 1) - (A - 1) * c - sq)]
        a = [(A + 1) + (A - 1) * c + sq, -2 * ((A - 1) + (A + 1) * c), (A + 1) + (A - 1) * c - sq]
    elif kind == 'highshelf':
        sq = 2 * np.sqrt(A) * al
        b = [A * ((A + 1) + (A - 1) * c + sq), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - sq)]
        a = [(A + 1) - (A - 1) * c + sq, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - sq]
    elif kind == 'hp':
        b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]; a = [1 + al, -2 * c, 1 - al]
    elif kind == 'lp':
        b = [(1 - c) / 2, 1 - c, (1 - c) / 2]; a = [1 + al, -2 * c, 1 - al]
    b = np.array(b) / a[0]; a = np.array(a) / a[0]
    return signal.lfilter(b, a, x, axis=0)

def eq(x, *bands):
    for bnd in bands: x = biquad(x, *bnd)
    return x

def circ_filter(x, fn):
    """Filter a loop so its end flows into its start (render 3 copies, keep the middle)."""
    n = len(x); y = fn(np.concatenate([x, x, x])); return y[n:2 * n]

# ------------------------------------------------------------------ envelopes
def adsr(n, a, d, s, r, hold=None):
    a, d, r = max(secs(a), 1), max(secs(d), 1), max(secs(r), 1)
    hold = n - r if hold is None else secs(hold)
    env = np.zeros(n)
    idx = np.arange(n)
    env = np.where(idx < a, idx / a, 0.0)
    m = (idx >= a) & (idx < a + d); env[m] = 1 - (1 - s) * ((idx[m] - a) / d)
    m = (idx >= a + d) & (idx < hold); env[m] = s
    level_at_hold = np.interp(hold, [0, a, a + d], [0, 1, s]) if hold < a + d else s
    m = idx >= hold; env[m] = level_at_hold * np.clip(1 - (idx[m] - hold) / r, 0, 1)
    return env

def expdec(n, t60, a=0.002):
    t = np.arange(n) / SR
    att = np.clip(t / max(a, 1e-4), 0, 1)
    return att * np.exp(-6.9 * t / t60)

def fade(x, fin=0.0, fout=0.0):
    x = x.copy(); n = len(x)
    if fin > 0:
        k = min(secs(fin), n); x[:k] *= (np.linspace(0, 1, k) ** 2)[:, None] if x.ndim == 2 else np.linspace(0, 1, k) ** 2
    if fout > 0:
        k = min(secs(fout), n); x[n - k:] *= (np.linspace(1, 0, k) ** 2)[:, None] if x.ndim == 2 else np.linspace(1, 0, k) ** 2
    return x

# ------------------------------------------------------------------ stereo, space
def pan(x, p=0.0):
    """mono -> stereo, constant power, p in -1..1"""
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], axis=1) * np.sqrt(2)

def st(x): return x if x.ndim == 2 else np.stack([x, x], axis=1)

def width(x, w):
    m = (x[:, 0] + x[:, 1]) / 2; s = (x[:, 0] - x[:, 1]) / 2 * w
    return np.stack([m + s, m - s], axis=1)

def haas(x, ms=12.0, side=1):
    d = secs(ms / 1000); y = np.zeros(len(x) + d)
    l = np.concatenate([x, np.zeros(d)]); r = np.concatenate([np.zeros(d), x])
    return np.stack([l, r] if side > 0 else [r, l], axis=1)

_IR = {}
def make_ir(t60=2.0, predelay=0.012, bright=6500.0, size=1.0, seed=3):
    key = (t60, predelay, bright, size, seed)
    if key in _IR: return _IR[key]
    g = np.random.default_rng(seed)
    n = secs(t60 * 1.2); t = np.arange(n) / SR
    ir = np.zeros((n + secs(predelay), 2))
    for ch in range(2):
        tail = g.standard_normal(n) * np.exp(-6.9 * t / t60)
        # high frequencies die faster
        tail = lp(tail, np.maximum(bright * np.exp(-t / (t60 * 0.45)), 900.0))
        # early reflections
        for k in range(10):
            at = int(g.uniform(0.004, 0.06 * size) * SR)
            tail[at] += g.uniform(-0.9, 0.9) * (1 - k / 12)
        ir[secs(predelay):, ch] = tail
    ir /= np.sqrt((ir ** 2).sum(axis=0, keepdims=True)) + 1e-9
    _IR[key] = ir
    return ir

def reverb(x, mix=0.2, t60=2.0, predelay=0.012, bright=6500.0, hpf=180.0):
    x = st(x)
    wet_in = biquad(x, 'hp', hpf)
    ir = make_ir(t60, predelay, bright)
    wet = np.stack([signal.oaconvolve(wet_in[:, c], ir[:, c])[:len(x)] for c in range(2)], axis=1)
    return x * (1 - mix * 0.5) + wet * mix

def delay(x, beats_sec, fb=0.35, mix=0.25, pingpong=True, taps=6, lpf=5000.0):
    x = st(x); n = len(x); d = secs(beats_sec); y = np.zeros_like(x)
    src = lp(x[:, 0] + x[:, 1], lpf) * 0.5
    for k in range(1, taps + 1):
        g = fb ** (k - 1)
        if k * d >= n: break
        ch = (k % 2) if pingpong else None
        sh = np.zeros(n); sh[k * d:] = src[:n - k * d] * g
        if ch is None: y[:, 0] += sh; y[:, 1] += sh
        else: y[:, ch] += sh
    return x + y * mix

# ------------------------------------------------------------------ dynamics
def env_follow(x, att=0.003, rel=0.08):
    m = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    return _follow(m, np.exp(-1 / (att * SR)), np.exp(-1 / (rel * SR)))

@njit(cache=True)
def _follow(m, ca, cr):
    y = np.empty_like(m); e = 0.0
    for i in range(m.shape[0]):
        v = m[i]
        c = ca if v > e else cr
        e = c * e + (1 - c) * v
        y[i] = e
    return y

def compress(x, thresh_db=-18, ratio=3.0, att=0.005, rel=0.12, makeup_db=0.0, knee=6.0):
    e = env_follow(x, att, rel) + 1e-9
    ldb = 20 * np.log10(e)
    over = ldb - thresh_db
    gr = np.where(over <= -knee / 2, 0.0,
         np.where(over >= knee / 2, over * (1 - 1 / ratio), (over + knee / 2) ** 2 / (2 * knee) * (1 - 1 / ratio)))
    g = db(-gr + makeup_db)
    return x * (g[:, None] if x.ndim == 2 else g)

def limit(x, ceiling_db=-1.0, look_ms=3.0, rel=0.06):
    from scipy.ndimage import maximum_filter1d
    c = db(ceiling_db); la = max(secs(look_ms / 1000), 1)
    peak = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    need = np.maximum(peak / c, 1.0)
    need = maximum_filter1d(need, size=2 * la + 1)
    g = 1 / need
    g = _smooth_gain(g, np.exp(-1 / (rel * SR)))
    g = signal.lfilter([1 / la] * la, [1], g)       # tiny ramp, attack inside look-ahead
    g = np.minimum(g, 1 / need)
    y = x * (g[:, None] if x.ndim == 2 else g)
    return np.clip(y, -c, c)

@njit(cache=True)
def _smooth_gain(g, cr):
    y = np.empty_like(g); s = 1.0
    for i in range(g.shape[0]):
        v = g[i]
        if v < s: s = v
        else: s = cr * s + (1 - cr) * v
        y[i] = s
    return y

def sat(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)

# ------------------------------------------------------------------ loudness (ITU-R BS.1770)
def lufs(x):
    x = st(x)
    y = biquad(x, 'highshelf', 1681.0, 4.0, 0.707)
    y = biquad(y, 'hp', 38.0, 0, 0.5)
    blk = secs(0.4); hop = secs(0.1)
    if len(y) < blk: blk = hop = len(y)
    ms = np.array([np.mean(y[i:i + blk] ** 2, axis=0).sum() for i in range(0, len(y) - blk + 1, hop)])
    l = -0.691 + 10 * np.log10(ms + 1e-12)
    ms = ms[l > -70]
    if len(ms) == 0: return -70
    rel = -0.691 + 10 * np.log10(ms.mean()) - 10
    ms2 = ms[(-0.691 + 10 * np.log10(ms + 1e-12)) > rel]
    return -0.691 + 10 * np.log10(ms2.mean() + 1e-12)

def to_lufs(x, target):
    return x * db(target - lufs(x))

def peak_norm(x, peak_db=-1.0):
    return x * db(peak_db) / (np.abs(x).max() + 1e-9)

# ------------------------------------------------------------------ files
def write_wav(path, x, loop=None):
    """16-bit wav; loop=(start,end) in samples writes a 'smpl' chunk so Godot imports it looping."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.clip(x, -1, 1)
    sf.write(path, x, SR, subtype='PCM_16')
    if loop is not None:
        import struct
        data = open(path, 'rb').read()
        smpl = struct.pack('<9I', 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0) + struct.pack('<6I', 0, 0, int(loop[0]), int(loop[1]), 0, 0)
        chunk = b'smpl' + struct.pack('<I', len(smpl)) + smpl
        riff_size = struct.unpack('<I', data[4:8])[0] + len(chunk)
        data = data[:4] + struct.pack('<I', riff_size) + data[8:] + chunk
        open(path, 'wb').write(data)

def write_ogg(path, x, q=5):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + '.tmp.wav'
    sf.write(tmp, np.clip(x, -1, 1), SR, subtype='PCM_16')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', str(q), path], check=True)
    os.remove(tmp)
