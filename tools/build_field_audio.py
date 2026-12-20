"""Build the loose PCM sound bank. See SOUND.md for sources and directory layout."""
from functools import lru_cache
import argparse
from pathlib import Path
import subprocess
import tempfile
import wave
import json

import numpy as np
from scipy import signal

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('sources', type=Path)

args = parser.parse_args()
out = Path('assets/sfx')
out.mkdir(parents=True, exist_ok=True)
shots_dir = tempfile.TemporaryDirectory()
SR = 44100
rng = np.random.default_rng(50281)
bank = {}


def frames(sec):
    return int(round(sec * SR))


def time(sec):
    return np.arange(frames(sec)) / SR


def norm(a):
    return a / max(1.e-6, abs(a).max())


def fade(a, attack=.00045, tail=.04):
    x = a.copy()
    i, j = min(len(a), frames(attack)), min(len(a), frames(tail))
    if i:
        x[:i] *= np.linspace(0, 1, i)
    if j:
        x[-j:] *= np.linspace(1, 0, j)
    return x


def filt(a, low=38, high=17000):
    return signal.sosfilt(signal.butter(2, [low, high], 'bandpass', fs=SR, output='sos'), a)


@lru_cache(None)
def read(group, name, channels=1):
    path = args.sources / group / name
    data = subprocess.check_output(['ffmpeg', '-v', 'error', '-threads', '1', '-i', str(path),
                                    '-ac', str(channels), '-ar', str(SR), '-f', 'f32le', '-'])
    return np.frombuffer(data, '<f4').astype(float).reshape(-1, channels).T


def take(group, name, speed=1., length=1., start=0., low=55, high=16000, threshold=.055):
    a = read(group, name)[0, frames(start):frames(start + length * min(1., speed) + .02)]
    a = filt(a, low, high)
    onset = np.flatnonzero(abs(a) > abs(a).max() * threshold)[0]
    a = a[max(0, onset - frames(.0025)):]
    if speed != 1.:
        a = signal.resample_poly(a, 100, round(100 * speed))
    return norm(fade(a[:frames(length)], tail=min(.042, length * .27)))


def prop(name, *args, **kwargs):
    return take('100-cc0-sfx', name + '.ogg', *args, **kwargs)


def kit(name, *args, **kwargs):
    return take('50-rpg-sound-effects', name + '.ogg', *args, **kwargs)


def mix(sec, *layers):
    a = np.zeros(frames(sec))
    for delay, gain, clip in layers:
        j = frames(delay)
        size = min(len(a) - j, len(clip))
        if size > 0:
            a[j:j+size] += gain * clip[:size]
    return a


def air(sec, low, high, decay, attack=.001):
    t = time(sec)
    a = filt(rng.normal(size=len(t)), low, high)
    return norm(a * np.exp(-t / decay) * (1 - np.exp(-t / attack)))


def weight(hz, end, decay):
    t = time(decay * 7)
    phase = end * t + (hz - end) * .016 * (1 - np.exp(-t / .016))
    return np.sin(2 * np.pi * phase) * np.exp(-t / decay)


def street(clip, sec, wet=.35):
    # Distinct bounce off the opposite facade, then scattered reflections down the block.
    t = time(sec)
    ir = rng.normal(size=len(t)) * np.exp(-6*t/sec) * np.clip((t-.035)/.03, 0, 1)
    ir /= np.linalg.norm(ir)
    for delay, gain in [(.028, .64), (.063, -.43), (.109, .37), (.172, .22)]:
        ir[frames(delay*rng.uniform(.92, 1.1))] += gain
    tail = signal.fftconvolve(filt(clip, 84, 4150), ir)[:len(t)]
    return mix(sec, (0, 1, clip), (0, wet, tail))


def emit(name, a, db=-4., drive=1.5, loop=False):
    bank[name] = bank.get(name, 0) + 1
    filename = name + ('_%d' % bank[name] if bank[name] > 1 else '') + '.wav'
    a = np.atleast_2d(a)
    if not loop:
        a = np.array([fade(filt(x, 32), .00035, min(.065, .17*len(x)/SR)) for x in a])
    a = norm(np.tanh(norm(a) * drive)) * 10**(db/20)
    assert np.isfinite(a).all() and a.std() > .0004, filename
    folder = Path(shots_dir.name) if '_shot' in name or name.endswith('_quiet') else out
    with wave.open(str(folder / filename), 'wb') as f:
        f.setparams((len(a), 2, SR, 0, 'NONE', 'PCM'))
        f.writeframes(np.round(a.T * 32767).astype('<i2').tobytes())


# Separate the transients in the range recordings BEFORE pitching them.
shots = {'pistol': ('22%20Pistol', [.14, .59, .95, 1.39, 1.74]),
         'magnum': ('22%20Magnum', [.23, .93, 1.66]),
         'powder': ('Black%20Powder', [.14, .84, 1.55, 2.26, 2.94, 3.50]),
         'crack': ('Unkown', [.26, 2.31, 3.69, 4.86])}


