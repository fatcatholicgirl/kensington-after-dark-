extends Node
## Boss lairs on the Market-Frankford El over Kensington Ave.
## Somerset, Allegheny and Tioga sit in the gaps between El columns, in the
## avenue itself. The sidewalks here are already row houses, and the real
## Allegheny headhouse is left where it is. Each lair is its own fight:
## street booth, stair, mezzanine, platform, then the open track.
## The boss falls back at 66% and 33% health. A train warns, then kills
## anyone standing on the track. Block-mission ids and doors are not used.

const PHASE_HP := [0.66, 0.33]
const CYCLE := 16.0
const WARN_AT := 11.2
const SWEEP_AT := 14.4
const SWEEP_LEN := 1.6
const TRACK_Z := -3.4
const TRACK_Y := 11.55
const TRAIN_Y := 12.85
const PAY := 400

var world
var L
var lairs: Array = []
var active := ""
var root: Node3D
var boss = null
var adds: Array = []
var phase := 0
var train: MeshInstance3D
var train_light: OmniLight3D
var train_lamp: MeshInstance3D
var train_clock := 0.0
var warning := false
var horned := false
var loot: Node3D
var loot_ready := false
var paid := 0
var boss_title := ""
var boss_hp := 0.0
var boss_max := 1.0
var sync_t := 0.0
var caller_t := 0.0

func setup(host, level) -> void:
	world = host
	L = level
	var ef: Dictionary = world.W.el_frame
	var a := Vector2(ef.a[0], ef.a[1])
	var t := Vector2(ef.t[0], ef.t[1])
	var n := Vector2(ef.n[0], ef.n[1])
	# s is metres along the El. Column pairs leave a gap centred near these
	# values (Allegheny station is s≈322, Tioga s≈1047). Somerset is the
	# same line, south of Allegheny, inside this map.
	var defs = [
		{"id": "EL-SOMERSET", "s": 168.6, "name": "Somerset", "boss": "MA CHEN", "style": "shotgun"},
		{"id": "EL-ALLEGHENY", "s": 297.0, "name": "Allegheny", "boss": "JIN THE ROOF", "style": "sniper"},
		{"id": "EL-TIOGA", "s": 987.7, "name": "Tioga", "boss": "UNCLE BAO", "style": "caller"},
	]
	for d in defs:
		var door := _pt(a, t, n, float(d.s), 5.0)
		# +Z is across the avenue, toward +n. The rooms run the other way,
		# staying between the column lines instead of inside the houses.
		var basis := Basis(Vector3(t.x, 0, t.y), Vector3.UP, Vector3(n.x, 0, n.y))
		lairs.append({
			"id": d.id, "s": d.s, "name": d.name, "boss": d.boss, "style": d.style,
			"door": door, "basis": basis, "cleared": false,
		})
		_kiosk(d, door, basis)
	print("EL LAIRS %d  %s" % [lairs.size(), _ids()])

func _ids() -> String:
	var s := ""
	for r in lairs:
		s += str(r.id) + " "
	return s

func _pt(a: Vector2, t: Vector2, n: Vector2, s: float, lateral: float) -> Vector3:
	var p := a + t * s + n * lateral
	return Vector3(p.x, 0.05, p.y)

func by_id(id: String) -> Dictionary:
	for r in lairs:
		if r.id == id:
			return r
	return {}

func to_save() -> Dictionary:
	var d := {}
	for r in lairs:
		if r.cleared:
			d[r.id] = true
	return d

func from_save(d) -> void:
	if typeof(d) != TYPE_DICTIONARY:
		return
	for r in lairs:
		r.cleared = bool(d.get(r.id, false))

func tick(dt: float) -> void:
	_prompt()
	if active == "":
		return
	var client: bool = L.net != null and L.net.is_client()
	if client:
		_train_visual()
		return
	_boss_tick(dt)
	_train_tick(dt)
	_loot_tick()
	_sync(dt)

