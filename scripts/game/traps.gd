## t109u TRAP HOUSE: tripwires across doorways, rigged interior doors, guard dogs (dog.gd).
## Built from the mission layout (deterministic per mission id, so host + client place the same wires).
## Host / single-player decides triggers; co-op: blasts go to the client as raid_fx("TRAP", i), state rides pack_state "tr".
##   [G] within 1.6 m of a wire or a rigged door = cut it / pull the charge. Walking through a wire or opening / kicking a
##   rigged door = blast (players only - the crew knows where their traps are; the squad steps over).
extends RefCounted

const DOG = preload("res://scripts/game/dog.gd")
var R
var L
var wires: Array = []        # {a, b, mid, armed, node}
var rdoors: Array = []       # {name, armed, node}
var spec := {}
var mat_w: StandardMaterial3D
var mat_c: StandardMaterial3D
var mat_led: StandardMaterial3D
var led_t := 0.0
var dogs: Array = []

func setup(raid, sp: Dictionary, id: String) -> void:
	R = raid; L = raid.L; spec = sp
	var rng := RandomNumberGenerator.new(); rng.seed = hash("traps|" + id)
	mat_w = StandardMaterial3D.new(); mat_w.albedo_color = Color(0.85, 0.85, 0.8); mat_w.emission_enabled = true
	mat_w.emission = Color(0.8, 0.8, 0.75); mat_w.emission_energy_multiplier = 0.55; mat_w.metallic = 0.8
	mat_c = StandardMaterial3D.new(); mat_c.albedo_color = Color(0.2, 0.3, 0.12); mat_c.roughness = 0.6
	mat_led = StandardMaterial3D.new(); mat_led.albedo_color = Color(1, 0.1, 0.05); mat_led.emission_enabled = true
	mat_led.emission = Color(1, 0.1, 0.05); mat_led.emission_energy_multiplier = 3.0
	var street := ["street", "sidealley", "backalley"]
	# tripwires: inside door / arch openings (2-point portals between two interior rooms)
	var cand: Array = []
	for pr in R.PORTALS:
		if String(pr[0]) in street or String(pr[1]) in street: continue
		if (pr[2] as Array).size() != 2: continue
		if String(pr[3]) in ["front", "back0", "fire"]: continue
		cand.append(pr)
	cand.sort_custom(func(a, b): return str(a[0]) + str(a[1]) < str(b[0]) + str(b[1]))
	for i in range(cand.size() - 1, 0, -1):
		var j := rng.randi_range(0, i); var t = cand[i]; cand[i] = cand[j]; cand[j] = t
	var used_rooms := {}
	for pr in cand:
		if wires.size() >= int(sp.get("wires", 2)): break
		var p0: Vector3 = pr[2][0]; var p1: Vector3 = pr[2][1]
		var mid := (p0 + p1) * 0.5
		var dv := p1 - p0; dv.y = 0
		if dv.length() < 0.3: continue
		dv = dv.normalized()
		var perp := Vector3(-dv.z, 0, dv.x)
		var a := mid - perp * 0.48 + Vector3(0, 0.14, 0); var b := mid + perp * 0.48 + Vector3(0, 0.14, 0)
		var n := Node3D.new(); R.interior.add_child(n)
		var wm := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.012, 0.012, 0.96); wm.mesh = bm
		wm.material_override = mat_w; n.add_child(wm); wm.position = mid + Vector3(0, 0.14, 0)
		wm.rotation.y = atan2(perp.x, perp.z)
		_mbox(n, a + Vector3(0, -0.02, 0), Vector3(0.09, 0.15, 0.09), mat_c)        # the frag can on the frame
		_mbox(n, b, Vector3(0.03, 0.03, 0.03), mat_w)
		wires.append({"a": a, "b": b, "mid": mid, "armed": true, "node": n, "room": String(pr[0])})
		used_rooms[String(pr[3])] = true
	# rigged doors: interior doors that start shut and are not the way in
	var dc: Array = []
	for d in R.doors:
		if d.name in ["front", "back0", "fire", R.edoor] or d.open or used_rooms.has(d.name): continue
		dc.append(d)
	for i in range(dc.size() - 1, 0, -1):
		var j2 := rng.randi_range(0, i); var t2 = dc[i]; dc[i] = dc[j2]; dc[j2] = t2
	for d in dc:
		if rdoors.size() >= int(sp.get("doors", 1)): break
		var piv: Node3D = d.piv
		var n2 := Node3D.new(); piv.add_child(n2)
		_mbox(n2, Vector3(float(d.w) - 0.2, 1.25, 0.07), Vector3(0.14, 0.2, 0.06), mat_c)       # charge taped by the knob
		_mbox(n2, Vector3(float(d.w) - 0.2, 1.38, 0.1), Vector3(0.025, 0.025, 0.025), mat_led)
		rdoors.append({"name": d.name, "armed": true, "node": n2})
	print("TRAPS %s wires=%d doors=%d dogs=%d" % [id, wires.size(), rdoors.size(), int(sp.get("dogs", 0))])

