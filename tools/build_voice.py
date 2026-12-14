"""1D voice pack -> data/voice_lines.json + assets/voice/<voice>/<category>/<NNN>.mp3 (mono 22 kHz 56 kbps).
Source: voice_pack_src/dialogue_manifest.json (459 clips = 153 lines x 3 voices, 11 categories)."""
import json, os, subprocess, sys
SRC = 'voice_pack_src'; OUT = 'assets/voice'
m = json.load(open(os.path.join(SRC, 'dialogue_manifest.json')))
cats = {}
def clean(t):
    return t.replace('\u2019', "'").replace('\u2018', "'").replace('\u201c', '"').replace('\u201d', '"').replace('\u2014', ' - ').replace('\u2013', '-').replace('\u2026', '...')
for c in m['clips']:
    cat = c['category']; lid = int(c['line_id']); v = c['voice_id']
    lst = cats.setdefault(cat, {})
    e = lst.setdefault(lid, {"id": lid, "text": clean(c['text']), "dur": {}})
    e['dur'][v] = round(float(c['duration_seconds']), 2)
    src = os.path.join(SRC, c['mp3']); dst = os.path.join(OUT, v, cat, '%03d.mp3' % lid)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if not os.path.exists(dst):
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', src, '-ac', '1', '-ar', '22050', '-b:a', '56k', dst], check=True)
out = {"voices": sorted(m['voices']), "cats": {k: [cats[k][i] for i in sorted(cats[k])] for k in sorted(cats)}}
json.dump(out, open('data/voice_lines.json', 'w'), indent=0, ensure_ascii=True)
print({k: len(v) for k, v in out['cats'].items()}, sum(len(v) for v in out['cats'].values()))
