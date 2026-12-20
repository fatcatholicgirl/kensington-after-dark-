"""t109u phase 3: procedural guard-dog sfx (no assets licence needed) -> build/legacy_sfx/dog_bark.wav, dog_growl.wav (22050 Hz mono 16-bit)"""
import numpy as np, wave, os
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.makedirs("build/legacy_sfx", exist_ok=True)
SR = 22050
rng = np.random.default_rng(1977)

def bandpass(x, lo, hi):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    m = np.exp(-((np.maximum(0, lo - f) / (lo * 0.35 + 1)) ** 2)) * np.exp(-((np.maximum(0, f - hi) / (hi * 0.35 + 1)) ** 2))
    return np.fft.irfft(X * m, len(x))

def bark(dur, f0, f1, gain):
    n = int(SR * dur); t = np.arange(n) / SR
    f = f0 + (f1 - f0) * (t / dur) ** 0.6
    ph = 2 * np.pi * np.cumsum(f) / SR
    v = sum(np.sin(ph * k + rng.uniform(0, 6)) / k ** 0.9 for k in range(1, 9))     # buzzy voiced source
    v = np.tanh(v * 1.8)
    v = bandpass(v, 380, 2400) * 1.2 + bandpass(rng.standard_normal(n), 900, 4200) * 0.25    # mouth formant + breath
    env = np.minimum(1, t / 0.008) * np.exp(-t / (dur * 0.38))
    return v * env * gain

def write(name, x):
    x = x / (np.max(np.abs(x)) + 1e-9) * 0.89
    x = np.concatenate([x, np.zeros(int(SR * 0.04))])
    with wave.open('build/legacy_sfx/%s.wav' % name, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())
    print(name, len(x) / SR, 's')

# "ruff-RUFF": two barks, the second a bit higher / louder
b1 = bark(0.16, 520, 330, 0.8); gap = np.zeros(int(SR * 0.09)); b2 = bark(0.19, 600, 360, 1.0)
write('dog_bark', np.concatenate([b1, gap, b2]))
# low growl: 1.1 s rumble, ~95 Hz with a 23 Hz flutter, swelling in
n = int(SR * 1.1); t = np.arange(n) / SR
f = 92 + 10 * np.sin(2 * np.pi * 1.3 * t)
ph = 2 * np.pi * np.cumsum(f) / SR
g = sum(np.sin(ph * k) / k for k in range(1, 14))
g = np.tanh(g * 2.2) * (0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 23 * t)) * np.abs(np.sin(2 * np.pi * 23 * t)) ** 0.5)
g = bandpass(g, 70, 1400) + bandpass(rng.standard_normal(n), 200, 1800) * 0.18
env = np.minimum(1, t / 0.25) * np.minimum(1, (1.1 - t) / 0.18)
write('dog_growl', g * env)