func _prompt() -> void:
	if L.hud == null or L.player == null or active != "":
		return
	var p: Vector3 = L.player.global_position
	for r in lairs:
		if p.distance_to(r.door) < 2.6 and absf(p.y - r.door.y) < 2.0:
			if L.hud.prompt == "":
				var tag := "CLEARED" if r.cleared else "BOSS"
				L.hud.prompt = "[E]  %s STATION   %s" % [str(r.name).to_upper(), tag]
			if Input.is_action_just_pressed("use"):
				if L.net != null and L.net.is_client():
					L.net.el_request(r.id)
				else:
					open_lair(r.id)
			return

func open_lair(id: String, remote: bool = false) -> void:
	var r := by_id(id)
	if r.is_empty():
		return
	if active == id and root != null:
		return
	close_lair(false)
	active = id
	phase = 0
	caller_t = 0.0
	boss_title = r.boss
	boss_hp = 1.0
	boss_max = 1.0
	train_clock = 0.0
	warning = false
	horned = false
	loot_ready = false
	_build(r)
	if not remote:
		_spawn_boss(r)
		if L.net != null and L.net.is_host():
			L.net.el_open(id)
	if L.hud:
		L.hud.say("%s  -  %s" % [str(r.name).to_upper(), r.boss], 2.4)
		L.hud.prompt = ""

func close_lair(tell_net: bool = true) -> void:
	if boss != null and is_instance_valid(boss):
		L.npcs.erase(boss)
		boss.queue_free()
	boss = null
	for n in adds:
		if is_instance_valid(n):
			L.npcs.erase(n)
			n.queue_free()
	adds.clear()
	if loot != null and is_instance_valid(loot):
		loot.queue_free()
	loot = null
	loot_ready = false
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	if tell_net and active != "" and L.net != null and L.net.is_host():
		L.net.el_close(active)
	active = ""
	boss_title = ""
	phase = 0
	warning = false

func _kiosk(d: Dictionary, door: Vector3, basis: Basis) -> void:
	var k := Node3D.new()
	k.name = str(d.id)
	world.add_child(k)
	k.global_position = door
	k.global_basis = basis
	_mesh(k, Vector3(-1.5, 1.5, 0.2), Vector3(0.22, 3.0, 1.6), Color(0.16, 0.15, 0.13))
	_mesh(k, Vector3(1.5, 1.5, 0.2), Vector3(0.22, 3.0, 1.6), Color(0.16, 0.15, 0.13))
	_mesh(k, Vector3(0, 2.9, 0.2), Vector3(3.2, 0.28, 1.6), Color(0.22, 0.16, 0.12))
	var lab := Label3D.new()
	lab.text = str(d.name).to_upper()
	lab.font_size = 48
	lab.position = Vector3(0, 3.4, 0.7)
	lab.modulate = Color(0.93, 0.78, 0.28)
	lab.outline_modulate = Color(0, 0, 0)
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	k.add_child(lab)

