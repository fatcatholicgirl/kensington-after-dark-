## Loose PCM takes, pooled positional players and listener-relative acoustics.
extends Node

const SETTINGS = preload("res://scripts/game/settings.gd")
const DRY = ["hitmarker", "headshot", "kill", "hurt", "ui"]
var streams := {}  # first takes also used by the volume sliders
var takes := {}
var previous := {}
var random := RandomNumberGenerator.new()
var pool3d: Array[AudioStreamPlayer3D] = []
var pool2d: Array[AudioStreamPlayer] = []
var muted := false
var level
var listener := Vector3.ZERO
var indoors := false
var room_bus := "SFX"
var rain: AudioStreamPlayer
var city: AudioStreamPlayer
var rain_db := -14.0
var rail: Array[AudioStreamPlayer3D] = []
var update_in := 0.0
var impact_cooldown := 0.0
var casing_cooldown := 0.0

func _ready() -> void:
	level = get_parent()
	SETTINGS.ensure_buses()
	var dir := ProjectSettings.globalize_path("res://assets/sfx")
	if not FileAccess.file_exists(dir.path_join("bank.json")):
		dir = OS.get_executable_path().get_base_dir().path_join("assets/sfx")
	var bank = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("bank.json")))
	if not bank is Dictionary:
		push_error("Missing sound bank in " + dir)
		return
	var shots: Dictionary = preload("res://scripts/game/weapon_audio.res").get_meta("shots")
	var count := 0
	var missing := PackedStringArray()
	for key in bank:
		var clips: Array[AudioStreamWAV] = []
		for i in int(bank[key]):
			var file: String = key + ("_%d" % (i + 1) if i else "") + ".wav"
			var clip: AudioStreamWAV = shots.get(file)
			if not clip: clip = AudioStreamWAV.load_from_file(dir.path_join(file))
			if not clip:
				missing.append(file)
				continue
			if key.ends_with("_loop") or key == "tv_hum":
				clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
				clip.loop_end = roundi(clip.get_length() * clip.mix_rate)
			clips.append(clip)
			count += 1
		if not clips.is_empty():
			takes[key] = clips
			streams[key] = clips[0]
	print("SFX dir=%s loaded=%d/%d takes=%d missing=%s" % [dir, streams.size(), bank.size(), count, ",".join(missing) if missing else "none"])
	for k in 28:
		var p := AudioStreamPlayer3D.new()
		p.max_db = 0.0
		p.attenuation_filter_cutoff_hz = 5900
		p.attenuation_filter_db = -19.0
		add_child(p)
		pool3d.append(p)
	for k in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool2d.append(p)

func _pick(n: String) -> AudioStreamWAV:
	var clips: Array = takes[n]
	if clips.size() == 1: return clips[0]
	var last: int = previous.get(n, -1)
	var i := random.randi_range(0, clips.size() - (2 if last >= 0 else 1))
	if last >= 0 and i >= last: i += 1
	previous[n] = i
	return clips[i]

func _inside(pos: Vector3) -> bool:
	var r = level.raid
	if not is_instance_valid(r): return false
	var lp: Vector3 = r.LP(pos)
	return absf(lp.x) < 50.0 and absf(lp.z) < 50.0 and not r.room_of(lp) in r.OUTSIDE

func _update_listener() -> void:
	if not is_instance_valid(level.player): return
	listener = level.player.global_position
	indoors = _inside(listener + Vector3.UP * 0.65)
	room_bus = "Inside" if indoors else "SFX"
	if rail.is_empty(): return
	var f: Dictionary = level.world.W.el_frame
	var a := Vector3(f.a[0], 0.0, f.a[1])
	var t := Vector3(f.t[0], 0.0, f.t[1])
	var closest := a + t * clampf((listener-a).dot(t), 0.0, f.len)
	var dist := closest.distance_to(listener)
	if not indoors and dist < 10.5 and listener.y < 6.0: room_bus = "UnderEl"

func _physics_process(dt: float) -> void:
	update_in -= dt
	impact_cooldown -= dt
	casing_cooldown -= dt
	if update_in <= 0.0:
		update_in = 0.1
		_update_listener()
	# Fade across thresholds, including fast entry or the roof shortcut.
	if rain: rain.volume_db = move_toward(rain.volume_db, rain_db - (17.0 if indoors else 0.0), 31.0 * dt)
	if city: city.volume_db = move_toward(city.volume_db, -21.0 if indoors else -9.0, 22.0 * dt)
	for i in rail.size():
		var source := rail[i]
		var train: Dictionary = level.world.transit.trains[i]
		source.global_position = train.body.global_position
		var audible: bool = not muted and train.speed>.02 and listener.distance_squared_to(source.global_position)<85.*85.
		if audible and not source.playing: source.play()
		if not source.playing: continue
		var volume: float = lerpf(-24.,-5.,train.speed) - (10. if indoors else 0.)
		source.pitch_scale = lerpf(.71,1.,train.speed)
		source.volume_db = move_toward(source.volume_db,volume if audible else -48.,45.*dt)
		if source.volume_db<=-48.: source.stop()

