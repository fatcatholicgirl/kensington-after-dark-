## Pooled, allocation-free combat FX: tracers, muzzle light, impact sparks/dust, blood puffs, bullet holes,
## ejected casings and dropped magazines. Everything is unshaded quads/boxes (1 draw call each, no particles).
extends Node3D
const PROF = preload("res://scripts/game/prof.gd")

const AS = preload("res://scripts/assets.gd")

var tracers: Array = []
var puffs: Array = []
var holes: Array = []
var debris: Array = []
var ti := 0
var pi_ := 0
var hi := 0
var di := 0
var light: OmniLight3D
var light_t := 0.0
var m_tracer: StandardMaterial3D
var m_spark: StandardMaterial3D
var m_dust: StandardMaterial3D
var m_blood: StandardMaterial3D
var m_hole: StandardMaterial3D
var casing_mesh: Mesh
var space: PhysicsDirectSpaceState3D

func _mk(col: Color, add := false) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	return m

func _ready() -> void:
	m_tracer = _mk(Color(1.0, 0.8, 0.45, 0.9), true)
	m_spark = _mk(Color(1.0, 0.75, 0.35, 1.0), true)
	m_dust = _mk(Color(0.55, 0.52, 0.48, 0.55))
	m_blood = _mk(Color(0.55, 0.03, 0.03, 0.9))
	m_hole = _mk(Color(0.02, 0.02, 0.02, 0.9))
	# soft round sprite for sparks / dust / blood (was a hard square quad)
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d = Vector2(x - 7.5, y - 7.5).length() / 7.5
			img.set_pixel(x, y, Color(1, 1, 1, clamp(1.0 - d, 0.0, 1.0) ** 1.5))
	var soft = ImageTexture.create_from_image(img)
	for mm in [m_spark, m_dust, m_blood]:
		mm.albedo_texture = soft
		mm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m_dust.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m_blood.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m_spark.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	for k in 24:
		var mi = MeshInstance3D.new()
		var bm = BoxMesh.new(); bm.size = Vector3(0.018, 0.018, 1.0)
		mi.mesh = bm; mi.material_override = m_tracer; mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi); tracers.append([mi, 0.0, Vector3.ZERO, Vector3.ZERO, 1.0])
	for k in 40:
		var mi = MeshInstance3D.new()
		var qm = QuadMesh.new(); qm.size = Vector2(0.3, 0.3)
		mi.mesh = qm; mi.visible = false; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi); puffs.append([mi, 0.0, 0.0, Vector3.ZERO, 1.0])
	for k in 80:
		var mi = MeshInstance3D.new()
		var qm = QuadMesh.new(); qm.size = Vector2(0.07, 0.07)
		mi.mesh = qm; mi.material_override = m_hole; mi.visible = false; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi); holes.append(mi)
	var cg = AS.load_glb("assets/guns/casing_556.glb")
	var cmi = AS.find_node(cg, "casing_556")
	if cmi is MeshInstance3D:
		casing_mesh = (cmi as MeshInstance3D).mesh
	cg.free()          # t93u: only the mesh is kept; the orphan GLB node leaked and crashed the release export at quit
	for k in 30:
		var mi = MeshInstance3D.new()
		mi.visible = false; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi); debris.append([mi, 0.0, Vector3.ZERO, Vector3.ZERO, 0.0])
	light = OmniLight3D.new(); light.light_color = Color(1.0, 0.72, 0.4); light.omni_range = 4.5; light.light_energy = 0.0
	light.shadow_enabled = false
	add_child(light)

func tracer(a: Vector3, b: Vector3, life := 0.06) -> void:
	var t: Array = tracers[ti]; ti = (ti + 1) % tracers.size()
	t[1] = life; t[2] = a; t[3] = b
	var mi: MeshInstance3D = t[0]
	var d = b - a
	var L = d.length()
	if L < 0.3:
		return
	mi.visible = true
	t[1] = clamp(L / 280.0, 0.035, 0.22); t[4] = t[1]
	_tracer_pose(t, 0.0)

func _tracer_pose(t: Array, k: float) -> void:
	var a: Vector3 = t[2]; var b: Vector3 = t[3]
	var d = b - a; var L = d.length(); var n = d / L
	var seg = min(3.5, L * 0.6)
	var head = a + n * min(L, 1.0 + (L - 1.0) * k + seg * 0.5)
	var tail = head - n * seg
	var mi: MeshInstance3D = t[0]
	mi.global_transform = Transform3D(Basis.looking_at(n, Vector3.UP if abs(n.y) < 0.99 else Vector3.RIGHT), (head + tail) * 0.5)
	mi.scale = Vector3(1, 1, seg)

func flash_light(p: Vector3, e := 2.2) -> void:
	light.global_position = p
	light.light_energy = e
	light_t = 0.05

func puff(p: Vector3, kind: String, n: Vector3 = Vector3.UP) -> void:
	var cnt = 2 if kind != "spark" else 3
	for k in cnt:
		var q: Array = puffs[pi_]; pi_ = (pi_ + 1) % puffs.size()
		var mi: MeshInstance3D = q[0]
		mi.material_override = m_spark if kind == "spark" else (m_blood if kind == "blood" else m_dust)
		mi.visible = true
		mi.global_position = p + n * 0.03
		var life = 0.09 if kind == "spark" else (0.35 if kind == "blood" else 0.5)
		q[1] = life; q[2] = life
		q[3] = (n * (1.2 if kind != "spark" else 3.0) + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)) * 0.8)
		q[4] = (0.1 if kind == "spark" else (0.13 if kind == "blood" else 0.2)) * randf_range(0.8, 1.3)

