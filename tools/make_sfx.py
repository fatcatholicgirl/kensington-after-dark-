"""Procedural PS2-ish SFX (22.05 kHz mono 16-bit WAV) for the gunplay prototype. No samples, all synthesized."""
import numpy as np, wave, os, math
SR = 22050; OUT = 'build/legacy_sfx'; os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
def t(d): return np.arange(int(SR * d)) / SR
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def env(x, a, d_):  # attack (s), exp decay time constant (s)
    tt = np.arange(len(x)) / SR; e = np.minimum(1, tt / max(a, 1e-4)) * np.exp(-tt / d_); return x * e
def lp(x, fc):
    a = math.exp(-2 * math.pi * fc / SR); y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x): s = (1 - a) * v + a * s; y[i] = s
    return y
def hp(x, fc): return x - lp(x, fc)
def bp(x, f, q=4):
    w = 2 * math.pi * f / SR; al = math.sin(w) / (2 * q); b0, b2 = al, -al; a0, a1, a2 = 1 + al, -2 * math.cos(w), 1 - al
    y = np.zeros_like(x); x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        o = (b0 * v + b2 * x2 - a1 * y1 - a2 * y2) / a0; x2, x1 = x1, v; y2, y1 = y1, o; y[i] = o
    return y
def pad(x, d): return np.concatenate([x, np.zeros(max(0, int(SR * d) - len(x)))])[:int(SR * d)]
def sine(f, d, f2=None):
    tt = t(d); ff = f if f2 is None else np.linspace(f, f2, len(tt)); return np.sin(2 * np.pi * np.cumsum(ff) / SR)
def save(name, x, gain=0.9):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    x = np.tanh(x * 1.4) / np.tanh(1.4)
    d = (np.clip(x, -1, 1) * 32000).astype('<i2')
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
def gun(name, d, crack_f, body_lp, thump_f, thump_amt, tail):
    n = noise(d)
    crack = env(hp(n, crack_f), 0.0005, 0.012)
    body = env(lp(n, body_lp), 0.001, 0.05)
    thump = env(sine(thump_f * 1.8, d, thump_f), 0.001, 0.06) * thump_amt
    room = env(lp(noise(d), 900), 0.02, tail) * 0.35
    save(name, crack * 1.0 + body * 1.4 + thump + room)
gun('fal_shot', 0.9, 2200, 1400, 70, 1.6, 0.28)
gun('mp5_shot', 0.5, 3000, 2200, 110, 0.7, 0.12)
gun('glock_shot', 0.6, 3500, 1800, 120, 0.9, 0.16)
# distant / enemy versions: lowpassed
for g in ('fal', 'mp5', 'glock'):
    import wave as W
    w = W.open(f'{OUT}/{g}_shot.wav'); x = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32000.0
    save(f'{g}_shot_far', lp(lp(x, 700), 900), 0.6)
def click(f=4000, d=0.05, dec=0.006): return env(bp(noise(d), f, 3), 0.0003, dec)
save('dry_fire', pad(click(5000, 0.08, 0.004), 0.12), 0.6)
save('mag_out', pad(np.concatenate([click(2500, 0.03), np.zeros(800), env(lp(noise(0.15), 1200), 0.002, 0.04)]), 0.3), 0.6)
save('mag_in', pad(np.concatenate([env(lp(noise(0.04), 1500), 0.001, 0.01), click(3200, 0.06, 0.01), click(2200, 0.05, 0.008)]), 0.25), 0.8)
save('charge', pad(np.concatenate([click(2800, 0.05, 0.008), env(bp(noise(0.08), 1800, 2), 0.005, 0.03), np.zeros(1500), click(3600, 0.07, 0.012), click(2400, 0.05, 0.01)]), 0.4), 0.85)
save('slide_rack', pad(np.concatenate([click(3000, 0.04, 0.006), env(bp(noise(0.05), 2500, 2), 0.003, 0.02), click(4200, 0.06, 0.01)]), 0.25), 0.85)
save('hk_slap', pad(np.concatenate([click(2600, 0.05, 0.008), np.zeros(2200), env(lp(noise(0.06), 2000), 0.0005, 0.012) * 2, click(3800, 0.06, 0.012)]), 0.4), 0.9)
save('switch', pad(np.concatenate([env(lp(noise(0.12), 900), 0.02, 0.04), click(2600, 0.05, 0.01)]), 0.25), 0.5)
hm = env(bp(noise(0.06), 3500, 6), 0.0005, 0.01) + env(sine(2400, 0.06), 0.0005, 0.012) * 0.5
save('hitmarker', pad(hm, 0.08), 0.55)
ding = env(sine(1760, 0.5) + 0.6 * sine(2640, 0.5) + 0.3 * sine(3520, 0.5), 0.001, 0.12)
save('headshot', ding + 0.5 * pad(hm, 0.5), 0.75)
kill = env(sine(220, 0.5, 110), 0.001, 0.08) * 1.2 + env(sine(1320, 0.5) + sine(1980, 0.5) * 0.5, 0.002, 0.09) * 0.6
save('kill', kill, 0.8)
save('hit_body', env(lp(noise(0.15), 700), 0.001, 0.03) + env(sine(140, 0.15, 70), 0.001, 0.03), 0.7)
save('impact', pad(env(hp(noise(0.12), 1500), 0.0005, 0.015) + env(lp(noise(0.12), 600), 0.001, 0.02) * 0.6, 0.15), 0.4)
save('whiz', env(bp(noise(0.25), 2800, 1.5) * np.sin(np.linspace(0, np.pi, int(SR * 0.25))), 0.01, 0.2), 0.45)
for i in range(3):
    st = env(lp(noise(0.12), 900 + i * 200), 0.003, 0.025) + 0.5 * env(bp(noise(0.12), 2600 + i * 300, 2), 0.01, 0.03)
    save(f'step_{i}', st, 0.35)
save('melee', env(lp(noise(0.2), 500), 0.002, 0.04) + env(sine(90, 0.2, 50), 0.001, 0.05), 0.8)
save('hurt', env(lp(noise(0.25), 400), 0.002, 0.06) + env(sine(80, 0.25, 40), 0.001, 0.07), 0.8)
save('ui', pad(env(sine(880, 0.1), 0.001, 0.03) + env(sine(1320, 0.1), 0.02, 0.03), 0.12), 0.4)
save('casing', pad(np.concatenate([click(6000, 0.03, 0.004), np.zeros(1500), click(5200, 0.03, 0.003) * 0.6]), 0.15), 0.25)
rain = lp(noise(4.0), 3000) * 0.5 + hp(lp(noise(4.0), 6000), 1500) * 0.3
fade = np.minimum(1, np.minimum(np.arange(len(rain)), len(rain) - np.arange(len(rain))) / 2000)
save('rain_loop', rain * (0.8 + 0.2 * fade), 0.35)
print(sorted(os.listdir(OUT)))
