import zipfile, glob, sys
fs = ['game.tscn', 'PLAY.bat', 'RANGE.bat', 'FEEL_TEST.bat', 'project.godot'] + glob.glob('scripts/game/*.gd') + ['SOUND.md', 'scripts/game/weapon_audio.res', 'tools/import_weapon_audio.gd', 'tools/check_audio.gd'] + glob.glob('scripts/*.gd') + glob.glob('assets/guns/*') + \
     glob.glob('assets/hud/*') + glob.glob('assets/sfx/*') + glob.glob('assets/env/indoor/*') + glob.glob('tools/*.py') + glob.glob('*.bat') + glob.glob('data/*.json') + glob.glob('assets/kad/*') + glob.glob('shaders/*') + glob.glob('assets/characters/hst_*') + ['assets/characters/characters.json'] + ['DESIGN_DOC.md', 'AF7_PLAN.md', 'AF7_PROGRESS.md', 'PHASE1A_NOTES.md', 'PHILLY_STREETS.md']
out = sys.argv[1]
z = zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED)
for f in sorted(set(fs)): z.write(f)
z.close(); print(out, len(fs))
