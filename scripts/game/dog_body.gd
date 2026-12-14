## t109u phase 3: the box-built trap-house dog (dog.gd on the host + its co-op ghost). Local -z = nose.
extends RefCounted

## builds the body under par, returns the 4 leg pivots
static func build_body(par: Node3D) -> Array:
	var fur := StandardMaterial3D.new(); fur.albedo_color = Color(0.32, 0.25, 0.2); fur.roughness = 0.95
	var dk := StandardMaterial3D.new(); dk.albedo_color = Color(0.12, 0.1, 0.09)
	var col := StandardMaterial3D.new(); col.albedo_color = Color(0.75, 0.1, 0.08)
	_b(par, Vector3(0, 0.46, 0), Vector3(0.3, 0.3, 0.78), fur)          # torso
	_b(par, Vector3(0, 0.62, -0.46), Vector3(0.24, 0.24, 0.26), fur)    # head
	_b(par, Vector3(0, 0.56, -0.64), Vector3(0.14, 0.12, 0.14), dk)     # snout
	_b(par, Vector3(0, 0.52, -0.32), Vector3(0.27, 0.06, 0.07), col)    # collar
	_b(par, Vector3(0.08, 0.76, -0.42), Vector3(0.06, 0.08, 0.05), dk); _b(par, Vector3(-0.08, 0.76, -0.42), Vector3(0.06, 0.08, 0.05), dk)
	var tail := _b(par, Vector3(0, 0.56, 0.44), Vector3(0.05, 0.05, 0.24), fur); tail.rotation.x = 0.6
	var out: Array = []
	for lp in [Vector3(0.1, 0.0, -0.28), Vector3(-0.1, 0.0, -0.28), Vector3(0.1, 0.0, 0.28), Vector3(-0.1, 0.0, 0.28)]:
		var piv := Node3D.new(); par.add_child(piv); piv.position = lp + Vector3(0, 0.34, 0)
		_b(piv, Vector3(0, -0.17, 0), Vector3(0.08, 0.34, 0.08), fur)
		out.append(piv)
	return out

static func _b(par: Node3D, c: Vector3, s: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = s; mi.mesh = bm; mi.material_override = m
	par.add_child(mi); mi.position = c
	mi.layers = 2 | 1
	return mi
