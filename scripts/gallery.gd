## UNDER THE EL v2 - asset gallery. Renders at 854x480 16:9 (nearest upscale) in a night/drizzle look.
## Interactive: 1-9 switch page, mouse drag orbit, wheel zoom, Esc quit.
## Automated: -- --shots=<set>  (sets: first, all)  -> writes PNGs to shots/ and quits.
extends Node

const AS = preload("res://scripts/assets.gd")
const RIG = preload("res://scripts/char_rig.gd")
const VR = preload("res://scripts/view_res.gd")

var svp: SubViewport
var world: Node3D
var cam: Camera3D
var env: Environment
var orbit := Vector3(0.0, 0.25, 4.0)   # yaw, pitch, dist
var target := Vector3(0, 1.0, 0)
var label: Label
var dragging := false

func _ready() -> void:
	svp = SubViewport.new()
	svp.size = VR.SVP
	svp.own_world_3d = true
	svp.msaa_3d = Viewport.MSAA_DISABLED
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)
	var tr := TextureRect.new()
	tr.texture = svp.get_texture()
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(tr)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(label)
	cam = Camera3D.new()
	cam.fov = 50
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 0.05
	cam.far = 400
	svp.add_child(cam)
	var args := OS.get_cmdline_user_args()
	var shots := ""
	for a in args:
		if a.begins_with("--shots="):
			shots = a.substr(8)
	if shots != "":
		_run_shots(shots)
	else:
		show_page("street_char")

func _clear() -> void:
	if world:
		world.queue_free()
	world = Node3D.new()
	svp.add_child(world)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE

# ------------------------------------------------------------------ environments
func _env(night := true, fog_d := 0.035) -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.05, 0.06) if night else Color(0.11, 0.11, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.40, 0.46) if night else Color(0.55, 0.55, 0.56)
	env.ambient_light_energy = 0.55 if night else 0.9
	env.fog_enabled = fog_d > 0
	env.fog_light_color = Color(0.13, 0.135, 0.15)
	env.fog_density = fog_d
	env.fog_sky_affect = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.78
	env.adjustment_contrast = 1.08
	we.environment = env
	world.add_child(we)

func _tex(name: String) -> Texture2D:
	var p := AS.path_abs("assets/tex/" + name + ".png")
	var img := Image.load_from_file(p)
	if img == null:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _mat(tex: String, uv_scale := Vector3.ONE, rough := 0.9, col := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(tex)
	m.albedo_color = col
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_scale = uv_scale
	m.roughness = rough
	return m

func _box(pos: Vector3, size: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	(parent if parent else world).add_child(mi)
	return mi

func _light(pos: Vector3, col: Color, energy: float, rng: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos; l.light_color = col; l.light_energy = energy; l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	world.add_child(l)
	return l

func _spot(pos: Vector3, dir: Vector3, col: Color, energy: float, rng: float, ang := 45.0, shadow := true) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = col; l.light_energy = energy; l.spot_range = rng; l.spot_angle = ang
	l.shadow_enabled = shadow
	world.add_child(l)
	l.position = pos
	l.look_at(pos + dir, Vector3.RIGHT if abs(dir.normalized().y) > 0.99 else Vector3.UP)
	return l

func _rain(center: Vector3, extent := Vector3(14, 10, 14)) -> void:
	var p := CPUParticles3D.new()
	p.amount = 900
	p.lifetime = 0.9
	p.preprocess = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extent * 0.5
	p.direction = Vector3(0.08, -1, 0.04)
	p.spread = 2.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 13.0
	p.initial_velocity_max = 16.0
	var q := QuadMesh.new(); q.size = Vector2(0.012, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.5, 0.5, 0.55, 0.12)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	q.material = m
	p.mesh = q
	p.position = center + Vector3(0, extent.y * 0.5, 0)
	world.add_child(p)

func stage_sheet() -> void:
	# model-sheet look: flat light-grey backdrop, ambient-dominant soft light (texture carries the sheet shading)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.59, 0.58, 0.575)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.82
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.97, 0.92); key.light_energy = 0.28
	key.rotation_degrees = Vector3(-30, 25, 0)
	world.add_child(key)

func stage_studio() -> void:
	_env(false, 0.0)
	var floor_m := _mat("concrete", Vector3(4, 4, 1), 0.95, Color(0.55, 0.55, 0.56))
	_box(Vector3(0, -0.05, 0), Vector3(12, 0.1, 12), floor_m)
	var back := _mat("concrete", Vector3(4, 2, 1), 1.0, Color(0.25, 0.26, 0.28))
	_box(Vector3(0, 3, -4), Vector3(12, 6, 0.1), back)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.92, 0.82); key.light_energy = 1.1; key.shadow_enabled = true
	key.rotation_degrees = Vector3(-38, 35, 0)
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.6, 0.7, 0.85); fill.light_energy = 0.45
	fill.rotation_degrees = Vector3(-15, -130, 0)
	world.add_child(fill)

func stage_street() -> void:
	_env(true, 0.045)
	var asph := _mat("asphalt", Vector3(10, 10, 1), 0.28, Color(0.8, 0.8, 0.82))
	asph.metallic_specular = 0.9
	_box(Vector3(0, -0.05, 0), Vector3(40, 0.1, 40), asph).material_override.uv1_scale = Vector3(18, 18, 1)
	var walk := _mat("sidewalk", Vector3(20, 1.5, 1), 0.5)
	_box(Vector3(0, 0.075, -4.5), Vector3(40, 0.15, 3.0), walk)
	var brick := _mat("brick_red", Vector3(25, 6, 1), 0.85)
	_box(Vector3(0, 5, -6.2), Vector3(40, 10, 0.4), brick)
	var brick2 := _mat("brick_brown", Vector3(10, 6, 1), 0.85)
	_box(Vector3(-8, 5, 2), Vector3(0.4, 10, 16), brick2)
	# lit windows
	var win := StandardMaterial3D.new()
	win.albedo_color = Color(0.2, 0.15, 0.08); win.emission_enabled = true; win.emission = Color(0.9, 0.55, 0.25); win.emission_energy_multiplier = 0.7
	for i in 6:
		_box(Vector3(-9 + i * 3.2, 4.2 if i % 2 == 0 else 7.2, -5.98), Vector3(1.0, 1.5, 0.05), win)
	# sodium lamp
	var pole := StandardMaterial3D.new(); pole.albedo_color = Color(0.12, 0.13, 0.12); pole.roughness = 0.6
	_box(Vector3(3.5, 3.0, -3.4), Vector3(0.14, 6.0, 0.14), pole)
	_box(Vector3(3.5, 6.0, -2.6), Vector3(0.1, 0.1, 1.6), pole)
	var lamp := StandardMaterial3D.new(); lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; lamp.albedo_color = Color(1.0, 0.75, 0.4)
	_box(Vector3(3.5, 5.92, -1.85), Vector3(0.3, 0.08, 0.5), lamp)
	_spot(Vector3(3.5, 5.8, -1.85), Vector3(0, -1, 0.05), Color(1.0, 0.62, 0.28), 6.0, 14.0, 55.0, true)
	_light(Vector3(3.5, 5.6, -1.85), Color(1.0, 0.6, 0.3), 1.2, 9.0)
	_light(Vector3(-5, 4.0, -5.5), Color(1.0, 0.55, 0.25), 0.8, 6.0)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.45, 0.55, 0.75); moon.light_energy = 0.25
	moon.rotation_degrees = Vector3(-50, -150, 0)
	world.add_child(moon)
	_rain(Vector3(0, 0, 0))


