## Graphics preferences live alongside audio, independent of campaign and co-op saves.
extends RefCounted

const SETTINGS = preload("res://scripts/game/settings.gd")
enum Row { PRESET, RESOLUTION, WORLD, MSAA, VSYNC, LIMIT, SCREEN, METER, RESET, BACK }
const LABELS := ["QUALITY PRESET", "RENDER RESOLUTION", "WORLD DETAIL", "ANTI-ALIASING",
	"V-SYNC", "FRAME LIMIT", "DISPLAY MODE", "FPS COUNTER", "RESTORE DEFAULTS", "BACK"]
const HINTS := [
	"Presets change resolution and world detail together.",
	"Auto adjusts the 3D resolution during play to keep frames smooth.",
	"Controls street lights, rain and distant detail in the open world.",
	"MSAA smooths jagged edges. Higher levels use more GPU power.",
	"Sync frames with your display to reduce screen tearing.",
	"Limit the frame rate to reduce GPU load and heat.",
	"Switch between a window and fullscreen.",
	"Show frame rate, frame time and render resolution during play.",
	"Reset graphics only. Audio and game progress stay the same.",
	"Changes apply immediately and save automatically."
]
# Keep the existing F4 / --highfps order. Presets do not change display preferences.
const NAMES := ["Full", "Balanced", "Fast", "Auto", "HD"]
const PRESETS := [[480, 0], [480, 1], [360, 2], [0, 0], [720, 0]]
const SYNC := [DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_ADAPTIVE]
const FIELDS := ["resolution", "world_detail", "msaa", "vsync", "limit", "fullscreen", "show_meter"]
const CHOICES := [
	[0, 360, 420, 480, 600, 720, 900, 1080], [0, 1, 2],
	[Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X], SYNC,
	[0, 30, 45, 60, 72, 90, 120, 144, 165, 240], [false, true], [false, true]
]

var resolution := 480
var world_detail := 0
var msaa := Viewport.MSAA_DISABLED
var vsync := DisplayServer.VSYNC_ADAPTIVE
var limit := 0
var fullscreen := false
var show_meter := false
var defaults := []
var save_failed := false

func load_options(args: Dictionary) -> void:
	var playtest := OS.has_feature("playtest")
	defaults = [0 if playtest else 480, 0, Viewport.MSAA_DISABLED,
		DisplayServer.VSYNC_DISABLED if playtest else DisplayServer.VSYNC_ADAPTIVE,
		0, playtest or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, false]
	var cf := ConfigFile.new()
	cf.load(SETTINGS.PATH)
	for i in FIELDS.size():
		var v = cf.get_value("graphics", FIELDS[i], defaults[i])
		set(FIELDS[i], v if typeof(v) == typeof(defaults[i]) and CHOICES[i].has(v) else defaults[i])
	# Explicit launcher switches apply for this session only.
	if args.has("highfps"): _preset(clampi(int(args.highfps), 0, PRESETS.size() - 1))
	if args.has("novsync") or args.has("highfps"): vsync = DisplayServer.VSYNC_DISABLED
	if args.has("fullscreen"): fullscreen = true
	if args.has("windowed"): fullscreen = false
	# The supplied location shortcuts request a meter on first launch.
	if args.has("meter") and not cf.has_section_key("graphics", "show_meter"): show_meter = true

func preset_index() -> int:
	return PRESETS.find([resolution, world_detail])

func _preset(index: int) -> void:
	resolution = PRESETS[index][0]
	world_detail = PRESETS[index][1]

func adjust(row: int, direction: int) -> void:
	var fields: Array
	if row == Row.RESET:
		for i in FIELDS.size(): set(FIELDS[i], defaults[i])
		fields = FIELDS
	elif row == Row.PRESET:
		var index := preset_index()
		if index < 0 and direction < 0: index = 0
		_preset(posmod(index + direction, PRESETS.size()))
		fields = ["resolution", "world_detail"]
	else:
		var i := row - Row.RESOLUTION
		var choices: Array = CHOICES[i]
		set(FIELDS[i], choices[posmod(choices.find(get(FIELDS[i])) + direction, choices.size())])
		fields = [FIELDS[i]]
	# Only persist the edited fields. In particular, --windowed must not
	# overwrite a user's fullscreen preference when changing quality.
	var cf := ConfigFile.new()
	cf.load(SETTINGS.PATH)
	for field in fields: cf.set_value("graphics", field, get(field))
	save_failed = cf.save(SETTINGS.PATH) != OK

func value(row: int) -> String:
	match row:
		Row.PRESET:
			var index := preset_index()
			return NAMES[index] if index >= 0 else "Custom"
		Row.RESOLUTION: return "%dp" % resolution if resolution else "Auto"
		Row.WORLD: return NAMES[world_detail]
		Row.MSAA: return ["Off", "MSAA 2x", "MSAA 4x"][msaa]
		Row.VSYNC: return ["Off", "On", "Adaptive"][SYNC.find(vsync)]
		Row.LIMIT: return "%d FPS" % limit if limit else "Unlimited"
		Row.SCREEN: return "Fullscreen" if fullscreen else "Windowed"
		Row.METER: return "On" if show_meter else "Off"
	return ""