func _mbox(par: Node3D, c: Vector3, s: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = s; mi.mesh = bm
	mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	par.add_child(mi); mi.position = c

## dogs (single-player only - they don't replicate): lying near a guard post, up on a noise or a sight
func spawn_dogs() -> void:
	if R.netc: return       # t109u phase 3: the host runs the dogs in co-op, the client gets ghosts
	var n := int(spec.get("dogs", 0))
	var posts: Array = []
	for g in R.guards:
		if g != R.hvt and R.lp(g).y > -1.3 and R.lp(g).y < 1.4: posts.append(g.post)
	for i in mini(n, posts.size()):
		var p: Vector3 = posts[(i * 3 + 1) % posts.size()]
		var off := Vector3(0.7, 0.05, 0.4)
		var sp := p + off
		var q := PhysicsPointQueryParameters3D.new(); q.position = sp + Vector3(0, 0.4, 0); q.collision_mask = 1
		if not L.get_world_3d().direct_space_state.intersect_point(q, 1).is_empty(): sp = p + Vector3(0, 0.05, 0)
		var d = DOG.new()
		d.position = sp
		L.add_child(d)
		d.setup_dog(L, R)
		L.npcs.append(d); R.guards.append(d); dogs.append(d)

func _feet() -> Array:
	var a: Array = [L.player]
	if R.coop and L.net:
		for pp in L.net.puppet_list():
			if pp.has_data and not pp.dead: a.append(pp)
	return a

func tick(dt: float) -> void:
	led_t += dt
	mat_led.emission_energy_multiplier = 3.0 if fmod(led_t, 0.9) < 0.12 else 0.4
	for i in wires.size():
		var w: Dictionary = wires[i]
		if not w.armed: continue
		for f in _feet():
			if f.dead: continue
			var p: Vector3 = R.lp(f)
			if absf(p.y - w.a.y) > 1.0: continue
			if Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(w.a.x, w.a.z), Vector2(w.b.x, w.b.z)).distance_to(Vector2(p.x, p.z)) < 0.26:
				blow(i); break

func near_armed(p: Vector3, r: float) -> bool:
	p = R.LP(p)          # t130u: callers pass world positions (bot.gd); the traps live in the house frame
	for w in wires:
		if w.armed and absf(p.y - w.a.y) < 1.3 and Vector2(p.x - w.mid.x, p.z - w.mid.z).length() < r: return true
	for d in rdoors:
		if d.armed and R.door_by.has(d.name):
			var c: Vector3 = R._dc(R.door_by[d.name])
			if absf(p.y - c.y) < 1.3 and Vector2(p.x - c.x, p.z - c.z).length() < r: return true
	return false

func prompt_at(p: Vector3) -> String:
	for w in wires:
		if w.armed and absf(p.y - w.a.y) < 1.3 and Vector2(p.x - w.mid.x, p.z - w.mid.z).length() < 1.9: return "[G] CUT THE TRIPWIRE"
	for d in rdoors:
		if d.armed and R.door_by.has(d.name):
			var c: Vector3 = R._dc(R.door_by[d.name])
			if absf(p.y - c.y) < 1.3 and Vector2(p.x - c.x, p.z - c.z).length() < 1.7: return "[G] PULL THE CHARGE OFF THE DOOR"
	return ""