def report(kind, i, speed=1., secs=.3, high=16500):
    name, times = shots[kind]
    return take('gunshots', name + '.wav', speed, secs, times[i % len(times)] - .025,
                low=65, high=high, threshold=.13)


def mechanism(name, start, length, pitch=1.):
    return take('gun-reload-sounds', name + '.wav', pitch, length, start, low=150)


slide = mechanism('shotguncock_0', .19, .17, 1.16)
bolt = mechanism('assaultriflereload1_0', 1.22, .23, .93)
latch = mechanism('gunreload1', 1.21, .24, 1.02)
# Isolate each shot before adding any reflections. The second shot in a pair
# has a clean decay. Use the same tail on the first to avoid a double report.
def pair(filename, first, second, length, decay_start):
    raw = read('gdc', filename)[0]
    margin = .003
    size = frames(length)
    x = raw[frames(first-margin):][:size].copy()
    y = raw[frames(second-margin):][:size].copy()
    j, k = frames(decay_start-.034), frames(decay_start)
    w = np.linspace(0, np.pi/2, k-j)
    x[j:k] = x[j:k]*np.cos(w) + y[j:k]*np.sin(w)
    x[k:] = y[k:]
    return [norm(fade(filt(s, 47, 19000), .00045, .116)) for s in (x, y)]


near = {
    'fal': pair('FN_FAL_7.62x51mm_1.5m_behind_right_clean_2_shots.wav', .090, .374, .88, .254),
    'mp5': pair('HK_MP5_9mm_2m_behind_clean_Double_shots_x_1.wav', .093, .299, .59, .184),
    'glock': [take('freesound', 'g17info.mp3', 1., .63, p-.025, 68, 16200, .18)
              for p in (7.228, 10.148, 19.184, 23.592)]
}
far = {
    'fal': pair('FN_FAL_7.62x51mm_25m_in_front_Holophone_Ls_clean_2_shots.wav', .094, .378, 1.25, .252),
    'mp5': pair('HK_MP5_9mm_75m_behind_Schoeps_A_clean_Double_shots_x_1.wav', .215, .419, 1.17, .178),
    'glock': [norm(filt(clip, 90, 2260)) for clip in near['glock']]
}
# These are hybrid suppressed mixes. Use a recorded 9 mm suppressed P226
# pressure pulse and the original weapon's attack, action and return.
nine = [take('freesound', '828790.mp3', 1., .52, p, 58, 14500, .12) for p in (0., .743, 1.45)]
glock_slide = take('freesound', 'g17reload.mp3', 1., .15, 3.48)
for gun, db, sec in [('fal', -1.4, 1.03), ('mp5', -3.2, .71), ('glock', -2.8, .79)]:
    for i in range(4):
        shot = near[gun][i % len(near[gun])]
        # Alternate street reflections, preserve the recorded attack and pitch.
        emit(gun + '_shot', street(shot, sec, .21 if i < 2 else .32), db, 2.15)
        if i < 2:
            emit(gun + '_shot_far', street(far[gun][i], 1.31, .19), db-3, 1.67)
        if gun == 'fal':
            continue
        is_mp5 = gun == 'mp5'
        action = norm(fade(filt(shot[frames(.026):frames(.111)], 980, 14100), .002, .015))
        source = norm(fade(filt(shot[:frames(.128)], 90, 1740 if is_mp5 else 2420), .0004, .052))
        pressure = nine[i % len(nine)]
        quiet = mix(.46, (0, .93, source), (.001, .79 if is_mp5 else .94, pressure),
                    (.026, .31, action), (.054 if is_mp5 else .068, .24, action if is_mp5 else glock_slide))
        emit(gun + '_quiet', street(quiet, .51, .105), -3.3, 1.87)

