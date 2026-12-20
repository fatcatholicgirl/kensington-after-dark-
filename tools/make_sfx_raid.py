"""AF-5 raid sfx (22.05 kHz mono 16-bit, same as tools/make_sfx.py): door kick, breach charge, flashbang, door creak, tv hum."""
import numpy as np, wave
import os
os.makedirs("build/legacy_sfx", exist_ok=True)
SR = 22050
rng = np.random.default_rng(7)
def save(n, x):
    x = np.clip(x / max(1e-6, np.abs(x).max()) * 0.92, -1, 1)
    w = wave.open(f'build/legacy_sfx/{n}.wav', 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((x * 32767).astype('<i2').tobytes()); w.close(); print(n, len(x) / SR)
def t(d): return np.arange(int(SR * d)) / SR
def lp(x, a):
    y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x): s += a * (v - s); y[i] = s
    return y
def env(tt, atk, dec): return np.minimum(tt / atk, 1) * np.exp(-tt / dec)
# door kick: wood crack + low thud + rattle
tt = t(0.7)
x = lp(rng.normal(size=tt.size), 0.35) * env(tt, 0.002, 0.05) * 1.2
x += np.sin(2 * np.pi * 70 * tt * (1 - 0.3 * tt)) * env(tt, 0.003, 0.12) * 1.4
x += lp(rng.normal(size=tt.size), 0.15) * env(np.maximum(tt - 0.18, 0), 0.01, 0.08) * (tt > 0.18) * 0.6
save('door_kick', x)
# breach charge: sharp crack + long low boom + debris
tt = t(1.8)
x = rng.normal(size=tt.size) * env(tt, 0.001, 0.03) * 1.5
x += lp(rng.normal(size=tt.size), 0.08) * env(tt, 0.004, 0.45) * 2.0
x += np.sin(2 * np.pi * 45 * tt * (1 - 0.25 * tt)) * env(tt, 0.004, 0.35) * 1.6
deb = (rng.random(tt.size) > 0.9985) * rng.normal(size=tt.size) * 3.0
x += lp(deb, 0.5) * (tt > 0.25) * np.exp(-(tt - 0.25).clip(0) / 0.5)
save('breach_boom', x)
# flashbang: bang + ringing
tt = t(2.2)
x = rng.normal(size=tt.size) * env(tt, 0.0008, 0.05) * 2.0 + lp(rng.normal(size=tt.size), 0.1) * env(tt, 0.002, 0.2)
x += np.sin(2 * np.pi * 3600 * tt) * env(tt, 0.05, 0.9) * 0.18
save('flashbang', x)
# door creak (quiet open)
tt = t(0.8)
f = 380 + 140 * np.sin(2 * np.pi * 1.6 * tt)
ph = np.cumsum(f) / SR * 2 * np.pi
x = (np.sign(np.sin(ph)) * 0.3 + np.sin(ph * 2) * 0.2) * env(tt, 0.08, 0.35) * (0.6 + 0.4 * rng.random(tt.size))
save('door_creak', lp(x, 0.4))
# tv static hum loop (1 s)
tt = t(1.0)
x = lp(rng.normal(size=tt.size), 0.6) * 0.3 + np.sin(2 * np.pi * 60 * tt) * 0.2 + np.sin(2 * np.pi * 15734 / 4 * tt) * 0.03
save('tv_hum', x)