func footstep(pos: Vector3, db: float) -> void:
	if muted or listener.distance_squared_to(pos) > 26.0 * 26.0: return
	var surface := "wet" if rain else "street"
	if is_instance_valid(level.raid):
		var r = level.raid
		var lp: Vector3 = r.LP(pos + Vector3.UP * 0.18)
		var zone: String = r.room_of(lp)
		if zone == "backalley" and lp.y > 0.52: surface = "metal"
		elif not zone in r.OUTSIDE: surface = "street" if lp.y < -0.5 else "wood"
	play3d("step_" + surface, pos, db, 0.045)

func impact(hit: Dictionary, db: float) -> void:
	if impact_cooldown > 0 or listener.distance_squared_to(hit.position) > 32.0 * 32.0: return
	impact_cooldown = 0.026
	var col = hit.collider
	var sound := "impact"
	if col and col.has_meta("veh"):
		sound = "impact_metal"
	elif col and col.has_meta("surface"):
		sound = "impact_" + str(col.get_meta("surface"))
	elif col is StaticBody3D and hit.has("shape"):
		var owner = col.shape_owner_get_owner(col.shape_find_owner(hit.shape))
		if owner and owner.has_meta("surface"): sound = "impact_" + str(owner.get_meta("surface"))
	play3d(sound, hit.position, db)

func casing(pos: Vector3) -> void:
	if casing_cooldown > 0.0 or listener.distance_squared_to(pos) > 81.0: return
	casing_cooldown = 0.084
	play3d("casing", pos, -6.0)

func obstructed(pos: Vector3, dist: float) -> bool:
	# Only test significant sources, never steps, debris or hit feedback.
	if dist < 2.2: return false
	if indoors != _inside(pos): return true
	if dist > 40.0 or not is_instance_valid(level.cam): return false
	var ear := listener + Vector3.UP * 1.35
	var query := PhysicsRayQueryParameters3D.create(ear, pos.move_toward(ear, .18), 1)
	return not level.cam.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func play3d(n: String, pos: Vector3, db := 0.0, pitch_var := 0.06) -> void:
	if muted or not streams.has(n): return
	var loud := n.contains("_shot") or n.ends_with("_boom") or n == "flashbang"
	var distance := listener.distance_to(pos)
	var reach := 120.0 if loud else (26.0 if n.begins_with("step_") else 55.0)
	if distance > reach: return
	var blocked := (loud or n.ends_with("_quiet") or n.begins_with("dog_")) and obstructed(pos, distance)
	var unit := 8.0 if loud else 4.0
	var gain := db - (8.0 if blocked else 0.0)
	# At saturation replace the quietest source only if this one is more audible.
	var score := gain + linear_to_db(minf(1.0, unit / maxf(distance, 0.1)))
	var p: AudioStreamPlayer3D
	for voice in pool3d:
		if not voice.playing:
			p = voice
			break
		var old := voice.volume_db + linear_to_db(minf(1.0, voice.unit_size / maxf(0.1, listener.distance_to(voice.global_position))))
		if old < score:
			score = old
			p = voice
	if not p: return
	p.stream = _pick(n)
	p.bus = "Obstructed" if blocked else room_bus
	p.unit_size = unit
	p.max_distance = reach
	p.global_position = pos
	p.volume_db = gain
	p.pitch_scale = 1.0 + random.randf_range(-pitch_var, pitch_var)
	p.play()

func play(n: String, db := 0.0, pitch_var := 0.04) -> void:
	if muted or not streams.has(n): return
	var p := pool2d[0]
	for voice in pool2d:
		if not voice.playing:
			p = voice
			break
		if voice.get_playback_position() > p.get_playback_position(): p = voice
	p.stream = _pick(n)
	p.bus = "SFX" if n in DRY else room_bus
	p.volume_db = db
	p.pitch_scale = 1.0 + random.randf_range(-pitch_var, pitch_var)
	p.play()

func television(anchor: Node3D) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = streams.tv_hum
	p.unit_size = 1.6
	p.max_distance = 6.8
	p.max_db = -9
	p.volume_db = -10
	p.bus = "Music"
	anchor.add_child(p)
	p.play()

func _bed(n: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[n]
	p.volume_db = db
	p.bus = "Music"
	add_child(p)
	p.play()
	return p

func ambience(n: String, db: float) -> void:
	if city or not streams.has(n): return
	city = _bed("city_loop", -9.0)
	rain_db = db
	if not level.world or not level.world.daysky:
		rain = _bed(n, db)
	if level.world and level.world.W.has("el_frame"):
		for train in level.world.transit.trains:
			var source := AudioStreamPlayer3D.new()
			source.stream = streams.rail_pass
			source.unit_size = 16
			source.max_distance = 85
			source.max_db = -3
			source.volume_db = -24
			source.bus = "Music"
			add_child(source)
			rail.append(source)
	_update_listener()