# ------------------------------------------------------------------ environment set (street sheet)
const ENV_GROUPS := {
	"buildings": ["bld_rowhouse", "bld_shop", "bld_warehouse", "el_section"],
	"props": ["prop_phone_booth", "prop_mailbox", "prop_news_box", "prop_trash_can", "prop_trash_bags", "prop_pallet", "prop_barrel", "prop_dumpster_green", "prop_dumpster_red"],
	"details": ["fence_chainlink", "fence_gate", "barrier_jersey_yellow", "barrier_concrete", "det_elec_box", "det_meter_boxes", "det_ac_unit"],
	"vehicles": ["veh_van", "veh_suv", "veh_sedan", "veh_police"],
	"terrain": ["rubble_concrete", "rubble_wood", "grass_tufts"],
	"rh_buildings": ["rh_row3", "rh_narrow", "rh_abandoned", "rh_corner", "rh_rear_wall"],
	"rh_modules": ["rh_stoop", "rh_cellar_door", "rh_bay_window", "rh_parapet_bracket", "rh_parapet_flat", "rh_parapet_stepped", "rh_awning_1", "rh_awning_2", "rh_awning_3", "rh_fire_escape"],
	"rh_doors_windows": ["rh_door_1", "rh_door_2", "rh_door_3", "rh_door_4", "rh_window_1", "rh_window_2", "rh_window_3", "rh_window_4", "rh_window_5", "rh_railing_1", "rh_railing_2", "rh_railing_3", "rh_fence_wood", "rh_gate_wood"],
	"rh_street": ["rh_utility_pole", "rh_street_lamp", "rh_street_signs", "rh_mailbox_wall", "rh_mailbox_usps", "rh_utility_details", "rh_sedan"],
	"rh_props": ["rh_dumpster", "rh_recycle_bin", "rh_trash_can", "rh_trash_bag", "rh_pallets", "rh_crate_wood", "rh_milk_crate", "rh_barrier_jersey", "rh_barrier_concrete", "rh_traffic_cone"],
	"ug_walls": ["ug_wall_plain", "ug_wall_door", "ug_wall_tunnel", "ug_wall_vent", "ug_wall_panels", "ug_wall_panel_box", "ug_pillar"],
	"ug_structures": ["ug_staircase", "ug_catwalk", "ug_fence", "ug_fence_gate", "ug_barrier_concrete", "ug_barrier_hazard", "ug_crates"],
	"ug_props": ["ug_pipe_l", "ug_pipe_straight", "ug_tank", "ug_lockers", "ug_shelving", "ug_barrels", "ug_dumpster", "ug_chair"],
	"ug_lights": ["ug_light_fluorescent", "ug_light_wall", "ug_light_pendant", "ug_exit_sign", "ug_security_camera", "ug_electrical_panel", "ug_vent_fan", "ug_vent_large", "ug_vent_small"],
	"rh_surfaces_decals": ["rh_sidewalk_slab", "rh_curb", "rh_manhole", "rh_storm_drain", "rh_grass", "rh_decal_graffiti_1", "rh_decal_graffiti_2", "rh_decal_kensington", "rh_poster_missing", "rh_poster_eviction", "rh_poster_torn"],
}
var env_group := "props"

func stage_envsheet() -> void:
	# matches the dark sheet backdrop; ambient-dominant so the baked sheet shading reads
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.17, 0.176, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.97, 0.92); key.light_energy = 0.3
	key.rotation_degrees = Vector3(-35, -30, 0)
	world.add_child(key)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); fl.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.2, 0.205, 0.22); fm.roughness = 1.0
	fl.material_override = fm; fl.position.y = -0.002; world.add_child(fl)

func _env_asset(n: String) -> Node3D:
	return AS.load_glb("assets/env/%s.glb" % n)

func _aabb(n: Node) -> AABB:
	var box := AABB(); var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b: AABB = mi.global_transform * mi.get_aabb()
		if first: box = b; first = false
		else: box = box.merge(b)
	return box

## lays a group out in a row; returns [nodes, total_width, max_height]
func _env_row(names: Array, gap: float) -> Array:
	var nodes := []; var widths := []; var tot := 0.0; var mh := 0.0
	for n in names:
		var a := _env_asset(n); world.add_child(a)
		var b := _aabb(a); nodes.append(a); widths.append(b.size.x); tot += b.size.x + gap; mh = max(mh, b.size.y)
	tot -= gap
	var x := -tot * 0.5
	for i in nodes.size():
		var a: Node3D = nodes[i]
		var b := _aabb(a)
		a.position.x += x - b.position.x
		var l := Label3D.new(); l.text = names[i]; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.pixel_size = 0.0016 * max(2.0, tot * 0.12); l.outline_size = 6; l.modulate = Color(0.9, 0.88, 0.8)
		l.position = Vector3(x + widths[i] * 0.5, -0.25 * max(1.0, mh * 0.12), b.position.z + b.size.z)
		world.add_child(l)
		x += widths[i] + gap
	return [nodes, tot, mh]

func _frame(b: AABB, yaw: float, pitch: float, pad := 1.12) -> void:
	# fit an AABB in view (fov 50 vertical, Hor+ 16:9)
	var r := b.size.length() * 0.5
	var d := r / sin(deg_to_rad(25.0)) * pad * 0.8
	_cam(yaw, pitch, d, b.get_center())

func show_env_group(g: String) -> Array:
	_clear(); stage_envsheet()
	var names: Array = ENV_GROUPS[g]
	var gap := 2.5 if g in ["buildings", "vehicles", "rh_buildings"] else 0.8
	return _env_row(names, gap)

func stage_env_street() -> void:
	# composite: street under the El at night, fog, sodium light, Reid with SMG/M4 + HUD
	_env(true, 0.05)
	env.fog_light_color = Color(0.12, 0.125, 0.14)
	var asph := StandardMaterial3D.new()
	var timg := Image.load_from_file(AS.path_abs("assets/env/tile_asphalt.png")); timg.generate_mipmaps()
	asph.albedo_texture = ImageTexture.create_from_image(timg); asph.uv1_scale = Vector3(30, 30, 1)
	asph.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS; asph.roughness = 0.35; asph.albedo_color = Color(0.75, 0.75, 0.78)
	_box(Vector3(0, -0.05, 0), Vector3(80, 0.1, 80), asph)
	var cimg := Image.load_from_file(AS.path_abs("assets/env/tile_concrete.png")); cimg.generate_mipmaps()
	var walk := StandardMaterial3D.new(); walk.albedo_texture = ImageTexture.create_from_image(cimg); walk.uv1_scale = Vector3(26, 2, 1)
	walk.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS; walk.albedo_color = Color(0.7, 0.7, 0.7)
	_box(Vector3(-7.5, 0.07, -4), Vector3(3.0, 0.14, 60), walk)
	var place := func(n: String, p: Vector3, ry: float) -> Node3D:
		var a := _env_asset(n); a.position = p; a.rotation_degrees.y = ry; world.add_child(a); return a
	# buildings along the left side (facing +x)
	place.call("bld_rowhouse", Vector3(-12.0, 0, 6.5), 90)
	place.call("bld_rowhouse", Vector3(-12.0, 0, 0.9), 90)
	place.call("bld_shop", Vector3(-11.2, 0, -4.6), 90)
	place.call("bld_warehouse", Vector3(-16.0, 0, -16.0), 90)
	place.call("bld_warehouse", Vector3(16.0, 0, -12.0), -90)
	place.call("bld_rowhouse", Vector3(12.0, 0, 4.0), -90)
	# El running down the street (along z)
	for k in 4:
		place.call("el_section", Vector3(4.2, 0, 14.0 - k * 16.0), 90)
	place.call("prop_dumpster_green", Vector3(-8.3, 0.14, 2.0), 90)
	place.call("prop_trash_bags", Vector3(-8.5, 0.14, 0.4), 30)
	place.call("prop_trash_can", Vector3(-8.2, 0.14, -1.0), 0)
	place.call("prop_mailbox", Vector3(-6.6, 0.14, -2.2), 90)
	place.call("prop_news_box", Vector3(-6.6, 0.14, -3.0), 90)
	place.call("prop_phone_booth", Vector3(-6.7, 0.14, -6.5), 90)
	place.call("prop_barrel", Vector3(5.5, 0, -6.0), 0)
	place.call("prop_pallet", Vector3(6.3, 0, -4.8), 20)
	place.call("veh_sedan", Vector3(4.5, 0, 3.0), 95)
	place.call("veh_police", Vector3(-4.6, 0, -14.0), -80)
	place.call("veh_van", Vector3(5.0, 0, -18.0), 90)
	place.call("rubble_concrete", Vector3(7.0, 0, -9.0), 0)
	place.call("grass_tufts", Vector3(-7.2, 0.14, 4.2), 0)
	place.call("grass_tufts", Vector3(7.5, 0, -2.0), 40)
	place.call("barrier_jersey_yellow", Vector3(2.5, 0, -10.0), 10)
	place.call("barrier_concrete", Vector3(0.2, 0, -10.4), -5)
	place.call("fence_chainlink", Vector3(9.5, 0, -6.0), 90)
	# sodium lamps + cool sky
	for z in [3.0, -9.0, -21.0]:
		_spot(Vector3(-6.4, 5.6, z), Vector3(0.3, -1, 0), Color(1.0, 0.62, 0.28), 5.5, 13.0, 60.0, z == 3.0)
		_light(Vector3(-6.4, 5.2, z), Color(1.0, 0.6, 0.3), 0.9, 8.0)
		var lamp := StandardMaterial3D.new(); lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; lamp.albedo_color = Color(1.0, 0.75, 0.4)
		_box(Vector3(-6.4, 5.7, z), Vector3(0.5, 0.08, 0.3), lamp)
		var pole := StandardMaterial3D.new(); pole.albedo_color = Color(0.12, 0.13, 0.12)
		_box(Vector3(-6.9, 2.9, z), Vector3(0.14, 5.8, 0.14), pole)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.45, 0.55, 0.75); moon.light_energy = 0.3
	moon.rotation_degrees = Vector3(-50, -150, 0)
	world.add_child(moon)
	_rain(Vector3(0, 0, 0))
	var r = RIG.new(); world.add_child(r); r.setup("assets/characters/v3_reid.glb"); r.set_pose("rifle_ready")
	r.hold(AS.load_glb("assets/guns/m4a1_sd.glb"))
	r.position = Vector3(-2.0, 0, 4.5); r.rotation_degrees.y = 180
	_light(Vector3(-3.5, 2.6, 6.5), Color(1.0, 0.7, 0.4), 1.2, 6.0)
	var cl := CanvasLayer.new(); svp.add_child(cl); cl.name = "HUD"
	var hud := Control.new(); hud.set_script(load("res://scripts/hud.gd")); cl.add_child(hud)
	hud.size = Vector2(VR.SVP)
	world.tree_exiting.connect(func(): cl.queue_free())
	target = Vector3(-2.0, 1.4, -2.0); orbit = Vector3(deg_to_rad(12), 0.10, 9.0)

