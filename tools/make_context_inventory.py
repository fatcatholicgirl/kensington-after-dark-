"""Generates the COMPLETE INVENTORY section of CONTEXT.md (script-made, not by hand).
usage: python3 tools/make_context_inventory.py > /tmp/inventory.md   (run from the project root)"""
import os, re, sys, json
ROOT = '.'
UPL = '/workspace/uploads/ute_v2_assets'
SKIP_EXT = ('.import', '.uid', '.pyc')
SRC_EXT = ('.gd', '.gdshader', '.tscn', '.tres', '.py', '.bat', '.godot', '.cfg')
DATA_DESC = {
 'data/world.json': 'open-world map data v3: REGION/bounds + border names, 72 blocks (id/tier/district/kind/polys), El + el_inside, stations, streets, mouths, spawn, walk routes, POIs (build_world_osm.py + build_philly.py)',
 'data/world_layout.json': 'open-world 96 m chunk layout: MultiMesh instances (houses, props, decals, graffiti, lamps) + collision boxes per chunk (build_philly.py)',
 'data/osm_kensington.json': 'OpenStreetMap extract (ODbL): 840 street/subway ways + El station nodes for Clearfield/Tioga/G/Frankford',
 'data/facades.json': 'facade atlas variant table (32 cells: rowhouses, abandoned, storefront types) from make_facades.py',
}
KEY = [  # (regex on path, description)
 (r'assets/guns/fn_fal\.glb$', 'FN FAL rifle model (low-poly, ref-styled)'), (r'assets/guns/mp5\.glb$', 'MP5 SMG model'),
 (r'assets/guns/glock17?\.glb$', 'Glock 17 pistol model'), (r'assets/characters/.*\.glb$', 'character model (17-bone char_rig)'),
 (r'assets/kad/facades\.png$', '8x4 rowhouse/storefront facade atlas (grime, dim windows, store signs)'),
 (r'assets/kad/decals\.png$', 'ground decal atlas 4x2: litter, cracks, pothole, puddle, oil, soot, patch, leaves'),
 (r'assets/kad/graffiti_atlas\.png$', 'graffiti tag atlas 3x2'), (r'assets/kad/steam\.png$', 'manhole steam card'),
 (r'assets/kad/awning_', 'awning colour texture'), (r'assets/env/indoor/', 'raid interior asset (indoor atlas)'),
 (r'assets/env/tile_', 'tiling environment texture'), (r'assets/env/.*_atlas\.png$', 'env model atlas texture'),
 (r'assets/env/rh_', 'rowhouse/street kit model or texture'), (r'assets/env/veh_', 'vehicle model'),
 (r'assets/env/el_', 'El (elevated train) structure piece'), (r'assets/sfx/', 'sound effect (rendered by build_field_audio.py)'),
 (r'assets/hud/', 'HUD art (icons/portraits/panels)'), (r'assets/tex/graffiti_', 'graffiti source texture'),
 (r'reference/map_kensington_blocks', 'user map reference (blocks, El, stations)'), (r'reference/gun_ref_', 'user gun photo reference'),
 (r'reference/sheet_', 'user concept/character sheet'), (r'reference/target_shot', 'user target look screenshot'),
 (r'kensington_0\d|kensington_07_hud', 'Phase 1A.3 screenshot'), (r'kensington_compare', '1A.2 vs 1A.3 comparison'),
 (r'phillystreet_', 'Phase 1A.2 screenshot'), (r'street_0\d', 'Phase 1A screenshot'), (r'fluid_|filmstrip_', 'c13 fluid-motion clip/filmstrip'),
 (r'widescreen_', 'AF-6 16:9 screenshot'), (r'raid', 'AF-5 raid deliverable'), (r'weapons?_', 'weapons deliverable'),
 (r'perf13', '1A.3 PC perf JSON'), (r'_READY\.txt$', 'phase readiness note'), (r'\.md$', 'project document'),
]
def size(n):
    for u in ['B', 'KB', 'MB', 'GB']:
        if n < 1024: return f'{n:.0f} {u}' if u == 'B' else f'{n:.1f} {u}'
        n /= 1024
def purpose(p):
    try: lines = open(p, encoding='utf-8', errors='replace').read().splitlines()[:12]
    except Exception: return ''
    for l in lines:
        s = l.strip()
        if p.endswith('.bat'):
            if s.lower().startswith('rem '): return s[4:]
            m = re.search(r'--mode=(\w+)', s)
            if m: return f'launcher: game.tscn --mode={m.group(1)}' + (' (fullscreen)' if '--fullscreen' in s else '')
            m = re.search(r'--shots=(\w+)', s)
            if m: return f'renders --shots={m.group(1)} contact sheets'
            continue
        if p.endswith('.tscn') or p.endswith('.tres'):
            m = re.search(r'script.*path="([^"]+)"', open(p).read())
            return 'scene' + (f' (script {m.group(1)})' if m else '')
        if p.endswith('project.godot'): return 'Godot project settings (Compatibility/GL, 1280x720 window, stretch keep)'
        for pre in ('##', '//', '#', '"""', "'''"):
            if s.startswith(pre) and len(s) > len(pre) + 3 and not s.startswith('#!'):
                return s[len(pre):].strip().strip('"\'')[:160]
    return ''
def desc(p):
    if p in DATA_DESC: return DATA_DESC[p]
    for rx, d in KEY:
        if re.search(rx, p): return d
    return ''
def walk(base, rel_to):
    out = []
    for dp, dn, fn in os.walk(base):
        dn[:] = sorted(d for d in dn if d not in ('__pycache__', '.godot', '.git'))
        for f in sorted(fn):
            if f.endswith(SKIP_EXT): continue
            p = os.path.join(dp, f)
            out.append((os.path.relpath(p, rel_to), os.path.getsize(p)))
    return out
allf = walk(ROOT, ROOT)
src = [(p, s) for p, s in allf if (p.endswith(SRC_EXT) and not p.startswith(('backups', 'shots'))) or (p.startswith('data/') and p.endswith('.json'))]
print('### 4a. Game source files (generated)\n')
print('| path | size | purpose |\n|---|---|---|')
for p, s in src:
    d = DATA_DESC.get(p) or purpose(p)
    print(f'| `{p}` | {size(s)} | {d.replace("|", "/")} |')
srcset = {p for p, _ in src}
rest = [(p, s) for p, s in allf if p not in srcset]
def grouped(title, items, prefix=''):
    print(f'\n### {title}\n')
    groups = {}
    for p, s in items: groups.setdefault(os.path.dirname(p) or '.', []).append((p, s))
    for g in sorted(groups):
        it = groups[g]
        print(f'\n**{prefix}{g}/** — {len(it)} files, {size(sum(s for _, s in it))}\n')
        for p, s in it:
            d = desc(p)
            print(f'- `{prefix}{p}` {size(s)}' + (f' — {d}' if d else ''))
grouped('4b. Project assets, docs, shots and backups (E:\\UnderTheEl_v2 = /workspace/ute_v2) (generated)', rest)
if os.path.isdir(UPL):
    grouped('4c. Uploads folder deliverables (/workspace/uploads/ute_v2_assets = E:\\UnderTheEl_v2\\uploads_ute_v2_assets) (generated)', walk(UPL, UPL), 'uploads/')
tot = len(allf) + (len(walk(UPL, UPL)) if os.path.isdir(UPL) else 0)
print(f'\n_Inventory: {len(src)} source files, {len(rest)} project asset/doc/shot/backup files, {tot} files total (excl. .import/.uid caches)._')
