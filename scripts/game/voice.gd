## AF-7 1D: the user's voice pack (voice_pack_src -> assets/voice, data/voice_lines.json: 153 lines x 3 voices, 11 categories).
## Every resident keeps one voice for life (voice_01 deep / voice_02 / voice_03; women play through the "VoiceF" bus, a
## pitch shift that keeps the tempo, because the pack has no female voice). Lines play positionally from the speaker with a
## subtitle (speaker + text). One line at a time in earshot; recently used lines are not repeated.
extends RefCounted

const CATS := {
	"complaints": "01_neighborhood_complaints", "slang": "02_philadelphia_slang_and_humor", "politics": "03_political_complaints",
	"septa": "04_septa_and_transportation", "cartel": "05_cartel_occupation_dialogue", "afflicted": "06_reactions_to_afflicted_npcs",
	"player": "07_reactions_to_the_player", "combat": "08_combat_reactions", "eagles": "09_eagles_and_philadelphia_sports",
	"everyday": "10_random_everyday_conversations", "liberation": "11_immediately_after_block_liberation"}
const HEAR := 16.0          # subtitles + audio only within this range of the player
var lines := {}             # cat -> [{id, text, dur{voice: s}}]
var recent := {}            # cat -> [ids]
var cache := {}             # path -> AudioStream
var cache_order: Array = []
var busy_until := 0.0       # one conversation line at a time in earshot
var clock := 0.0
var played := 0
var played_by_cat := {}
var missing := 0
var log_lines: Array = []   # [t, speaker, voice, cat, id] (test hook / CONTEXT)

func _init() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(preload("res://scripts/assets.gd").res_or_exe("data/voice_lines.json")))
	if d == null: push_warning("voice: data/voice_lines.json missing"); return
	for k in CATS:
		lines[k] = d.cats.get(CATS[k], [])
	preload("res://scripts/game/settings.gd").ensure_buses()     # Voice + VoiceF (pitch shift, sends to Voice)

func tick(dt: float) -> void:
	clock += dt

func free_now() -> bool:
	return clock >= busy_until

func _stream(path: String) -> AudioStream:
	if cache.has(path): return cache[path]
	if not FileAccess.file_exists(path): missing += 1; return null
	var s := AudioStreamMP3.new()
	s.data = FileAccess.get_file_as_bytes(path)
	cache[path] = s; cache_order.append(path)
	if cache_order.size() > 48: cache.erase(cache_order.pop_front())
	return s

func pick(cat: String) -> Dictionary:
	var a: Array = lines.get(cat, [])
	if a.is_empty(): return {}
	var rc: Array = recent.get(cat, [])
	var pool := a.filter(func(e): return not rc.has(int(e.id)))
	if pool.is_empty(): rc.clear(); pool = a
	var e: Dictionary = pool[randi() % pool.size()]
	rc.append(int(e.id))
	if rc.size() > maxi(3, a.size() * 2 / 3): rc.pop_front()
	recent[cat] = rc
	return e

## n: civ.gd (has .voice, .female, .vpitch, .speaker, .vplayer). Returns the line length in s (0 = nothing played).
func speak(n, cat: String, hud, urgent := false) -> float:
	if not urgent and not free_now(): return 0.0
	var e := pick(cat)
	if e.is_empty(): return 0.0
	var path: String = preload("res://scripts/assets.gd").res_or_exe("assets/voice/%s/%s/%03d.mp3" % [n.voice, CATS[cat], int(e.id)])
	var s := _stream(path)
	var dur: float = float(e.dur.get(n.voice, 2.5))
	if s:
		var p: AudioStreamPlayer3D = n.vplayer
		if p == null:
			p = AudioStreamPlayer3D.new(); p.unit_size = 6.0; p.max_distance = HEAR + 8.0; p.max_db = 4.0
			p.position = Vector3(0, 1.6, 0); n.add_child(p); n.vplayer = p
		p.bus = "VoiceF" if n.female else "Voice"
		# Keep the Voice slider and the speaker's pitch even across a wall.
		var pos: Vector3 = p.global_position
		var muffled: bool = n.L.audio.obstructed(pos, n.L.audio.listener.distance_to(pos))
		p.attenuation_filter_cutoff_hz = 1850.0 if muffled else 8200.0
		p.volume_db = -8.0 if muffled else 0.0
		p.pitch_scale = n.vpitch
		p.stream = s; p.play()
	busy_until = clock + dur / n.vpitch + 0.7
	if hud: hud.subtitle(n.speaker, String(e.text), dur / n.vpitch + 0.6)
	played += 1
	played_by_cat[cat] = played_by_cat.get(cat, 0) + 1
	if log_lines.size() < 400: log_lines.append([snappedf(clock, 0.1), n.speaker, n.voice, cat, int(e.id)])
	return dur / n.vpitch