func _tile_mat(tex: String, scale: Vector3, rough: float, col := Color.WHITE) -> StandardMaterial3D:
	var img := Image.load_from_file(AS.path_abs("assets/env/%s.png" % tex)); img.generate_mipmaps()
	var m := StandardMaterial3D.new(); m.albedo_texture = ImageTexture.create_from_image(img); m.uv1_scale = scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS; m.roughness = rough; m.albedo_color = col
	return m

func stage_kensington_wet() -> void:
	# Kensington Ave at night in the rain: row houses both sides, the El down the middle, wet asphalt
	_env(true, 0.042)
	env.background_color = Color(0.10, 0.085, 0.14)
	env.fog_light_color = Color(0.16, 0.13, 0.19)
	env.ambient_light_color = Color(0.42, 0.42, 0.55); env.ambient_light_energy = 0.6
	var asph := _tile_mat("tile_rh_asphalt", Vector3(40, 40, 1), 0.12, Color(0.42, 0.42, 0.46))
	asph.metallic_specular = 1.0
	_box(Vector3(0, -0.05, 0), Vector3(120, 0.1, 120), asph)
	var walk := _tile_mat("tile_rh_sidewalk", Vector3(3, 50, 1), 0.25, Color(0.62, 0.62, 0.64)); walk.metallic_specular = 0.8
	for sx in [-1, 1]:
		_box(Vector3(sx * 6.5, 0.07, -20), Vector3(3.0, 0.14, 100), walk)
	var puddle := StandardMaterial3D.new(); puddle.albedo_color = Color(0.11, 0.1, 0.13); puddle.roughness = 0.05; puddle.metallic_specular = 1.0
	for p in [Vector3(-2.5, 0.006, 8), Vector3(1.8, 0.006, 2), Vector3(-1.0, 0.006, -6), Vector3(3.0, 0.006, -14), Vector3(-6.2, 0.146, 4)]:
		var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(randf_range(1.5, 3.0), randf_range(1.2, 2.4)); mi.mesh = pm
		mi.material_override = puddle; mi.position = p; world.add_child(mi)
	var place := func(n: String, p: Vector3, ry: float) -> Node3D:
		var a := _env_asset(n); a.position = p; a.rotation_degrees.y = ry; world.add_child(a); return a
	# left side (fronts face +x at x=-8): corner at the cross street, then rows running down the block
	place.call("rh_corner", Vector3(-8.0 - 5.5, 0, 10.8), 90)
	place.call("rh_row3", Vector3(-14.0, 0, 0.0), 90)
	place.call("rh_narrow", Vector3(-14.0, 0, -9.8), 90)
	place.call("rh_abandoned", Vector3(-14.0, 0, -14.7), 90)
	place.call("rh_row3", Vector3(-14.0, 0, -24.9), 90)
	place.call("rh_row3", Vector3(-14.0, 0, -39.9), 90)
	# right side (fronts face -x at x=+8)
	place.call("rh_row3", Vector3(14.0, 0, 4.0), -90)
	place.call("rh_abandoned", Vector3(14.0, 0, -6.1), -90)
	place.call("rh_row3", Vector3(14.0, 0, -16.2), -90)
	place.call("rh_narrow", Vector3(14.0, 0, -26.0), -90)
	place.call("rh_row3", Vector3(14.0, 0, -35.8), -90)
	# far side of the cross street
	place.call("rh_row3", Vector3(-14.0, 0, 30.0), 90)
	place.call("rh_rear_wall", Vector3(11.0, 0, 22.0), 180)
	# the El down the avenue
	for k in 6:
		place.call("el_section", Vector3(1.0, 0, 26.0 - k * 16.0), 90)
	# wall decals + posters
	place.call("rh_decal_kensington", Vector3(-7.95, 1.2, -12.0), 90)
	place.call("rh_decal_graffiti_1", Vector3(-7.95, 0.8, -16.0), 90)
	place.call("rh_decal_graffiti_2", Vector3(7.95, 1.0, -7.0), -90)
	place.call("rh_poster_missing", Vector3(-7.94, 1.5, 3.2), 90)
	place.call("rh_poster_eviction", Vector3(-7.94, 1.4, -10.6), 90)
	place.call("rh_poster_torn", Vector3(7.94, 1.5, -2.0), -90)
	place.call("rh_decal_graffiti_1", Vector3(-10.2, 1.0, 14.12), 0)
	# street furniture
	for z in [14.0, -10.0, -34.0]:
		var pole: Node3D = place.call("rh_utility_pole", Vector3(-5.6, 0.14, z), 90)
		var pole2: Node3D = place.call("rh_utility_pole", Vector3(5.6, 0.14, z + 12.0), 90)
	for z in [6.0, -16.0, -38.0]:
		place.call("rh_street_lamp", Vector3(-5.4, 0.14, z), 0)
		_spot(Vector3(-4.0, 6.3, z), Vector3(0.15, -1, 0), Color(1.0, 0.66, 0.34), 7.0, 15.0, 62.0, z == 6.0)
		_light(Vector3(-4.0, 5.8, z), Color(1.0, 0.62, 0.32), 1.2, 9.0)
	for z in [-4.0, -27.0]:
		place.call("rh_street_lamp", Vector3(5.4, 0.14, z), 180)
		_spot(Vector3(4.0, 6.3, z), Vector3(-0.15, -1, 0), Color(1.0, 0.66, 0.34), 6.0, 15.0, 62.0, false)
	place.call("rh_street_signs", Vector3(-5.4, 0.14, 13.0), 90)
	place.call("rh_street_lamp", Vector3(-9.5, 0.14, 15.4), -90)
	_spot(Vector3(-9.5, 6.3, 16.8), Vector3(0, -1, -0.35), Color(1.0, 0.66, 0.34), 6.0, 14.0, 65.0, false)
	place.call("rh_mailbox_usps", Vector3(-5.7, 0.14, 1.5), 90)
	place.call("rh_sedan", Vector3(-3.8, 0, -3.0), 90)
	place.call("rh_sedan", Vector3(3.9, 0, -20.0), -90)
	place.call("rh_dumpster", Vector3(-6.9, 0.14, -20.5), 90)
	place.call("rh_recycle_bin", Vector3(-7.2, 0.14, -7.6), 90)
	place.call("rh_trash_can", Vector3(-7.3, 0.14, -8.4), 0)
	place.call("rh_trash_bag", Vector3(-7.0, 0.14, -8.9), 0)
	place.call("rh_trash_bag", Vector3(-6.6, 0.14, -9.3), 40)
	place.call("rh_traffic_cone", Vector3(-3.6, 0, 3.4), 0)
	place.call("rh_traffic_cone", Vector3(-3.0, 0, 4.4), 0)
	place.call("rh_barrier_jersey", Vector3(2.8, 0, 6.0), 15)
	place.call("rh_pallets", Vector3(7.0, 0.14, -12.0), -90)
	place.call("rh_manhole", Vector3(1.5, 0, 9.0), 0)
	place.call("rh_storm_drain", Vector3(-4.75, 0, -1.0), 90)
	place.call("rh_grass", Vector3(-7.6, 0.14, -13.8), 0)
	place.call("rh_grass", Vector3(7.6, 0.14, -5.0), 0)
	# warm windows (lit from inside) scattered on facades
	var win := StandardMaterial3D.new(); win.albedo_color = Color(0.3, 0.2, 0.1); win.emission_enabled = true
	win.emission = Color(1.0, 0.62, 0.3); win.emission_energy_multiplier = 0.3
	for w in []:
		_box(w, Vector3(0.02, 1.2, 0.8), win)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.5, 0.5, 0.8); moon.light_energy = 0.32
	moon.rotation_degrees = Vector3(-35, -160, 0)
	world.add_child(moon)
	_rain(Vector3(-2, 0, 8), Vector3(16, 10, 18))
	var r = RIG.new(); world.add_child(r); r.setup("assets/characters/v3_reid.glb"); r.set_pose("rifle_ready")
	r.hold(AS.load_glb("assets/guns/m4a1_sd.glb"))
	r.position = Vector3(-4.6, 0.14, 8.6); r.rotation_degrees.y = 185
	_light(Vector3(-4.2, 2.4, 13.0), Color(0.55, 0.6, 0.85), 0.9, 6.0)
	var cl := CanvasLayer.new(); svp.add_child(cl)
	var hud := Control.new(); hud.set_script(load("res://scripts/hud.gd")); cl.add_child(hud)
	hud.set_deferred("size", Vector2(VR.SVP))
	world.tree_exiting.connect(func(): cl.queue_free())
	target = Vector3(-4.2, 1.45, 5.2); orbit = Vector3(deg_to_rad(14), 0.05, 6.2)

