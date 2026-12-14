## t138u objective beacon: a big glowing down-arrow that bobs + spins over a thing you grab to finish a mission
## (stronghold duffel, courier package, register cash, VIN book, stash, hostage). PS2 style: unshaded, no fog, no
## light, 3 tiny meshes sharing 2 materials -> reads day and night from down the block at ~0 cost.
extends Node3D

static var _m_arrow: StandardMaterial3D = null
static var _m_ring: StandardMaterial3D = null
static var _mesh_cone: CylinderMesh = null
static var _mesh_shaft: CylinderMesh = null
static var _mesh_ring: TorusMesh = null

var t := 0.0
var h := 1.5          # arrow tip height above this node
var arrow: Node3D
var ring: MeshInstance3D

static func _mats() -> void:
	if _m_arrow != null: return
	_m_arrow = StandardMaterial3D.new()
	_m_arrow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_m_arrow.albedo_color = Color(1.0, 0.82, 0.12)
	_m_arrow.disable_fog = true
	_m_arrow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_ring = StandardMaterial3D.new()
	_m_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_m_ring.albedo_color = Color(1.0, 0.9, 0.3, 0.75)
	_m_ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_m_ring.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_m_ring.disable_fog = true
	_m_ring.no_depth_test = false
	_mesh_cone = CylinderMesh.new(); _mesh_cone.top_radius = 0.30; _mesh_cone.bottom_radius = 0.0; _mesh_cone.height = 0.42
	_mesh_cone.radial_segments = 6; _mesh_cone.rings = 1
	_mesh_shaft = CylinderMesh.new(); _mesh_shaft.top_radius = 0.1; _mesh_shaft.bottom_radius = 0.1; _mesh_shaft.height = 0.42
	_mesh_shaft.radial_segments = 6; _mesh_shaft.rings = 1
	_mesh_ring = TorusMesh.new(); _mesh_ring.inner_radius = 0.42; _mesh_ring.outer_radius = 0.52; _mesh_ring.rings = 16; _mesh_ring.ring_segments = 4

## make a beacon; `tip` = height of the arrow tip above the parent point, `ring_y` = ring height (-1 = no ring)
static func make(tip := 1.5, ring_y := 0.03) -> Node3D:
	_mats()
	var n = load("res://scripts/game/objmark.gd").new()
	n.name = "objmark"
	n.h = tip
	n.arrow = Node3D.new(); n.add_child(n.arrow)
	var c := MeshInstance3D.new(); c.mesh = _mesh_cone; c.material_override = _m_arrow; c.position = Vector3(0, 0.21, 0)
	var s := MeshInstance3D.new(); s.mesh = _mesh_shaft; s.material_override = _m_arrow; s.position = Vector3(0, 0.62, 0)
	for mi in [c, s]:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 90.0
		mi.layers = 3
		n.arrow.add_child(mi)
	if ring_y >= 0.0:
		n.ring = MeshInstance3D.new(); n.ring.mesh = _mesh_ring; n.ring.material_override = _m_ring
		n.ring.position = Vector3(0, ring_y, 0); n.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.ring.visibility_range_end = 45.0; n.ring.layers = 3
		n.add_child(n.ring)
	n.arrow.position = Vector3(0, tip, 0)
	return n

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	t += dt
	arrow.position.y = h + 0.18 + sin(t * 3.2) * 0.18
	arrow.rotation.y = t * 2.2
	if ring:
		var k := 1.0 + 0.12 * sin(t * 4.0)
		ring.scale = Vector3(k, 1.0, k)
