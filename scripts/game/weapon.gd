## Runtime weapon: the v2 GLB (body + part_mag / part_charge / part_slide), ammo, fire timing, muzzle flash,
## and the moving parts the reload animation drives.
extends Node3D
const PROF = preload("res://scripts/game/prof.gd")

const AS = preload("res://scripts/assets.gd")
const DB = preload("res://scripts/game/weapons_db.gd")

var id := ""
var d: Dictionary = {}
var model: Node3D
var parts := {}
var part_rest := {}
var muzzle: Node3D
var eject: Node3D
var flash: Node3D
var flash_t := 0.0
var ammo := 0
var reserve := 0
var next_shot := 0.0      # seconds (game clock)

func setup(wid: String) -> void:
	id = wid
	d = DB.W[wid]
	name = wid
	model = AS.load_glb("assets/guns/%s.glb" % wid)
	add_child(model)
	for p in ["mag", "charge", "slide"]:
		var n = AS.find_node(model, "part_" + p)
		if n:
			parts[p] = n
			part_rest[p] = (n as Node3D).position
	muzzle = AS.find_node(model, "muzzle")
	eject = AS.find_node(model, "eject")
	flash = AS.load_glb("assets/guns/muzzle_flash_%d.glb" % (1 + randi() % 2))
	muzzle.add_child(flash)
	flash.visible = false
	flash.scale = Vector3.ONE * float(d.flash)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ammo = int(d.mag)
	reserve = int(d.reserve)

func grip_l() -> Vector3:
	var g = AS.find_node(model, "grip_L")
	return (g as Node3D).position if g else Vector3(0, 0, 0.2)

func part_offset(p: String, off: Vector3, show := true) -> void:
	if parts.has(p):
		var n: Node3D = parts[p]
		n.position = part_rest[p] + off
		n.visible = show

func show_flash() -> void:
	flash.visible = true
	flash.rotation.z = randf() * TAU
	flash.scale = Vector3.ONE * float(d.flash) * randf_range(0.8, 1.2)
	flash_t = 0.04

func _process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_process_x(dt)
	PROF.add("weapon", _pt0)

func _process_x(dt: float) -> void:
	if flash_t > 0.0:
		flash_t -= dt
		if flash_t <= 0.0:
			flash.visible = false

func muzzle_pos() -> Vector3:
	return muzzle.global_position

func interval() -> float:
	return 60.0 / float(d.rpm)