## Mimics reference/target_shot_1 (variant 1: El along the far side of the avenue) and target_shot_4
## (variant 4: El crossing in the distance). Over-the-shoulder 3rd-person framing, dusk-blue sky, wet ground.
func stage_target(variant: int) -> void:
	_env(true, 0.018)
	env.background_color = Color(0.25, 0.25, 0.33)
	env.fog_light_color = Color(0.24, 0.24, 0.31)
	env.ambient_light_color = Color(0.56, 0.57, 0.70); env.ambient_light_energy = 0.66
	env.adjustment_saturation = 0.9; env.adjustment_contrast = 1.16
	env.tonemap_exposure = 1.1
	var asph := _tile_mat("tile_rh_asphalt", Vector3(40, 40, 1), 0.14, Color(0.40, 0.40, 0.44)); asph.metallic_specular = 1.0
	_box(Vector3(0, -0.05, -20), Vector3(140, 0.1, 140), asph)
	var walk := _tile_mat("tile_rh_sidewalk", Vector3(2, 40, 1), 0.5, Color(0.58, 0.58, 0.60)); walk.metallic_specular = 0.3
	_box(Vector3(-5.75, 0.07, -20), Vector3(4.5, 0.14, 100), walk)
	_box(Vector3(11.0, 0.07, -20), Vector3(4.0, 0.14, 100), walk)
	var curb := _tile_mat("tile_rh_concrete", Vector3(1, 40, 1), 0.4, Color(0.6, 0.6, 0.6))
	_box(Vector3(-3.45, 0.07, -20), Vector3(0.15, 0.15, 100), curb)
	var puddle := StandardMaterial3D.new(); puddle.albedo_color = Color(0.55, 0.55, 0.65); puddle.roughness = 0.03; puddle.metallic_specular = 1.0
	puddle.emission_enabled = true; puddle.emission = Color(0.16, 0.16, 0.22)
	var pimg := Image.load_from_file(AS.path_abs("assets/env/decal_puddle.png")); puddle.albedo_texture = ImageTexture.create_from_image(pimg)
	puddle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; puddle.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for p in [Vector3(-4.6, 0.145, 3.0), Vector3(-5.8, 0.145, -6.0), Vector3(-1.5, 0.004, 1.0), Vector3(0.5, 0.004, -9.0), Vector3(-2.5, 0.004, -16.0), Vector3(-4.2, 0.145, -14.0)]:
		var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(1.6, 2.6); mi.mesh = pm
		mi.material_override = puddle; mi.position = p; world.add_child(mi)
	var place := func(n: String, p: Vector3, ry: float, sc := 1.0) -> Node3D:
		var a := _env_asset(n); a.position = p; a.rotation_degrees.y = ry; a.scale = Vector3.ONE * sc; world.add_child(a); return a
	# left block (fronts at x = -8, facing +x) and doors for porch lights / awnings / props
	var left := [["rh_row3", 21.0, [-5.18, 0.33, 4.59]], ["rh_row3", 6.0, [-5.18, 0.33, 4.59]], ["rh_narrow", -3.8, [-1.06]], ["rh_abandoned", -8.7, [-1.04]],
		["rh_row3", -18.8, [-5.18, 0.33, 4.59]], ["rh_row3", -33.8, [-5.18, 0.33, 4.59]], ["rh_narrow", -43.6, [-1.06]], ["rh_row3", -53.4, [-5.18, 0.33, 4.59]]]
	var di := 0
	for h in left:
		var depth := 6.0
		place.call(h[0], Vector3(-8.0 - depth, 0, h[1]), 90)
		for off in h[2]:
			var dz: float = h[1] - off
			di += 1
			if h[0] == "rh_abandoned": continue
			# porch light: warm bulb box + omni
			var lm := StandardMaterial3D.new(); lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; lm.albedo_color = Color(1.0, 0.82, 0.5)
			_box(Vector3(-7.88, 2.95, dz + 0.75), Vector3(0.1, 0.16, 0.1), lm)
			if abs(dz) < 30: _light(Vector3(-7.4, 2.8, dz + 0.6), Color(1.0, 0.68, 0.36), 2.0, 5.0)
			if di % 3 == 1: place.call("rh_awning_%d" % (1 + di % 3), Vector3(-7.95, 3.3, dz), 90, 0.75)
			if di % 2 == 0: place.call("rh_trash_can", Vector3(-6.9, 0.14, dz - 1.4), 0)
			if di % 3 == 0:
				place.call("rh_trash_bag", Vector3(-6.7, 0.14, dz - 1.1), 30)
			# window AC units on upper floors
			if di % 2 == 1: place.call("det_ac_unit", Vector3(-7.75, 5.4, dz - 1.6), 90, 0.42)
	# right side of the avenue: row houses behind the El
	for z in [4.0, -11.0, -26.0, -41.0]:
		place.call("rh_row3", Vector3(13.0 + 6.0, 0, z), -90)
	# the El
	if variant == 1:
		for k in 7:
			place.call("el_section", Vector3(8.5, 0, 22.0 - k * 16.0), 90)
	else:
		for k in 5:
			place.call("el_section", Vector3(-32.0 + k * 16.0, 0, -46.0), 0)
		place.call("rh_row3", Vector3(-12.0, 0, -66.0), 0); place.call("rh_row3", Vector3(6.0, 0, -66.0), 0)
	# curb furniture: utility poles + wires, street lamps, parked sedans, grass in cracks
	for z in [7.0, -17.0, -41.0]:
		place.call("rh_utility_pole", Vector3(-3.9, 0.14, z), 90)
	for z in [-3.0, -27.0, -51.0]:
		place.call("rh_street_lamp", Vector3(-3.8, 0.14, z), 0)
		_spot(Vector3(-2.35, 6.4, z), Vector3(0.1, -1, 0), Color(1.0, 0.70, 0.40), 7.0, 15.0, 62.0, z == -3.0)
		_light(Vector3(-2.35, 6.0, z), Color(1.0, 0.66, 0.36), 1.0, 9.0)
	place.call("veh_sedan", Vector3(-2.2, 0, 4.0 if variant == 1 else 1.0), 90)
	place.call("rh_sedan", Vector3(-2.2, 0, -7.0), 90)
	place.call("veh_police", Vector3(-2.2, 0, -19.0), 90)
	place.call("rh_dumpster", Vector3(-6.9, 0.14, -12.6), 90)
	for g in [Vector3(-4.0, 0.14, 0.5), Vector3(-7.6, 0.14, -2.0), Vector3(-4.1, 0.14, -9.5), Vector3(-7.7, 0.14, -15.0)]:
		place.call("rh_grass", g, randf() * 90.0, 0.6)
	place.call("rh_decal_graffiti_2", Vector3(-7.94, 0.7, -8.0), 90)
	place.call("rh_poster_missing", Vector3(-7.94, 1.6, -11.5), 90)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.66, 0.85); moon.light_energy = 0.28
	moon.rotation_degrees = Vector3(-22, 170, 0)   # back-light down the street -> sheen on wet ground
	world.add_child(moon)
	_rain(Vector3(-4, 0, 2), Vector3(14, 10, 16))
	# squad + enemies
	var mk := func(id: String, gun: String, pose: String, p: Vector3, ry: float) -> Node3D:
		var r = RIG.new(); world.add_child(r); r.setup("assets/characters/%s.glb" % id); r.set_pose(pose)
		r.hold(AS.load_glb("assets/guns/%s.glb" % gun)); r.position = p; r.rotation_degrees.y = ry; return r
	var enemies := []
	if variant == 1:
		mk.call("v3_reid", "m4a1_sd", "rifle_aim", Vector3(-6.0, 0.14, 6.9), 188)
		mk.call("v3_choi", "mp5sd", "crouch_ready", Vector3(-5.0, 0.14, 2.6), 182)
		mk.call("v3_miller", "shotgun_870", "crouch_ready", Vector3(-3.0, 0.0, 5.6), 175)
		enemies.append(mk.call("v3_ka_guard", "ak47", "rifle_aim", Vector3(-4.8, 0.14, -12.0), 8))
		enemies.append(mk.call("v3_ka_guard", "ak47", "rifle_ready", Vector3(-1.2, 0.0, -15.5), -10))
		enemies.append(mk.call("v3_ka_guard", "ak47", "rifle_aim", Vector3(-6.5, 0.14, -21.0), 5))
		target = Vector3(-4.6, 1.6, 0.6); orbit = Vector3(deg_to_rad(-13), 0.03, 8.6)
	else:
		mk.call("v3_reid", "m4a1_sd", "rifle_ready", Vector3(-6.1, 0.14, 6.8), 190)
		mk.call("v3_choi", "mp5sd", "walk_ready", Vector3(-5.0, 0.14, 1.5), 180)
		mk.call("v3_miller", "shotgun_870", "walk_ready", Vector3(-3.4, 0.14, -3.5), 182)
		enemies.append(mk.call("v3_ka_guard", "ak47", "rifle_ready", Vector3(-5.6, 0.14, -20.0), 0))
		enemies.append(mk.call("v3_ka_guard", "ak47", "rifle_ready", Vector3(0.5, 0.0, -24.0), -12))
		target = Vector3(-4.3, 1.6, 0.2); orbit = Vector3(deg_to_rad(-12), 0.03, 8.8)
	var cl := CanvasLayer.new(); svp.add_child(cl)
	var hud := Control.new(); hud.set_script(load("res://scripts/hud_green.gd")); cl.add_child(hud)
	hud.set_deferred("size", Vector2(VR.SVP))
	hud.cam = cam; hud.enemies = enemies
	if variant == 4:
		hud.squad_style = "silhouettes"; hud.ammo = 5; hud.ammo_max = 5
		hud.interact = [Vector3(-7.9, 1.4, 6.0 - 0.33)]
	world.tree_exiting.connect(func(): cl.queue_free())

