"""Tiling environment textures (low-res, nearest-filtered in game). Output: assets/tex/*.png"""
import sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import paint as P
OUT = sys.argv[1] if len(sys.argv) > 1 else 'assets/tex'
os.makedirs(OUT, exist_ok=True)

def brick(name, base, mortar, seed, w=128, h=128, bw=16, bh=6, var=0.12, soot=0.3, paint=None):
    img = P.canvas(w, h, mortar); R = P.rng(seed)
    for row in range(h // bh):
        off = (bw // 2) * (row % 2)
        for col in range(-1, w // bw + 1):
            x0 = col * bw + off; y0 = row * bh
            c = np.array(base) * (1 + R.normal(0, var)) * np.array([1 + R.normal(0, 0.04), 1, 1 + R.normal(0, 0.04)])
            if R.random() < 0.08: c = c * 0.7
            if R.random() < 0.05: c = c * 1.25
            P.rect(img, max(0, x0 + 1), y0 + 1, min(w, x0 + bw), y0 + bh, c)
    P.noise(img, (0, 0, w, h), 0.035, seed + 1)
    P.noise(img, (0, 0, w, h), 0.06, seed + 2, cell=12, octaves=2)
    # soot streaks / grime from top
    n = P.value_noise(w, h, 8, seed + 3)
    streak = P.value_noise(w, 1, 4, seed + 4)[0]
    img *= (1 - soot * (0.4 * n + 0.6 * streak[None, :] * np.linspace(1, 0.3, h)[:, None]))[..., None]
    if paint is not None:
        m = P.value_noise(w, h, 10, seed + 5) > 0.45
        img[m] = img[m] * 0.4 + np.array(paint) * 0.6
    P.save(img, os.path.join(OUT, name + '.png'))

def asphalt(name, seed, w=128, h=128, base=(0.16, 0.16, 0.17), cracks=12, patch=True):
    img = P.canvas(w, h, base); R = P.rng(seed)
    P.noise(img, (0, 0, w, h), 0.05, seed)
    P.noise(img, (0, 0, w, h), 0.05, seed + 1, cell=10, octaves=3)
    if patch:
        for i in range(3):
            x, y = R.integers(0, w - 40), R.integers(0, h - 30)
            P.rect(img, x, y, x + R.integers(16, 40), y + R.integers(10, 30), np.array(base) * 0.78)
    for i in range(cracks):
        x, y = R.integers(0, w), R.integers(0, h)
        for k in range(R.integers(8, 30)):
            x = (x + R.integers(-1, 2)) % w; y = (y + R.integers(0, 2)) % h
            img[y, x] = img[y, x] * 0.45
    # wet puddle mask darker/smoother
    m = P.value_noise(w, h, 16, seed + 7, 2) > 0.62
    img[m] = img[m] * 0.72 + np.array([0.02, 0.02, 0.03])
    P.save(img, os.path.join(OUT, name + '.png'))
    P.save(np.dstack([m.astype(np.float32)] * 3), os.path.join(OUT, name + '_wet.png'))

def concrete(name, seed, base=(0.36, 0.35, 0.33), w=64, h=64, slab=32):
    img = P.canvas(w, h, base)
    P.noise(img, (0, 0, w, h), 0.04, seed); P.noise(img, (0, 0, w, h), 0.06, seed + 1, cell=8, octaves=2)
    for k in range(0, w, slab): P.vline(img, k, 0, h, np.array(base) * 0.55)
    for k in range(0, h, slab): P.hline(img, 0, w, k, np.array(base) * 0.55)
    P.save(img, os.path.join(OUT, name + '.png'))

def cobble(name, seed, w=128, h=128):
    img = P.canvas(w, h, (0.08, 0.08, 0.08)); R = P.rng(seed)
    for row in range(h // 8):
        off = 5 * (row % 2)
        for col in range(-1, w // 10 + 1):
            c = np.array((0.26, 0.25, 0.24)) * (1 + R.normal(0, 0.15))
            x0 = col * 10 + off; y0 = row * 8
            P.rect(img, max(0, x0 + 1), y0 + 1, min(w, x0 + 9), y0 + 7, c)
            P.rect(img, max(0, x0 + 2), y0 + 1, min(w, x0 + 8), y0 + 2, c * 1.25)
    P.noise(img, (0, 0, w, h), 0.04, seed + 1)
    P.save(img, os.path.join(OUT, name + '.png'))

if __name__ == '__main__':
    brick('brick_red', (0.42, 0.20, 0.14), (0.30, 0.28, 0.25), 1)
    brick('brick_brown', (0.33, 0.21, 0.15), (0.27, 0.25, 0.22), 2)
    brick('brick_dark', (0.25, 0.15, 0.12), (0.22, 0.2, 0.18), 3, soot=0.45)
    brick('brick_painted', (0.40, 0.21, 0.15), (0.3, 0.28, 0.25), 4, paint=(0.42, 0.42, 0.40))
    asphalt('asphalt', 5)
    asphalt('asphalt_lane', 6, cracks=6, patch=False)
    concrete('sidewalk', 7)
    concrete('concrete', 8, base=(0.40, 0.39, 0.37), slab=64)
    cobble('cobble', 9)
    print('textures ok')
