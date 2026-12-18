import sys, numpy as np, soundfile as sf, subprocess
sys.path.insert(0, '/home/claude/gen/audio')
from dsp import lufs, SR
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
def load(p):
    if p.endswith('.ogg'):
        subprocess.run(['ffmpeg','-y','-loglevel','error','-i',p,'/tmp/_a.wav'],check=True); p='/tmp/_a.wav'
    x, sr = sf.read(p); return x if x.ndim == 2 else np.stack([x, x], 1)
def report(p, loop_s=None, img=None):
    x = load(p); m = x.mean(1)
    pk = 20*np.log10(np.abs(x).max()+1e-9)
    corr = np.corrcoef(x[:,0], x[:,1])[0,1]
    X = np.abs(np.fft.rfft(m * np.hanning(len(m)))); f = np.fft.rfftfreq(len(m), 1/SR)
    bands = [(20,60),(60,250),(250,2000),(2000,6000),(6000,16000)]
    e = [X[(f>=a)&(f<b)]**2 for a,b in bands]; tot = sum(v.sum() for v in e)
    bal = ' '.join('%s:%2.0f%%' % (n, 100*v.sum()/tot) for n, v in zip(['sub','bass','mid','pres','air'], e))
    seam = ''
    if loop_s is not None:
        a = int(round(loop_s*SR)); d = np.abs(x[-1] - x[a]).max(); typ = np.abs(np.diff(x[a-2000:a+2000],axis=0)).max()
        seam = ' seam jump %.3f (typical step %.3f)' % (d, typ)
    print('%-28s %5.1fs  LUFS %6.1f  peak %5.1f dB  L/R corr %.2f  %s%s' % (p.split('/')[-1], len(x)/SR, lufs(x), pk, corr, bal, seam))
    if img:
        plt.figure(figsize=(14,3.2)); plt.specgram(m, NFFT=2048, Fs=SR, noverlap=1024, cmap='magma', vmin=-120); plt.ylim(0,12000)
        plt.title(p.split('/')[-1]); plt.tight_layout(); plt.savefig(img, dpi=70); plt.close()
if __name__ == '__main__':
    for a in sys.argv[1:]:
        p, _, lo = a.partition('@'); report(p, float(lo) if lo else None, '/home/claude/gen/audio/check/' + p.split('/')[-1] + '.png')