func stage_underground() -> void:
	# utility level under the El: modular 4 m walls, stairs up to a catwalk, chain-link cage, fluorescent light
	_env(true, 0.03)
	env.background_color = Color(0.03, 0.035, 0.04); env.fog_light_color = Color(0.08, 0.09, 0.09)
	env.ambient_light_color = Color(0.45, 0.5, 0.5); env.ambient_light_energy = 0.55
	var fl := _tile_mat("tile_ug_concrete2", Vector3(10, 10, 1), 0.55, Color(0.55, 0.55, 0.55)); fl.metallic_specular = 0.6
	_box(Vector3(0, -0.05, 0), Vector3(24, 0.1, 20), fl)
	var ce := _tile_mat("tile_ug_concrete", Vector3(8, 8, 1), 0.9, Color(0.35, 0.35, 0.35))
	_box(Vector3(0, 4.05, 0), Vector3(24, 0.1, 20), ce)
	var place := func(n: String, p: Vector3, ry: float) -> Node3D:
		var a := _env_asset(n); a.position = p; a.rotation_degrees.y = ry; world.add_child(a); return a
	var back := ["ug_wall_plain", "ug_wall_panels", "ug_wall_tunnel", "ug_wall_vent", "ug_wall_panel_box", "ug_wall_door"]
	for i in back.size():
		place.call(back[i], Vector3(-10.0 + i * 4.0, 0, -8.0), 0)
	for i in 4:
		place.call(["ug_wall_plain", "ug_wall_vent", "ug_wall_panels", "ug_wall_plain"][i], Vector3(-12.0, 0, -6.0 + i * 4.0), 90)
		place.call(["ug_wall_panel_box", "ug_wall_plain", "ug_wall_door", "ug_wall_plain"][i], Vector3(12.0, 0, -6.0 + i * 4.0), -90)
	place.call("ug_pillar", Vector3(-3.0, 0, 0.0), 0); place.call("ug_pillar", Vector3(4.0, 0, 0.0), 0)
	place.call("ug_staircase", Vector3(-9.6, 0, -3.4), 0)
	place.call("ug_catwalk", Vector3(-9.8, 0.4, -6.8), 0)
	for i in 3: place.call("ug_fence", Vector3(5.0 + i * 2.4, 0, -2.0), 0)
	place.call("ug_fence_gate", Vector3(1.8, 0, -2.0), 0)
	place.call("ug_crates", Vector3(7.0, 0, -5.5), 10); place.call("ug_crates", Vector3(-5.5, 0, -6.6), -15)
	place.call("ug_barrels", Vector3(9.8, 0, -6.6), 0); place.call("ug_barrels", Vector3(-1.4, 0, -6.8), 40)
	place.call("ug_lockers", Vector3(11.7, 0, 3.5), -90); place.call("ug_shelving", Vector3(11.6, 0, 6.0), -90)
	place.call("ug_tank", Vector3(-8.5, 0, 4.0), 90); place.call("ug_pipe_straight", Vector3(-11.4, 2.8, 1.0), 90)
	place.call("ug_barrier_hazard", Vector3(1.0, 0, 3.0), 20); place.call("ug_barrier_concrete", Vector3(-1.2, 0, 3.4), -10)
	place.call("ug_dumpster", Vector3(8.5, 0, 2.0), -90); place.call("ug_chair", Vector3(6.0, 0, 5.0), 140)
	place.call("ug_exit_sign", Vector3(6.0, 3.1, -7.6), 0); place.call("ug_security_camera", Vector3(11.6, 3.4, -7.4), -135)
	place.call("ug_electrical_panel", Vector3(-11.8, 0, -1.0), 90); place.call("ug_vent_fan", Vector3(-11.8, 2.6, 5.0), 90)
	for p in [Vector3(-6, 3.95, -4), Vector3(2, 3.95, -4), Vector3(8, 3.95, -4), Vector3(-2, 3.95, 3), Vector3(6, 3.95, 3)]:
		place.call("ug_light_fluorescent", p, 0)
		_light(p + Vector3(0, -0.4, 0), Color(0.85, 0.95, 0.9), 1.4, 7.0)
	place.call("ug_light_pendant", Vector3(-9.0, 3.4, 2.0), 0); _light(Vector3(-9.0, 3.0, 2.0), Color(1.0, 0.8, 0.5), 1.2, 5.0)
	place.call("ug_light_wall", Vector3(0.0, 2.8, -7.85), 0); _light(Vector3(0.0, 2.6, -7.4), Color(1.0, 0.75, 0.4), 0.8, 4.0)
	var r = RIG.new(); world.add_child(r); r.setup("assets/characters/v3_reid.glb"); r.set_pose("rifle_ready")
	r.hold(AS.load_glb("assets/guns/m4a1_sd.glb")); r.position = Vector3(-1.2, 0, 6.5); r.rotation_degrees.y = 195
	var g = RIG.new(); world.add_child(g); g.setup("assets/characters/v3_ka_guard.glb"); g.set_pose("rifle_ready")
	g.hold(AS.load_glb("assets/guns/ak47.glb")); g.position = Vector3(3.0, 0, -5.5); g.rotation_degrees.y = 20
	var cl := CanvasLayer.new(); svp.add_child(cl)
	var hud := Control.new(); hud.set_script(load("res://scripts/hud_green.gd")); cl.add_child(hud)
	hud.set_deferred("size", Vector2(VR.SVP)); hud.cam = cam; hud.enemies = [g]; hud.show_binoculars = true
	hud.interact = [Vector3(1.8, 1.0, -1.95)]
	world.tree_exiting.connect(func(): cl.queue_free())
	target = Vector3(0.0, 1.5, 0.0); orbit = Vector3(deg_to_rad(-12), 0.06, 9.0)

