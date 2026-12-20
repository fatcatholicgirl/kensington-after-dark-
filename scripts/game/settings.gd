## Audio settings (t81u "MAKE THE VOLUME WORK"): buses Master / SFX / Music / Voice (+ VoiceF, a pitch-shift child of Voice
## for female residents), created here at startup so the game does not depend on a default_bus_layout.tres.
## Volumes are 0-100 % sliders (perceptual curve: dB = 40*log10(v)), 0 % = bus muted. Saved to user://settings.cfg on every
## change and applied at startup (main.gd _ready). Also: MUTE ALL toggle and the output device (Default or any listed device).
extends RefCounted

const PATH := "user://settings.cfg"
const KEYS := ["master", "sfx", "music", "voice"]
const LABELS := ["MASTER", "SFX  (guns, steps, hits)", "MUSIC / AMBIENCE  (city, rain)", "VOICE  (residents)"]
const BUS := {"master": "Master", "sfx": "SFX", "music": "Music", "voice": "Voice"}
const DEF := {"master": 0.8, "sfx": 0.85, "music": 0.6, "voice": 1.0}
static var vol := {}
static var mute := false
static var device := "Default"
static var loaded := false

static func ensure_buses() -> void:
	for b in ["SFX", "Music", "Voice"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_index("VoiceF") < 0:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, "VoiceF")
		AudioServer.set_bus_send(j, "Voice")
		var ps := AudioEffectPitchShift.new(); ps.pitch_scale = 1.12; ps.oversampling = 4
		AudioServer.add_bus_effect(j, ps)

	# Bus creation is shared by the menu, level reloads and the sliders.
	for b in ["Inside", "UnderEl", "Obstructed"]:
		if AudioServer.get_bus_index(b) >= 0: continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, b)
		AudioServer.set_bus_send(i, "SFX")
		if b == "Obstructed":
			var wall := AudioEffectLowPassFilter.new()
			wall.cutoff_hz = 1450.0
			wall.resonance = 0.25
			AudioServer.add_bus_effect(i, wall)
		else:
			var room := AudioEffectReverb.new()
			room.room_size = 0.26 if b == "Inside" else 0.48
			room.predelay_msec = 9.0 if b == "Inside" else 33.0
			room.damping = 0.71 if b == "Inside" else 0.38
			room.wet = 0.18 if b == "Inside" else 0.13
			room.dry = 0.96
			AudioServer.add_bus_effect(i, room)
	var voice := AudioServer.get_bus_index("Voice")
	if AudioServer.get_bus_effect_count(voice) == 0:
		var cut := AudioEffectHighPassFilter.new()
		cut.cutoff_hz = 82.0
		cut.resonance = 0.2
		AudioServer.add_bus_effect(voice, cut)
		var comp := AudioEffectCompressor.new()
		comp.threshold = -18.0
		comp.ratio = 2.7
		comp.gain = 2.0
		AudioServer.add_bus_effect(voice, comp)
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.2
		AudioServer.add_bus_effect(0, limiter)

static func load_apply() -> void:
	ensure_buses()
	var cf := ConfigFile.new()
	var ok := cf.load(PATH) == OK
	for k in KEYS:
		vol[k] = clampf(float(cf.get_value("audio", k, DEF[k])) if ok else DEF[k], 0.0, 1.0)
	mute = bool(cf.get_value("audio", "mute", false)) if ok else false
	device = String(cf.get_value("audio", "device", "Default")) if ok else "Default"
	loaded = true
	apply()
	if not ok: save()
	print(report())

static func apply() -> void:
	ensure_buses()
	for k in KEYS:
		var i := AudioServer.get_bus_index(BUS[k])
		if i < 0: continue
		var v: float = vol.get(k, DEF[k])
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.00001)))
		AudioServer.set_bus_mute(i, v <= 0.005 or (k == "master" and mute))
	if AudioServer.get_output_device_list().has(device): AudioServer.output_device = device
	else: AudioServer.output_device = "Default"

static func save() -> void:
	var cf := ConfigFile.new()
	cf.load(PATH)
	for k in KEYS: cf.set_value("audio", k, snappedf(vol[k], 0.01))
	cf.set_value("audio", "mute", mute)
	cf.set_value("audio", "device", device)
	cf.save(PATH)

static func set_vol(k: String, v: float) -> void:
	vol[k] = clampf(snappedf(v, 0.01), 0.0, 1.0)
	apply(); save()

static func toggle_mute() -> void:
	mute = not mute
	apply(); save()

static func cycle_device(d: int) -> void:
	var lst := Array(AudioServer.get_output_device_list())
	if lst.is_empty(): return
	var i := lst.find(device)
	device = String(lst[(maxi(i, 0) + d + lst.size()) % lst.size()])
	apply(); save()

static func report() -> String:
	var drv := String(ProjectSettings.get_setting("audio/driver/driver", "?"))
	var cmd := OS.get_cmdline_args()
	var ad := cmd.find("--audio-driver")
	if ad >= 0 and ad + 1 < cmd.size(): drv = cmd[ad + 1] + " (cmdline)"
	var buses := []
	for i in AudioServer.bus_count:
		buses.append("%s %.1fdB%s>%s" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i), " MUTED" if AudioServer.is_bus_mute(i) else "", AudioServer.get_bus_send(i)])
	return "AUDIO driver=%s device=%s mix=%d Hz devices=%s buses=%s settings=%s mute=%s" % [drv, AudioServer.output_device,
		AudioServer.get_mix_rate(), str(Array(AudioServer.get_output_device_list())), str(buses), str(vol), str(mute)]