func _build(r: Dictionary) -> void:
	root = Node3D.new()
	root.name = "ElLair"
	world.add_child(root)
	root.global_position = r.door
	root.global_basis = r.basis
	var conc := Color(0.42, 0.40, 0.36)
	var steel := Color(0.16, 0.18, 0.2)
	var yellow := Color(0.78, 0.64, 0.16)
	# Booth against the curb, a stair up the avenue, a mezzanine, then the
	# platform clear of the real El deck (that mesh sits around y=9).
	_box(root, Vector3(-2.6, 0.16, 0.35), Vector3(2.4, 0.24, 2.4), conc)
	_stair(Vector3(-1.2, 0.4, 0.35), Vector3(2.6, 4.65, 0.35), 8, 1.6, conc)
	_box(root, Vector3(2.3, 4.73, -0.15), Vector3(2.6, 0.24, 3.2), conc)
	_box(root, Vector3(3.45, 6.1, -0.15), Vector3(0.16, 2.6, 3.2), steel)
	_mesh(root, Vector3(1.5, 5.45, 0.5), Vector3(0.8, 1.05, 0.4), Color(0.24, 0.2, 0.16))
	_stair(Vector3(3.1, 5.05, -0.7), Vector3(-3.3, 12.0, -0.7), 12, 1.6, conc)
	_box(root, Vector3(0.0, 12.13, -0.7), Vector3(8.0, 0.24, 3.4), conc)
	_box(root, Vector3(0.0, 12.32, -2.3), Vector3(8.0, 0.12, 0.22), yellow)
	_box(root, Vector3(0.0, TRACK_Y, TRACK_Z), Vector3(16.0, 0.16, 2.3), Color(0.1, 0.1, 0.11))
	_mesh(root, Vector3(0.0, TRACK_Y + 0.16, TRACK_Z - 0.5), Vector3(16.0, 0.08, 0.08), Color(0.62, 0.56, 0.4))
	_mesh(root, Vector3(0.0, TRACK_Y + 0.16, TRACK_Z + 0.5), Vector3(16.0, 0.08, 0.08), Color(0.62, 0.56, 0.4))
	for x in [-2.4, 0.6]:
		_box(root, Vector3(x, 12.85, -0.2), Vector3(1.0, 1.1, 0.4), Color(0.26, 0.22, 0.18))
	if r.style == "sniper":
		_box(root, Vector3(2.4, 12.85, -1.0), Vector3(2.8, 1.1, 1.4), Color(0.12, 0.32, 0.16))
	train = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(7.2, 2.3, 2.1)
	train.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.12, 0.08)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	train.material_override = mat
	train.position = Vector3(-24, TRAIN_Y, TRACK_Z)
	root.add_child(train)
	train_light = OmniLight3D.new()
	train_light.light_color = Color(1.0, 0.55, 0.15)
	train_light.omni_range = 14.0
	train_light.light_energy = 0.0
	train_light.shadow_enabled = false
	train.add_child(train_light)
	train_light.position = Vector3(3.3, 0.35, 0)
	train_lamp = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.45, 0.28, 0.12)
	train_lamp.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(1.0, 0.85, 0.3)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.7, 0.15)
	lmat.emission_energy_multiplier = 6.0
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	train_lamp.material_override = lmat
	train_lamp.position = Vector3(3.55, 0.45, 0.7)
	train_lamp.visible = false
	train.add_child(train_lamp)