# One sample per animation event. Leave the timing of the stages to the weapon animation.
for i, speed in enumerate([.96, 1.07]):
    fabric = kit('clothBelt' + ('2' if i else ''), speed, .34)
    emit('dry_fire', mix(.14, (0, .84, latch), (.012, .4, kit('metalClick', 1.27))), -10)
    emit('switch', mix(.51, (0, 1, fabric), (.064, .55, kit('handleSmallLeather', speed)),
                       (.173, .56, bolt)), -10)
    emit('mag_out', mix(.42, (0, .54, kit('metalClick', speed)),
                        (.027, 1, mechanism('gunreload1', .015, .33, speed)), (.035, .47, fabric)), -6)
    emit('mag_in', mix(.4, (0, .39, fabric), (.039, .96, mechanism('assaultriflereload1_0', .98, .185, speed)),
                       (.066, .52, weight(268, 121, .019)), (.078, .49, latch)), -5)
    emit('charge', mix(.48, (0, .88, mechanism('shotguncock_0', .01, .42, .9*speed)),
                       (.17, .68, bolt)), -5)
    emit('hk_slap', mix(.31, (0, .65, prop('hit_02', speed, .14)),
                        (.017, .94, bolt), (.078, .56, slide)), -4)
    emit('glock_mag_out', take('freesound', 'g17reload.mp3', speed, .33, [1.69, 5.205][i]), -6)
    emit('glock_mag_in', take('freesound', 'g17reload.mp3', speed, .3, [3.125, 6.02][i]), -5)
    emit('slide_rack', mix(.34, (0, .75, take('freesound', 'g17reload.mp3', speed, .14, 8.186)),
                           (.092, .94, glock_slide), (.106, .25, latch)), -5)
    emit('frag_pin', mix(.47, (0, .61, fabric), (.026, .83, kit('metalLatch', speed)),
                         (.13, .52, kit('handleCoins', 1.35, .22))), -7)
    emit('frag_bounce', mix(.34, (0, .74, prop('metal_02', speed*.72, .27)),
                            (0, .6, weight(345, 95, .036)), (.011, .44, kit('metalClick'))), -6)

for i in range(3):
    splinters = prop('wooden_0%d' % (i+1), .9, .34)
    clink = prop('metal_0%d' % (i+1), 1.41, .25)
    grit = prop('glass_0%d' % (i+1), 1.23, .26)
    thud = prop('hit_0%d' % (i+1), .82, .19)
    bright = kit('metalClick', 1.39, .115)
    emit('casing', mix(.48, (0, .73, clink), (.004, .45, bright),
                       (.126+i*.016, .43, clink), (.236+i*.019, .21, bright)), -14)
    emit('impact', mix(.36, (0, 1, thud), (0, .43, air(.11, 620, 11300, .014)),
                       (.021, .54, grit), (.064, .32, splinters)), -5)
    emit('impact_metal', mix(.53, (0, .62, thud), (0, .94, clink),
                             (.008, .44, prop('metal_0%d' % (i+5), .91, .47))), -6)
    emit('impact_wood', mix(.39, (0, 1., splinters), (.009, .79, thud),
                            (.018, .37, kit('chop', 1.19, .24))), -5)
    emit('hit_body', mix(.29, (0, .95, thud), (.001, .62, weight(194, 74, .039)),
                         (.011, .54, kit('dropLeather', 1.15, .26))), -6)
    t = time(.29)
    passing = np.sin(2*np.pi*(t*630 + (42+i*8)*(1-np.exp(-t/.032)))) * np.exp(-t/.048)
    emit('whiz', mix(.32, (0, .69, air(.1, 900, 12000, .006)),
                     (0, .21, passing), (.004, 1, air(.27, 270, 4600, .041, .011))), -6)
    emit('door_kick', street(mix(.68, (0, 1., prop('slam_0%d' % (i+1), .83, .59)),
                                 (0, .68, weight(164, 58, .082)), (.014, .85, splinters),
                                 (.079, .57, kit('doorClose_2', .84)), (.217, .24, grit)), .87, .24), -4, 2)
    emit('door_creak', mix(1.16, (0, .59, kit('metalLatch', .92)),
                           (.052, .78, kit('doorOpen_1', .84)), (.105, .79, kit('creak%d' % (i+1), .83))), -7)
    emit('dog_bark', street(take('dog-sounds', 'Dog Bark %d.wav' % (i+1), .83), .73, .25), -7)
    # Use only the low, continuous passages between barks.
    emit('dog_growl', take('dog-sounds', 'Dog 1.wav', .81, 1.05, [1.86, 3., 4.36][i], high=4800), -9)
    emit('melee', mix(.37, (0, 1., kit('cloth%d' % (i+1), 1.09)),
                      (.029, .69, air(.27, 95, 2800, .057, .039)), (.112, .82, thud)), -6)
    emit('hurt', mix(.44, (0, .93, thud), (0, .81, weight(176, 54, .084)),
                     (.016, .64, kit('cloth%d' % (i+1), .69, .4)),
                     (.026, .31, air(.37, 340, 1800, .14, .059))), -5)