## [G]: disarm whatever armed trap is within reach (true = the press was used)
func use_at(p: Vector3) -> bool:
	for i in wires.size():
		var w: Dictionary = wires[i]
		if w.armed and absf(p.y - w.a.y) < 1.3 and Vector2(p.x - w.mid.x, p.z - w.mid.z).length() < 1.6:
			w.armed = false; (w.node as Node3D).visible = false
			R._say("WIRE CUT - PIN'S BACK IN THE FRAG", 1.6); L.audio.play("ui", 0)
			print("TRAPCUT wire %d" % i)
			return true
	for k in rdoors.size():
		var d: Dictionary = rdoors[k]
		if not d.armed or not R.door_by.has(d.name): continue
		var c: Vector3 = R._dc(R.door_by[d.name])
		if absf(p.y - c.y) < 1.3 and Vector2(p.x - c.x, p.z - c.z).length() < 1.6:
			d.armed = false; (d.node as Node3D).visible = false
			R._say("DOOR WAS RIGGED - CHARGE PULLED", 1.6); L.audio.play("ui", 0)
			print("TRAPCUT door %s" % d.name)
			return true
	return false

func door_rigged(nm: String) -> bool:
	for d in rdoors:
		if d.name == nm and d.armed: return true
	return false

func blow_door(nm: String) -> void:
	for k in rdoors.size():
		if rdoors[k].name == nm and rdoors[k].armed: blow(100 + k)

## i < 100: wire i, i >= 100: rigged door i-100. Host / single-player.
func blow(i: int) -> void:
	var c: Vector3
	if i >= 100:
		var d: Dictionary = rdoors[i - 100]
		if not d.armed: return
		d.armed = false; (d.node as Node3D).visible = false
		c = R._dc(R.door_by[d.name]) + Vector3(0, 1.0, 0)
		R.open_door(R.door_by[d.name], c, 30.0); R.door_by[d.name].blown = true
	else:
		var w: Dictionary = wires[i]
		if not w.armed: return
		w.armed = false; (w.node as Node3D).visible = false
		c = w.a + Vector3(0, 0.3, 0)
	c = R.G(c)
	print("TRAPBLAST %d at=(%.1f,%.1f,%.1f)" % [i, c.x, c.y, c.z])
	if R.coop and L.net: L.net.raid_fx("TRAP", i)
	fx(c)
	L.notify_noise(c, 20.0)
	for n in L.npcs:
		if n.team == "enemy" and not n.dead and n.global_position.distance_to(c) < 2.2:
			n.take_damage(80.0, (n.global_position - c).normalized(), false, null)

## blast look + damage to the LOCAL player (each side hurts itself)
func fx(c: Vector3) -> void:
	L.audio.play3d("breach_boom", c, 3.0, 0.05)
	for k in 5: L.fx.puff(c + Vector3(randf_range(-0.5, 0.5), randf_range(0.0, 0.6), randf_range(-0.5, 0.5)), "dust", Vector3.UP)
	L.fx.flash_light(c, 7.0)
	var d: float = L.player.global_position.distance_to(c)
	if d < 3.6 and not L.player.dead:
		L.player.take_damage(75.0 * (1.0 - d / 3.6) + 12.0, c)
		L.player.shake = 1.2
	R._say("TRIPWIRE!" if d < 8.0 else "", 1.2)

func client_fx(i: int) -> void:
	var c: Vector3
	if i >= 100 and i - 100 < rdoors.size():
		var d: Dictionary = rdoors[i - 100]; d.armed = false; (d.node as Node3D).visible = false
		c = R._dc(R.door_by[d.name]) + Vector3(0, 1.0, 0)
	elif i < wires.size():
		var w: Dictionary = wires[i]; w.armed = false; (w.node as Node3D).visible = false
		c = w.a + Vector3(0, 0.3, 0)
	else: return
	fx(R.G(c))

func mask() -> int:
	var m := 0
	for i in wires.size(): if not wires[i].armed: m |= 1 << i
	for k in rdoors.size(): if not rdoors[k].armed: m |= 1 << (16 + k)
	return m

func apply_mask(m: int) -> void:
	for i in wires.size():
		if m & (1 << i) and wires[i].armed: wires[i].armed = false; (wires[i].node as Node3D).visible = false
	for k in rdoors.size():
		if m & (1 << (16 + k)) and rdoors[k].armed: rdoors[k].armed = false; (rdoors[k].node as Node3D).visible = false

func armed_left() -> int:
	var c := 0
	for w in wires: if w.armed: c += 1
	for d in rdoors: if d.armed: c += 1
	return c