# ------------------------------------------------------------------ pages
const HEROES := {"hero_reid": ["m4a1_sd", "rifle_ready", "A. REID"], "hero_choi": ["m4a1_sd", "rifle_ready", "CHOI"],
	"hero_miller": ["shotgun_870", "rifle_ready", "MILLER"], "hero_ka_guard": ["ak47", "rifle_ready", "K&A DEPOT GUARD"]}
var hero_id := "hero_reid"
const V3 := {"v3_reid": ["m4a1_sd", "rifle_ready", "A. REID"], "v3_choi": ["mp5sd", "rifle_ready", "CHOI"],
	"v3_miller": ["shotgun_870", "rifle_ready", "MILLER"], "v3_ka_guard": ["ak47", "rifle_ready", "K&A DEPOT GUARD"],
	"hst_dealer": ["mp5sd", "rifle_ready", "HONG SHING CARTEL DEALER"], "hst_enforcer": ["mp5sd", "rifle_ready", "HONG SHING CARTEL ENFORCER"],
	"hst_boss": ["mp5sd", "rifle_ready", "HONG SHING CARTEL BOSS"]}
var v3_only := ""

func _hinfo(hid: String) -> Array:
	if V3.has(hid): return V3[hid]
	return HEROES[hid]

func show_page(p: String) -> void:
	_clear()
	match p:
		"studio_char":
			stage_studio()
			var r = RIG.new(); world.add_child(r); r.setup("assets/characters/op_reid.glb"); r.set_pose("idle")
			target = Vector3(0, 0.95, 0); orbit = Vector3(0, 0.08, 3.3)
		"street_char":
			stage_street()
			var r = RIG.new(); world.add_child(r); r.setup("assets/characters/op_reid.glb"); r.set_pose("tactical")
			r.position = Vector3(3.0, 0, -0.9); r.rotation_degrees.y = 10; r.set_pose("rifle_ready")
			r.hold(AS.load_glb("assets/guns/m4a1_sd.glb"))
			target = Vector3(3.0, 1.0, -0.9); orbit = Vector3(deg_to_rad(-28), 0.10, 3.3)
			_light(Vector3(1.2, 2.4, 2.2), Color(1.0, 0.68, 0.38), 1.6, 7.0)   # shop-window spill (key)
			_light(Vector3(5.5, 2.0, -3.0), Color(0.45, 0.55, 0.75), 0.9, 6.0)  # cool rim
		"guns":
			stage_studio()
			var names := ["m4a1", "m4a1_sd", "m4a1_acog", "ak47", "shotgun_870", "m9", "m9_sd", "mag_stanag", "mag_ak", "mag_m9", "casing_556", "shell_12g", "muzzle_flash_1"]
			var pos := [Vector3(-0.5, 1.75, 0), Vector3(-0.5, 1.38, 0), Vector3(-0.5, 1.0, 0), Vector3(0.5, 1.75, 0), Vector3(0.5, 1.38, 0),
				Vector3(0.3, 1.02, 0), Vector3(0.68, 1.02, 0), Vector3(-0.2, 0.66, 0), Vector3(0.0, 0.66, 0), Vector3(0.2, 0.66, 0),
				Vector3(0.38, 0.58, 0), Vector3(0.48, 0.58, 0), Vector3(0.7, 0.6, 0)]
			for i in names.size():
				var g := AS.load_glb("assets/guns/%s.glb" % names[i])
				g.position = pos[i]
				g.rotation_degrees = Vector3(0, -90, 0)   # muzzle to screen-right
				world.add_child(g)
				var l := Label3D.new(); l.text = names[i]; l.pixel_size = 0.0012; l.position = pos[i] + Vector3(0, -0.14, 0.05)
				l.modulate = Color(0.9, 0.9, 0.85); l.outline_size = 6
				world.add_child(l)
			target = Vector3(0.05, 1.2, 0); orbit = Vector3(0, 0.0, 2.35)
		"cast":
			stage_studio()
			var cast := [["op_reid", "rifle_ready", "m4a1_acog"], ["op_carter", "rifle_ready", "m4a1_sd"], ["op_sullivan", "rifle_ready", "shotgun_870"],
				["op_miller", "rifle_ready", "m4a1_acog"], ["op_davis", "rifle_ready", "m4a1"], ["enemy_hoodie", "rifle_ready", "ak47"],
				["enemy_jacket", "rifle_ready", "ak47"], ["enemy_cap", "idle", ""], ["civ_man", "idle", ""], ["civ_woman", "idle", ""], ["civ_old", "idle", ""]]
			var meta := {}
			var f := FileAccess.open(AS.path_abs("assets/characters/characters.json"), FileAccess.READ)
			if f:
				meta = JSON.parse_string(f.get_as_text())
			for i in cast.size():
				var c: Array = cast[i]
				var r = RIG.new(); world.add_child(r); r.setup("assets/characters/%s.glb" % c[0]); r.set_pose(c[1])
				if c[2] != "":
					r.hold(AS.load_glb("assets/guns/%s.glb" % c[2]))
				r.position = Vector3((i - 5) * 0.78, 0, 0)
				var l := Label3D.new(); l.text = meta.get(c[0], {}).get("name", c[0]); l.pixel_size = 0.0022; l.position = r.position + Vector3(0, 2.05, 0)
				l.outline_size = 8; l.modulate = Color(0.95, 0.92, 0.8)
				world.add_child(l)
			target = Vector3(0, 1.0, 0); orbit = Vector3(deg_to_rad(12), 0.06, 7.6)
		"hero_studio", "hero_studio_armed", "hero_street":
			var info: Array = _hinfo(hero_id)
			if p == "hero_street":
				stage_street()
			elif hero_id.begins_with("v3") or hero_id.begins_with("hst"):
				stage_sheet()
			else:
				stage_studio()
			var r = RIG.new(); world.add_child(r); r.setup("assets/characters/%s.glb" % hero_id)
			if p == "hero_studio":
				r.set_pose("idle")
			else:
				r.set_pose(info[1])
				var gp: String = "assets/guns/%s.glb" % info[0]
				if not FileAccess.file_exists(AS.path_abs(gp)): gp = "assets/guns/m4a1_sd.glb"
				r.hold(AS.load_glb(gp))
			target = Vector3(0, 0.95, 0); orbit = Vector3(0, 0.05, 3.0)
			if p == "hero_street":
				r.position = Vector3(3.0, 0, -0.9); r.rotation_degrees.y = 10
				target = Vector3(3.0, 1.0, -0.9); orbit = Vector3(deg_to_rad(-28), 0.10, 3.3)
				_light(Vector3(1.2, 2.4, 2.2), Color(1.0, 0.68, 0.38), 1.6, 7.0)
				_light(Vector3(5.5, 2.0, -3.0), Color(0.45, 0.55, 0.75), 0.9, 6.0)
		"heroes_lineup":
			stage_studio()
			var i := 0
			for hid in HEROES:
				var info: Array = HEROES[hid]
				var r = RIG.new(); world.add_child(r); r.setup("assets/characters/%s.glb" % hid); r.set_pose(info[1])
				r.hold(AS.load_glb("assets/guns/%s.glb" % info[0]))
				r.position = Vector3((i - 1.5) * 0.95, 0, 0); i += 1
			target = Vector3(0, 1.0, 0); orbit = Vector3(deg_to_rad(15), 0.06, 4.6)
		"poses":
			stage_studio()
			var specs := [["rifle_ready", "m4a1_sd", -1.2], ["rifle_aim", "m4a1_sd", -0.4], ["crouch", "m4a1_acog", 0.4], ["rifle_aim", "ak47", 1.2]]
			for sp in specs:
				var r = RIG.new(); world.add_child(r); r.setup("assets/characters/op_reid.glb"); r.set_pose(sp[0])
				r.hold(AS.load_glb("assets/guns/%s.glb" % sp[1]))
				r.position = Vector3(sp[2], 0, 0)
			target = Vector3(0, 0.95, 0); orbit = Vector3(deg_to_rad(30), 0.08, 4.2)
	label.text = ""
	_update_cam()

