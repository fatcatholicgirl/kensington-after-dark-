## A non-damaging diversion for a held entrance. The host commits to a
## landing spot at release. A moving defender is never tracked in flight.
extends RefCounted

const FUSE := 1.65
const FLIGHT := 0.62
const RADIUS := 4.0
var left := 0.0
var start := Vector3.ZERO
var end := Vector3.ZERO
var visual: MeshInstance3D
var disoriented := 0.0
var landed := false

func arc(t: float) -> Vector3:
	return start.lerp(end, t) + Vector3.UP * (2.2 * t * (1.0 - t))

func try_throw(raid, n, to: Vector3) -> bool:
	var from: Vector3 = n.chest()
	var dist := from.distance_to(to)
	if dist < 3.7 or dist > 13.0 or absf(from.y - to.y - 1.25) > 1.25: return false
	var space = raid.L.get_world_3d().direct_space_state
	var aim := to + (from - to).normalized() * 1.45
	if not n._clear(from, to + Vector3.UP): return false
	var floor_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(aim + Vector3.UP, aim - Vector3.UP * 0.8, 1))
	if not floor_hit or floor_hit.normal.y < 0.8: return false
	start = from
	end = floor_hit.position + Vector3.UP * 0.12
	# Don't toss through a lintel, around a closed door, or down a stairwell.
	for i in 6:
		if not n._clear(arc(i/6.0), arc((i+1)/6.0)): return false
	launch(raid, start, end)
	if raid.coop: raid.L.net.retake_fx(start, end, false)
	return true

func launch(raid, origin: Vector3, landing: Vector3) -> void:
	start = origin
	end = landing
	left = FUSE
	landed = false
	if not visual:
		visual = MeshInstance3D.new()
		var can := CylinderMesh.new()
		can.top_radius = 0.065
		can.bottom_radius = 0.065
		can.height = 0.2
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("ffc55a")
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		can.material = paint
		visual.mesh = can
		raid.add_child(visual)
	visual.global_position = origin
	visual.show()
	raid.L.audio.play3d("frag_pin", origin, 0.0)

func tick(raid, dt: float) -> void:
	disoriented = maxf(0.0, disoriented - dt)
	if left <= 0.0: return
	left = maxf(0.0, left - dt)
	if not landed:
		var previous := visual.global_position
		var pos := arc(minf(1.0, (FUSE - left) / FLIGHT))
		# A door can swing shut between the throw and the bounce.
		var hit: Dictionary = raid.L.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(previous, pos, 1))
		if hit:
			end = hit.position + hit.normal * 0.1
			pos = end
		visual.global_position = pos
		visual.rotate_x(dt * 14.0)
		if hit or left <= FUSE - FLIGHT:
			landed = true
			raid.L.audio.play3d("frag_bounce", end, 0.0)
	if left <= 0.0 and not raid.netc:
		if raid.coop: raid.L.net.retake_fx(start, end, true)
		pop(raid, end)

func exposure(raid, eye: Vector3, forward: Vector3) -> float:
	var offset := end - eye
	var dist := offset.length()
	if dist >= RADIUS or forward.dot(offset.normalized()) < 0.1: return 0.0
	var query := PhysicsRayQueryParameters3D.create(end, eye, 1)
	if raid.L.get_world_3d().direct_space_state.intersect_ray(query): return 0.0
	return 1.0 - smoothstep(2.6, RADIUS, dist)

func pop(raid, at: Vector3) -> void:
	left = 0.0
	end = at
	if visual: visual.hide()
	var L = raid.L
	L.audio.play3d("flashbang", at, 0)
	L.fx.flash_light(at, 6.0)
	var pl = L.player
	var eye: Vector3 = pl.global_position + Vector3.UP * (1.0 if pl.crouched else 1.45)
	var amount := exposure(raid, eye, -L.cam.global_basis.z)
	if amount > 0 and not pl.dead:
		raid._flash = maxf(raid._flash, 0.72 * amount)
		disoriented = amount * 1.25
		pl.shake = maxf(pl.shake, 0.45 * amount)
	if raid.netc: return
	# The same cover and facing rules protect both teams.
	for n in raid.guards + L.squad:
		if n.dead or n.arch == "dog": continue
		var strength := exposure(raid, n._eyes(), n.facing())
		n.stun_t = maxf(n.stun_t, 1.65 * strength)