for i in range(5):
    boot = kit('footstep0%d' % (i+1), rng.uniform(.81, 1.02), .32)
    toe = kit('footstep0%d' % (i+5), 1.07, .18)
    gear = kit('cloth%d' % (i%4+1), 1.02, .32)
    base = [(0, .85, boot), (.002, .51, weight(118+i*8, 74, .036)),
            (rng.uniform(.044, .086), .36, toe), (.013, .22, gear)]
    wood = prop('wooden_0%d' % (i%3+1), .72, .24, high=3800)
    emit('step_street', mix(.38, *base, (.017, .21, air(.21, 3700, 14800, .068))), -10)
    emit('step_wet', mix(.38, *base, (.026, .38, prop('splash_0%d' % (i%2+1), 1.52, .25))), -10)
    emit('step_wood', mix(.42, *base, (0, .62, wood), (.025, .17, kit('creak1', 1.42, .32))), -10)
    emit('step_metal', mix(.41, *base, (.003, .54, prop('metal_0%d' % (i+1), .73, .37, high=6000))), -10)
    if i < 2:
        emit('land', mix(.5, (0, .9, boot), (.068, .83, toe), (.005, .67, weight(148, 51, .066)),
                         (.023, .72, kit('clothBelt', .88, .46))), -7)

# Feedback cues are close, brief and quiet to avoid masking the next shot.
emit('ui', kit('metalClick', 1.19, .105), -13)
emit('hitmarker', mix(.13, (0, .79, kit('chop', 1.44)), (.009, .65, latch)), -10)
emit('headshot', mix(.21, (0, 1., kit('chop')), (.005, .6, prop('metal_02', 1.24))), -8)
emit('kill', mix(.25, (0, .66, weight(166, 63, .043)), (0, .92, kit('bookClose', .76))), -9)
for name, pitch, decay in [('breach_boom', .76, .27), ('grenade_boom', 1.05, .19)]:
    for i in range(2):
        debris = [(rng.uniform(.11, .82), rng.uniform(.065, .19), prop(
            ('glass' if k%2 else 'wooden')+'_0%d' % (k%3+1), rng.uniform(.77, 1.4), .33))
            for k in range(9)]
        blast = mix(1.69, (0, 1., prop('explosion', pitch, 1.63)), (0, .94, report('powder', i, pitch)),
                    (.005, .87, air(1.43, 40, 316, decay)), (0, .56, weight(127, 48, .113)), *debris)
        emit(name, street(blast, 2.24, .55), -2.5, 2.38)
t = time(1.27)
emit('flashbang', mix(1.32, (0, .97, report('magnum', 2)), (0, .66, air(.36, 146, 13000, .047)),
                      (.036, .021, np.sin(2*np.pi*2680*t)*np.exp(-t/.37))), -4, 2.1)


def looped(x, duration, overlap=1.):
    n = frames(duration)
    a = x[:n].copy()
    w = np.linspace(0, np.pi/2, frames(overlap))
    a[:len(w)] = x[n:n+len(w)] * np.cos(w) + a[:len(w)] * np.sin(w)
    return a


def bed(x, duration, hi):
    return looped(filt(x, 54, hi), duration)


rain = read('rain-loopable', '1.ogg', 2)
emit('rain_loop', np.stack([bed(channel, 14, 13500) for channel in rain]), -4, 1.56, True)
# Uncorrelated tire wash, passing engine harmonics and low distant traffic.
t = time(20)
motor = np.cumsum(81 - 11*np.tanh((t-7.8)*1.28)) * (2*np.pi/SR)
engine = sum(np.sin(motor*k)/k for k in (1, 2, 3, 5, 6))
city = []
for side in (-1, 1):
    env = 1 / (1 + ((t-7.8-.64*side)/2.)**2)
    wash = norm(filt(rng.normal(size=len(t)), 211, 2300))
    distant = norm(filt(rng.normal(size=len(t)), 59, 405))
    city.append(bed(distant + env * (wash*.91 + engine*.16) + .19*wash, 19, 3300))
emit('city_loop', np.stack(city), -5, 1.26, True)
t = time(3.5)
emit('tv_hum', looped(.37*np.sin(t*377) + .15*np.sin(t*754) +
                     norm(filt(rng.normal(size=len(t)), 300, 6800)), 2.5), -13, 1.1, True)
# A short elevated rail pass. The gameplay node follows the mapped track.
t = time(8.9)
wheels = []
for i in range(10):
    for offset in (0, .113):
        wheels.append((.78+i*.729+offset, rng.uniform(.29, .58),
                       prop('metal_0%d' % (1+i%3), rng.uniform(.46, .62), .36, high=3900)))
track = mix(8.9, *wheels)
track += .67*norm(filt(rng.normal(size=len(t)), 46, 196))
track += .31*norm(filt(rng.normal(size=len(t)), 317, 3100))
track += .043*np.sin(2*np.pi*953*t + 9*np.sin(6*t))*np.exp(-((t-5.4)/.73)**2)
emit('rail_pass', fade(track, 2.1, 2.3), -4)
subprocess.run(['godot', '--headless', '--script', 'tools/import_weapon_audio.gd', '--',
                shots_dir.name, 'res://scripts/game/weapon_audio.res'], check=True)
shots_dir.cleanup()
(out/'bank.json').write_text(json.dumps(bank, sort_keys=True, indent=2)+'\n')
print('%d events, %d takes' % (len(bank), sum(bank.values())))