func _update_cam() -> void:
	var d := Vector3(sin(orbit.x) * cos(orbit.y), sin(orbit.y), cos(orbit.x) * cos(orbit.y)) * orbit.z
	cam.position = target + d
	cam.look_at(target, Vector3.UP)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT: dragging = ev.pressed
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP: orbit.z *= 0.9
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: orbit.z *= 1.1
		_update_cam()
	if ev is InputEventMouseMotion and dragging:
		orbit.x -= ev.relative.x * 0.01
		orbit.y = clamp(orbit.y + ev.relative.y * 0.005, -0.4, 1.3)
		_update_cam()
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		get_tree().quit()

# ------------------------------------------------------------------ automated screenshots
func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join(name + ".png"))
	print("GAL-SHOT: ", name)

func _cam(yaw_deg: float, pitch: float, dist: float, tgt: Vector3) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	orbit = Vector3(deg_to_rad(yaw_deg), pitch, dist); target = tgt; _update_cam()

func _run_shots(set_name: String) -> void:
	await get_tree().process_frame
	if set_name in ["cast", "all"]:
		show_page("cast")
		await get_tree().create_timer(0.5).timeout
		await _shot("cast_lineup")
		_cam(15, 0.05, 3.6, Vector3(-2.7, 1.0, 0)); await _shot("cast_squad_a")
		_cam(15, 0.05, 3.6, Vector3(0.4, 1.0, 0)); await _shot("cast_squad_b_enemies")
		_cam(15, 0.05, 3.6, Vector3(3.1, 1.0, 0)); await _shot("cast_civilians")
		_cam(10, 0.0, 1.9, Vector3(-2.7, 1.62, 0)); await _shot("cast_faces_a")
		_cam(10, 0.0, 1.9, Vector3(-0.4, 1.62, 0)); await _shot("cast_faces_b")
		_cam(10, 0.0, 1.9, Vector3(2.7, 1.62, 0)); await _shot("cast_faces_c")
		_cam(180, 0.1, 7.6, Vector3(0, 1.0, 0)); await _shot("cast_back")
	if set_name in ["poses", "all"]:
		show_page("poses")
		await get_tree().create_timer(0.4).timeout
		await _shot("poses_34")
		_cam(90, 0.05, 4.4, Vector3(0, 0.95, 0)); await _shot("poses_side")
		_cam(-25, 0.05, 1.6, Vector3(-0.4, 1.3, 0)); await _shot("poses_aim_close")
	if set_name in ["guns", "all"]:
		show_page("guns")
		await get_tree().create_timer(0.4).timeout
		await _shot("guns_lineup")
		_cam(-35, 0.15, 1.0, Vector3(-0.4, 1.25, 0)); await _shot("guns_m4_closeup")
		_cam(30, 0.15, 1.0, Vector3(0.5, 1.4, 0)); await _shot("guns_ak_shotgun_closeup")
		_cam(-20, 0.2, 0.7, Vector3(0.4, 0.75, 0)); await _shot("guns_pistols_mags_closeup")
	if set_name in ["first", "all"]:
		show_page("studio_char")
		await get_tree().create_timer(0.5).timeout
		_cam(0, 0.05, 2.6, Vector3(0, 0.95, 0)); label.text = "A. REID - front"; await _shot("first_character_front")
		_cam(40, 0.10, 2.6, Vector3(0, 0.95, 0)); label.text = "A. REID - 3/4"; await _shot("first_character_34")
		_cam(180, 0.10, 2.6, Vector3(0, 0.95, 0)); label.text = "A. REID - back"; await _shot("first_character_back")
		_cam(25, 0.02, 0.85, Vector3(0, 1.66, 0)); label.text = "A. REID - head"; await _shot("first_character_head")
		show_page("street_char")
		await get_tree().create_timer(0.6).timeout
		label.text = ""
		await _shot("first_character_street")
	if set_name.begins_with("v3") or set_name.begins_with("hst"):
		for hid in V3:
			if set_name == "hst":
				if not hid.begins_with("hst"): continue
			elif set_name != "v3" and set_name != hid: continue
			hero_id = hid
			var tag: String = hid
			show_page("hero_studio")
			await get_tree().create_timer(0.5).timeout
			label.text = ""
			_cam(0, 0.0, 6.0, Vector3(0, 0.92, 0)); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.0; await _shot("%s_front" % tag)
			_cam(-90, 0.0, 6.0, Vector3(0, 0.92, 0)); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.0; await _shot("%s_side" % tag)
			_cam(180, 0.0, 6.0, Vector3(0, 0.92, 0)); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.0; await _shot("%s_back" % tag)
			_cam(-28, 0.0, 0.7, Vector3(0, 1.66, 0)); await _shot("%s_face" % tag)
			_cam(0, 0.0, 6.0, Vector3(0, 1.66, 0)); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 0.42; await _shot("%s_facefront" % tag)
			show_page("hero_studio_armed")
			await get_tree().create_timer(0.4).timeout
			_cam(-35, 0.06, 2.4, Vector3(0, 0.92, 0)); await _shot("%s_34" % tag)
			show_page("hero_street")
			await get_tree().create_timer(0.6).timeout
			await _shot("%s_street" % tag)
	if set_name in ["heroes", "all"]:
		for hid in HEROES:
			hero_id = hid
			var nm: String = HEROES[hid][2]
			var tag: String = hid.trim_prefix("hero_")
			show_page("hero_studio")
			await get_tree().create_timer(0.5).timeout
			_cam(0, 0.03, 2.25, Vector3(0, 0.93, 0)); label.text = nm + " - front"; await _shot("v2_%s_front" % tag)
			_cam(90, 0.03, 2.25, Vector3(0, 0.93, 0)); label.text = nm + " - side"; await _shot("v2_%s_side" % tag)
			_cam(180, 0.03, 2.25, Vector3(0, 0.93, 0)); label.text = nm + " - back"; await _shot("v2_%s_back" % tag)
			_cam(20, 0.02, 0.75, Vector3(0, 1.66, 0)); label.text = nm + " - face"; await _shot("v2_%s_face" % tag)
			_cam(-30, 0.05, 1.3, Vector3(0, 1.25, 0)); label.text = nm + " - gear"; await _shot("v2_%s_gear" % tag)
			show_page("hero_studio_armed")
			await get_tree().create_timer(0.4).timeout
			_cam(35, 0.08, 2.3, Vector3(0, 0.95, 0)); label.text = nm + " - 3/4"; await _shot("v2_%s_34" % tag)
			show_page("hero_street")
			await get_tree().create_timer(0.6).timeout
			label.text = ""; await _shot("v2_%s_street" % tag)
		show_page("heroes_lineup")
		await get_tree().create_timer(0.5).timeout
		await _shot("v2_heroes_lineup")
	if set_name in ["env", "env_street"]:
		for g in (ENV_GROUPS if set_name == "env" else {}):
			if OS.get_cmdline_user_args().has("--rh-only") and not g.begins_with("rh_"): continue
			if OS.get_cmdline_user_args().has("--ug-only") and not g.begins_with("ug_"): continue
			var res := show_env_group(g)
			await get_tree().create_timer(0.4).timeout
			var bb := AABB()
			var first := true
			for n in res[0]:
				var b := _aabb(n)
				if first: bb = b; first = false
				else: bb = bb.merge(b)
			label.text = ("UNDERGROUND SET - " if g.begins_with("ug_") else ("ROWHOUSE SET - " if g.begins_with("rh_") else "STREET SET - ")) + g.to_upper()
			_cam(-14, 0.16, bb.size.x * 0.78 + bb.size.z * 0.6 + 1.0, bb.get_center()); await _shot("env_group_%s" % g)
			label.text = ""
			var nms: Array = ENV_GROUPS[g]
			for i in res[0].size():
				var n: Node3D = res[0][i]
				_frame(_aabb(n), -32, 0.12, 0.95); await _shot("env_%s_34" % nms[i])
				_cam(0, 0.0, 60.0, _aabb(n).get_center()); cam.projection = Camera3D.PROJECTION_ORTHOGONAL
				cam.size = max(_aabb(n).size.y, _aabb(n).size.x * 0.75) * 1.08; await _shot("env_%s_front" % nms[i])
		_clear()
		stage_env_street()
		_update_cam()
		await get_tree().create_timer(0.8).timeout
		await _shot("env_street_composite")
		target = Vector3(0, 3.0, -6); orbit = Vector3(deg_to_rad(-20), 0.15, 22.0); _update_cam()
		await get_tree().create_timer(0.3).timeout
		await _shot("env_street_wide")
		target = Vector3(0, 0, -4); orbit = Vector3(0, 1.3, 45.0); _update_cam()
		await _shot("env_street_top")
	if set_name in ["env", "env_street", "env_wet"]:
		_clear()
		stage_kensington_wet()
		_update_cam()
		await get_tree().create_timer(0.8).timeout
		await _shot("rh_wet_street_reid")
		target = Vector3(-9.0, 3.2, 12.0); orbit = Vector3(deg_to_rad(38), 0.04, 18.0); _update_cam()
		await get_tree().create_timer(0.3).timeout
		await _shot("rh_wet_corner")
		target = Vector3(0.8, 2.3, -14.0); orbit = Vector3(deg_to_rad(0), 0.02, 24.0); _update_cam()
		await get_tree().create_timer(0.3).timeout
		await _shot("rh_wet_avenue")
	if set_name in ["weapons", "all"]:
		var wl := [["fn_fal", "rifle"], ["mp5", "rifle"], ["glock17", "pistol"]]
		for wi in wl:
			var gname: String = wi[0]
			for view in ["side", "left", "q34", "q34b", "top"]:
				_clear(); stage_studio()
				if view in ["side", "left", "top"]:
					var card := StandardMaterial3D.new(); card.albedo_color = Color(0.2, 0.205, 0.215); card.roughness = 1.0
					_box(Vector3(0, 1.2, -2.0), Vector3(5, 4, 0.05), card)
				var piv := Node3D.new(); world.add_child(piv); piv.position = Vector3(0, 1.2, 0)
				var g := AS.load_glb("assets/guns/%s.glb" % gname); piv.add_child(g)
				g.rotation_degrees = Vector3(0, 90 if view == "left" else -90, 0)
				if view == "top": piv.rotation_degrees.x = 90
				await get_tree().process_frame
				var b := _aabb(g)
				var L: float = max(b.size.x, b.size.z)
				label.text = ""
				if view in ["side", "left", "top"]:
					_cam(0, 0.0, 3.0, b.get_center()); cam.projection = Camera3D.PROJECTION_ORTHOGONAL
					cam.size = max(b.size.x / (16.0 / 9.0), b.size.y) * 1.18
				elif view == "q34":
					_cam(38, 0.32, L * 1.45, b.get_center())
				else:
					_cam(-140, 0.25, L * 1.45, b.get_center())
				await _shot("wpn_%s_%s" % [gname, view])
			for pose in (["rifle_ready", "rifle_aim"] if wi[1] == "rifle" else ["pistol_aim"]):
				_clear(); stage_studio()
				var r = RIG.new(); world.add_child(r); r.setup("assets/characters/v3_reid.glb"); r.set_pose(pose)
				var gw := AS.load_glb("assets/guns/%s.glb" % gname)
				r.hold(gw, wi[1])
				await get_tree().process_frame
				await get_tree().process_frame
				label.text = ""
				_cam(-55, 0.10, 2.9, Vector3(0, 1.0, 0)); await _shot("wpn_%s_reid_%s" % [gname, pose])
				var gb := _aabb(gw)
				_cam(-40 if wi[1] == "pistol" else -62, 0.16, max(gb.size.length() * 1.25, 0.7), gb.get_center()); await _shot("wpn_%s_reid_%s_close" % [gname, pose])
		_clear(); stage_studio()
		var card2 := StandardMaterial3D.new(); card2.albedo_color = Color(0.2, 0.205, 0.215); card2.roughness = 1.0
		_box(Vector3(0, 1.2, -2.0), Vector3(5, 4, 0.05), card2)
		var row := [["fn_fal", Vector3(0, 1.62, 0)], ["mp5", Vector3(-0.25, 1.25, 0)], ["glock17", Vector3(0.42, 1.27, 0)],
			["mag_fal", Vector3(-0.35, 0.98, 0)], ["mag_mp5", Vector3(-0.12, 0.98, 0)], ["mag_glock", Vector3(0.1, 0.98, 0)]]
		for it in row:
			var g := AS.load_glb("assets/guns/%s.glb" % it[0]); g.position = it[1]; g.rotation_degrees = Vector3(0, -90, 0); world.add_child(g)
		label.text = ""
		_cam(0, 0.0, 3.0, Vector3(0.08, 1.3, 0)); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 1.05
		await _shot("wpn_lineup")
	if set_name == "hud_icons":
		for gname in ["m4a1_sd", "mp5sd", "shotgun_870", "ak47", "m9"]:
			_clear()
			var we := WorldEnvironment.new(); env = Environment.new(); env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0, 0, 0); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(1, 1, 1); env.ambient_light_energy = 1.0; we.environment = env; world.add_child(we)
			var g := AS.load_glb("assets/guns/%s.glb" % gname); g.rotation_degrees = Vector3(0, -90, 0); world.add_child(g)
			await get_tree().process_frame
			var b := _aabb(g)
			_cam(0, 0.0, 10.0, b.get_center()); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = b.size.x * 0.78
			label.text = ""
			await _shot("hudicon_%s" % gname)
	if set_name in ["env", "env_street", "env_wet", "target"]:
		for v in [1, 4]:
			_clear()
			stage_target(v)
			_update_cam()
			await get_tree().create_timer(0.8).timeout
			await _shot("target_mimic_shot%d" % v)
	if set_name in ["env", "env_ug", "ug"]:
		_clear()
		stage_underground()
		_update_cam()
		await get_tree().create_timer(0.8).timeout
		await _shot("ug_composite")
		target = Vector3(-4.0, 1.6, -3.0); orbit = Vector3(deg_to_rad(35), 0.08, 10.0); _update_cam()
		await get_tree().create_timer(0.3).timeout
		await _shot("ug_composite_wide")
	get_tree().quit()