func _mesh(parent: Node3D, at: Vector3, size: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.material_override = _mat(col)
	parent.add_child(mi)

func _mat(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat

func _box(parent: Node3D, at: Vector3, size: Vector3, col: Color) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = at
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col)
	body.add_child(mi)

## Flat treads for the eye, one slope for the feet. Built in lair-local space.
func _stair(a: Vector3, b: Vector3, count: int, width: float, col: Color) -> void:
	var delta: Vector3 = b - a
	var dir: Vector3 = delta.normalized()
	var up: Vector3 = (Vector3.UP - dir * dir.dot(Vector3.UP)).normalized()
	var side: Vector3 = up.cross(dir).normalized()
	var body := StaticBody3D.new()
	root.add_child(body)
	body.transform = Transform3D(Basis(side, up, dir), (a + b) * 0.5)
	var sh := BoxShape3D.new()
	sh.size = Vector3(width, 0.22, delta.length() + 0.35)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	var tread_col := Color(0.72, 0.68, 0.58)
	var rail := Color(0.22, 0.24, 0.26)
	var run_x := absf(b.x - a.x) / float(count)
	for i in count:
		var u := (float(i) + 0.5) / float(count)
		var p: Vector3 = a.lerp(b, u) + Vector3(0, 0.2, 0)
		_mesh(root, p + Vector3(0, -0.14, 0), Vector3(run_x * 0.94, 0.52, width * 0.98), tread_col)
		if i % 3 == 0:
			_mesh(root, p + Vector3(0, 0.55, width * 0.5), Vector3(0.1, 1.1, 0.1), rail)
			_mesh(root, p + Vector3(0, 0.55, -width * 0.5), Vector3(0.1, 1.1, 0.1), rail)

func _spawn_boss(r: Dictionary) -> void:
	var arch := "heavy"
	var wid := "glock17"
	var hp := 460.0
	if r.style == "sniper":
		arch = "sniper"
		wid = "fn_fal"
		hp = 300.0
	elif r.style == "caller":
		arch = "rifleman"
		wid = "mp5"
		hp = 360.0
	boss = L.spawn_npc("hst_boss", wid, "enemy", arch, _anchor(0), 0.0)
	if boss == null:
		return
	boss.max_hp = hp
	boss.hp = hp
	boss_hp = hp
	boss_max = hp
	boss.set_meta("el_boss", r.id)
	if r.style == "shotgun":
		boss.armor = 140.0          # no shotgun in the locker; a slow armored heavy
		boss.speed_mul = 0.62
	if r.style == "caller":
		_wave()

func _anchor(ph: int) -> Vector3:
	var local := Vector3(-2.6, 0.7, 0.35)
	if ph == 1:
		local = Vector3(2.0, 5.25, -0.15)
	elif ph >= 2:
		var r := by_id(active)
		if not r.is_empty() and r.style == "sniper":
			local = Vector3(2.4, 13.55, -1.0)       # roof of the parked car
		else:
			local = Vector3(-1.4, 12.6, -0.7)
	return root.global_transform * local

## World points a body can stand on: street, mezzanine, platform.
func pads() -> Array:
	var out: Array = []
	if root == null:
		return out
	out.append(root.global_transform * Vector3(-2.6, 1.05, 0.35))
	out.append(root.global_transform * Vector3(2.0, 5.55, -0.15))
	out.append(root.global_transform * Vector3(-1.2, 12.95, -0.7))
	return out

func track_point(x: float) -> Vector3:
	return root.global_transform * Vector3(x, TRACK_Y + 0.5, TRACK_Z)

func _boss_tick(_dt: float) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	if boss.dead:
		_on_dead()
		return
	boss_hp = float(boss.hp)
	boss_max = maxf(1.0, float(boss.max_hp))
	var frac: float = boss_hp / boss_max
	var want := 0
	if frac <= PHASE_HP[1]:
		want = 2
	elif frac <= PHASE_HP[0]:
		want = 1
	if want > phase:
		phase = want
		var r := by_id(active)
		boss.global_position = _anchor(phase)
		boss.velocity = Vector3.ZERO
		var where := "THE MEZZANINE"
		if phase == 2 and r.style == "sniper":
			where = "THE TRAIN CAR"
		elif phase == 2:
			where = "THE PLATFORM"
		if L.hud:
			L.hud.say("%s FALLS BACK  -  %s" % [r.boss, where], 2.0)
		if r.style == "caller":
			_wave()
	var leash: float = 2.2 if str(by_id(active).get("style", "")) == "sniper" else 6.5
	var anchor: Vector3 = _anchor(phase)
	if boss.global_position.distance_to(anchor) > leash:
		boss.global_position = anchor
		boss.velocity = Vector3.ZERO
	if by_id(active).style == "caller":
		caller_t += _dt
		if caller_t >= 8.0:
			caller_t = 0.0
			var live := 0
			for n in adds:
				if is_instance_valid(n) and not n.dead:
					live += 1
			if live < 4:
				_wave()

func _wave() -> void:
	if root == null:
		return
	var spot: Vector3 = root.global_transform * Vector3(1.4, 5.3, 0.2)
	for i in 3:
		var n = L.spawn_npc("hst_enforcer", "glock17", "enemy", "rusher", spot + Vector3(0, 0.05, i * 0.7), 0.0)
		if n != null:
			adds.append(n)
	var rail: Vector3 = track_point(0.0)
	var on_rail = L.spawn_npc("hst_enforcer", "glock17", "enemy", "rusher", rail, 0.0)
	if on_rail != null:
		adds.append(on_rail)

func _on_dead() -> void:
	var r := by_id(active)
	if r.is_empty():
		boss = null
		return
	if not r.cleared:
		r.cleared = true
		boss_hp = 0.0
		_drop_loot()
		if L.hud:
			L.hud.say("%s DOWN   $%d AND A CRATE" % [r.boss, PAY], 3.0)
		if L.net != null and L.net.is_host():
			L.net.el_state(pack_state())
	boss = null

func _drop_loot() -> void:
	loot = Node3D.new()
	root.add_child(loot)
	loot.position = Vector3(0.4, 12.55, -0.7)
	_mesh(loot, Vector3.ZERO, Vector3(0.7, 0.4, 0.42), Color(0.5, 0.34, 0.12))
	loot_ready = true

func _loot_tick() -> void:
	if not loot_ready or loot == null or not is_instance_valid(loot) or L.player == null:
		return
	if L.player.global_position.distance_to(loot.global_position) < 1.7:
		L.give_ammo(true)
		paid += PAY
		if L.hud:
			L.hud.say("BOSS DROP   $%d   FRAGS AND MAGS" % PAY, 2.2)
		loot.queue_free()
		loot = null
		loot_ready = false

func _train_tick(dt: float) -> void:
	train_clock += dt
	var cycle := fmod(train_clock, CYCLE)
	var now_warn: bool = cycle >= WARN_AT and cycle < SWEEP_AT
	if now_warn and not horned:
		horned = true
		if L.audio:
			L.audio.play("ui", 4.0, 0.0)
		if L.hud:
			L.hud.say("TRAIN   -   OFF THE TRACK", 1.5)
	if cycle < WARN_AT:
		horned = false
	warning = now_warn
	_train_visual()
	if cycle >= SWEEP_AT:
		_train_hurt()

func _train_visual() -> void:
	if train == null or not is_instance_valid(train):
		return
	var cycle := fmod(train_clock, CYCLE)
	if cycle >= SWEEP_AT:
		var u := clampf((cycle - SWEEP_AT) / SWEEP_LEN, 0.0, 1.0)
		train.position = Vector3(lerpf(-12.0, 12.0, u), TRAIN_Y, TRACK_Z)
	elif warning:
		train.position = Vector3(-10.0, TRAIN_Y, TRACK_Z)
	else:
		train.position = Vector3(-24.0, TRAIN_Y, TRACK_Z)
	if train_light != null:
		var blink: bool = warning and fmod(train_clock, 0.28) < 0.14
		train_light.light_energy = 6.0 if blink else 0.0
		if train_lamp != null:
			train_lamp.visible = blink

func _train_hurt() -> void:
	if root == null or train == null:
		return
	var center: Vector3 = train.global_position
	var victims: Array = []
	if L.player and not L.player.dead:
		victims.append(L.player)
	for n in L.npcs:
		if is_instance_valid(n) and not n.dead:
			victims.append(n)
	for body in victims:
		var local: Vector3 = root.global_transform.affine_inverse() * body.global_position
		if absf(local.z - TRACK_Z) > 1.35:
			continue
		if local.y < TRACK_Y - 0.2 or local.y > TRACK_Y + 2.8:
			continue
		if absf(local.x - train.position.x) > 3.8:
			continue
		if body == L.player:
			body.take_damage(180.0, center)
		else:
			body.take_damage(900.0, center - body.global_position, false, null)

func pack_state() -> PackedFloat32Array:
	var cleared := 0.0
	var r := by_id(active)
	if not r.is_empty() and r.cleared:
		cleared = 1.0
	return PackedFloat32Array([
		boss_hp, boss_max, float(phase), train_clock, 1.0 if warning else 0.0, 1.0 if loot_ready else 0.0, cleared,
	])

func apply_state(d: PackedFloat32Array) -> void:
	if d.size() < 6:
		return
	boss_hp = d[0]
	boss_max = maxf(1.0, d[1])
	var want := int(d[2])
	if want != phase and boss != null and is_instance_valid(boss) and root != null:
		boss.global_position = _anchor(want)
		boss.velocity = Vector3.ZERO
	phase = want
	train_clock = d[3]
	warning = d[4] > 0.5
	if d.size() > 6 and d[6] > 0.5:
		var r := by_id(active)
		if not r.is_empty():
			r.cleared = true
			boss_hp = 0.0
	_train_visual()

func _sync(dt: float) -> void:
	if L.net == null or not L.net.is_host() or active == "":
		return
	sync_t += dt
	if sync_t < 0.15:
		return
	sync_t = 0.0
	L.net.el_state(pack_state())

func place_train_on(body) -> void:
	if root == null or train == null or body == null:
		return
	var local: Vector3 = root.global_transform.affine_inverse() * body.global_position
	train.position = Vector3(local.x, TRAIN_Y, TRACK_Z)
	train_clock = SWEEP_AT + 0.05
	warning = false