func hole(p: Vector3, n: Vector3) -> void:
	var mi: MeshInstance3D = holes[hi]; hi = (hi + 1) % holes.size()
	mi.visible = true
	var up = Vector3.UP if abs(n.y) < 0.95 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(-n, up), p + n * 0.01)

func casing(p: Vector3, v: Vector3, big := false) -> void:
	_debris(casing_mesh, p, v, 1.6 if big else 1.0, 0.0)

func splinters(leaf: Transform3D, width: float) -> void:
	var chip := BoxMesh.new()
	chip.size = Vector3(0.065, 0.32, 0.03)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("9c6746")
	chip.material = wood
	for i in 12:
		var point := leaf * Vector3(randf() * width, randf_range(0.15, 2.0), 0)
		var v := leaf.basis * Vector3(randf_range(-1, 1), randf_range(1, 4), randf_range(-5, 5))
		_debris(chip, point, v, randf_range(0.4, 1.1), 0.0)
		if i % 3 == 0: puff(point, "dust", v.normalized())

func drop(mesh_node: Node3D, xf: Transform3D, v: Vector3) -> void:
	# drop a copy of a magazine / weapon part mesh
	var mi = mesh_node as MeshInstance3D
	if mi == null:
		return
	var d: Array = debris[di]; di = (di + 1) % debris.size()
	var m: MeshInstance3D = d[0]
	m.mesh = mi.mesh; m.scale = Vector3.ONE; m.visible = true
	m.global_transform = xf
	d[1] = 6.0; d[2] = v; d[3] = Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6)); d[4] = _floor_y(xf.origin)

func _debris(mesh: Mesh, p: Vector3, v: Vector3, s: float, _x: float) -> void:
	if mesh == null:
		return
	var d: Array = debris[di]; di = (di + 1) % debris.size()
	var m: MeshInstance3D = d[0]
	m.mesh = mesh; m.visible = true
	m.global_position = p; m.scale = Vector3.ONE * s
	d[1] = 2.5; d[2] = v; d[3] = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20)); d[4] = _floor_y(p)

func _floor_y(p: Vector3) -> float:
	if space == null:
		space = get_world_3d().direct_space_state
	var q = PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.2, 0), p + Vector3(0, -4, 0), 1)
	var r = space.intersect_ray(q)
	return r.position.y if r else p.y - 1.5

func _process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_process_x(dt)
	PROF.add("fx", _pt0)

func _process_x(dt: float) -> void:
	if light_t > 0.0:
		light_t -= dt
		if light_t <= 0.0:
			light.light_energy = 0.0
	for t in tracers:
		if t[1] > 0.0:
			t[1] -= dt
			if t[1] <= 0.0:
				(t[0] as MeshInstance3D).visible = false
			else:
				_tracer_pose(t, 1.0 - t[1] / t[4])
	for q in puffs:
		if q[1] > 0.0:
			q[1] -= dt
			var mi: MeshInstance3D = q[0]
			if q[1] <= 0.0:
				mi.visible = false
				continue
			var k: float = 1.0 - q[1] / q[2]
			mi.global_position += (q[3] as Vector3) * dt
			q[3] = (q[3] as Vector3) * (1.0 - dt * 4.0)
			var s: float = q[4] * (0.6 + k * 1.4)
			mi.scale = Vector3(s, s, s) / 0.3
	for d in debris:
		if d[1] > 0.0:
			d[1] -= dt
			var m: MeshInstance3D = d[0]
			if d[1] <= 0.0:
				m.visible = false
				continue
			var v: Vector3 = d[2]
			if m.global_position.y > d[4] + 0.02 or v.y > 0.0:
				v.y -= 14.0 * dt
				m.global_position += v * dt
				m.rotate_x(d[3].x * dt); m.rotate_z(d[3].z * dt)
				if m.global_position.y < d[4] + 0.02:
					if v.y < -3.0 and m.mesh == casing_mesh:
						get_parent().audio.casing(m.global_position)
					m.global_position.y = d[4] + 0.02
					v = Vector3(v.x * 0.3, -v.y * 0.25 if abs(v.y) > 1.5 else 0.0, v.z * 0.3)
					d[3] = (d[3] as Vector3) * 0.4
				d[2] = v

# shader warm-up: draw every FX material once, microscopic, in front of the camera (no visible pop)
var warm_nodes: Array = []
func prewarm(p: Vector3) -> void:
	if warm_nodes.is_empty():
		for mat in [m_tracer, m_spark, m_dust, m_blood, m_hole]:
			var mi = MeshInstance3D.new(); var qm = QuadMesh.new(); qm.size = Vector2(0.002, 0.002)
			mi.mesh = qm; mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi); warm_nodes.append(mi)
		if casing_mesh:
			var c = MeshInstance3D.new(); c.mesh = casing_mesh; c.scale = Vector3.ONE * 0.05; add_child(c); warm_nodes.append(c)
	for n in warm_nodes:
		n.visible = true; n.global_position = p
	light.global_position = p; light.light_energy = 0.001; light_t = 0.05

func prewarm_end() -> void:
	for n in warm_nodes:
		n.queue_free()
	warm_nodes.clear()
