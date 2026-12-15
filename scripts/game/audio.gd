## Tiny runtime SFX system: WAVs loaded straight from disk (no import), pooled 3D + 2D players.
extends Node

const AS = preload("res://scripts/assets.gd")
var streams := {}
var pool3d: Array = []
var pool2d: Array = []
var i3 := 0
var i2 := 0
var muted := false

static func load_wav(path: String, loop := false) -> AudioStreamWAV:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var b = f.get_buffer(f.get_length())
	var i = 12
	var rate = 22050
	while i < b.size() - 8:
		var cid = b.slice(i, i + 4).get_string_from_ascii()
		var sz = b.decode_u32(i + 4)
		if cid == "fmt ":
			rate = b.decode_u32(i + 12)
		elif cid == "data":
			var s = AudioStreamWAV.new()
			s.format = AudioStreamWAV.FORMAT_16_BITS
			s.mix_rate = rate
			s.stereo = false
			s.data = b.slice(i + 8, i + 8 + sz)
			if loop:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_end = sz / 2
			return s
		i += 8 + sz + (sz & 1)
	return null

func _ready() -> void:
	preload("res://scripts/game/settings.gd").ensure_buses()
	# path_abs() uses FileAccess.file_exists on the folder, which is always false, so a
	# project launch fell back to the Godot exe folder and every SFX came back empty.
	# Probe a real file: res:// in the editor, loose assets next to the exe in the export.
	var probe := "assets/sfx/fal_shot.wav"
	var dir := ProjectSettings.globalize_path("res://" + probe).get_base_dir()
	if not FileAccess.file_exists(dir.path_join("fal_shot.wav")):
		dir = OS.get_executable_path().get_base_dir().path_join("assets/sfx")
	for n in ["fal_shot", "mp5_shot", "glock_shot", "fal_shot_far", "mp5_shot_far", "glock_shot_far", "dry_fire", "mag_out", "mag_in",
			"charge", "slide_rack", "hk_slap", "switch", "hitmarker", "headshot", "kill", "hit_body", "impact", "whiz",
			"step_0", "step_1", "step_2", "melee", "hurt", "ui", "casing", "door_kick", "breach_boom", "flashbang", "door_creak", "dog_bark", "dog_growl"]:
		streams[n] = load_wav(dir.path_join(n + ".wav"))
	for id in preload("res://scripts/game/weapons_db.gd").SUPPRESSED_SFX:
		var original: AudioStreamWAV = streams[id + "_shot"]
		if original == null: continue
		var clip := AudioStreamWAV.new()
		clip.mix_rate = original.mix_rate
		clip.format = original.format
		var pcm := original.data.slice(0, int(clip.mix_rate * 0.16) * 2)
		var sample := 0.0
		for i in range(0, pcm.size(), 2):
			sample = lerpf(sample, float(pcm.decode_s16(i)), 0.28)
			pcm.encode_s16(i, int(sample * (1.0 - smoothstep(0.22, 1.0, float(i) / pcm.size()))))
		clip.data = pcm
		streams[id + "_quiet"] = clip
	streams["rain_loop"] = load_wav(dir.path_join("rain_loop.wav"), true)
	var missing: Array = []
	for k in streams:
		if streams[k] == null: missing.append(k)
	print("SFX dir=%s loaded=%d/%d missing=%s" % [dir, streams.size() - missing.size(), streams.size(), ",".join(missing) if missing else "none"])
	for k in 20:
		var p = AudioStreamPlayer3D.new()
		p.unit_size = 7.0
		p.max_distance = 90.0
		p.attenuation_filter_cutoff_hz = 9000.0
		p.bus = "SFX"
		add_child(p)
		pool3d.append(p)
	for k in 10:
		var p = AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool2d.append(p)

func play3d(n: String, pos: Vector3, db := 0.0, pitch_var := 0.06) -> void:
	if muted or not streams.get(n):
		return
	var p: AudioStreamPlayer3D = pool3d[i3]
	i3 = (i3 + 1) % pool3d.size()
	p.stream = streams[n]
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

func play(n: String, db := 0.0, pitch_var := 0.04) -> void:
	if muted or not streams.get(n):
		return
	var p: AudioStreamPlayer = pool2d[i2]
	i2 = (i2 + 1) % pool2d.size()
	p.stream = streams[n]
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

func ambience(n: String, db: float) -> void:
	var p = AudioStreamPlayer.new()
	p.stream = streams.get(n)
	p.volume_db = db
	p.bus = "Music"            # ambience beds (rain) ride the MUSIC / AMBIENCE slider
	add_child(p)
	p.play()
