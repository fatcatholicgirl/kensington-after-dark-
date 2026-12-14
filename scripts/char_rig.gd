## Procedural posing/animation for the UTE skinned humanoids (17 bones, rest pose = identity rotations,
## character faces +Z, its left is +X). Poses are per-bone Euler angles in degrees (applied YXZ).
extends Node3D

const AS = preload("res://scripts/assets.gd")

var skel: Skeleton3D
var model: Node3D
var bones := {}
var pose_name := "idle"
var t := 0.0
var speed := 0.0          # m/s for walk cycles
var weapon: Node3D = null
var phase_off := 0.0

const POSES := {
	"idle": {"upperarm_L": Vector3(0, 0, 4), "upperarm_R": Vector3(0, 0, -4), "forearm_L": Vector3(-12, 0, 0), "forearm_R": Vector3(-12, 0, 0),
		"hand_L": Vector3(0, 0, 0), "hand_R": Vector3(0, 0, 0), "head": Vector3(0, 0, 0)},
	"rifle_ready": {"spine": Vector3(6, -8, 0), "chest": Vector3(4, -10, 0), "neck": Vector3(4, 8, 0), "head": Vector3(4, 8, 0),
		"thigh_L": Vector3(-14, 0, 4), "shin_L": Vector3(20, 0, 0), "foot_L": Vector3(-6, 0, 0),
		"thigh_R": Vector3(8, -10, -6), "shin_R": Vector3(14, 0, 0), "foot_R": Vector3(-20, 0, 0)},
	"tactical": {"spine": Vector3(6, -8, 0), "chest": Vector3(4, -10, 0), "neck": Vector3(4, 8, 0), "head": Vector3(4, 8, 0),
		"thigh_L": Vector3(-14, 0, 4), "shin_L": Vector3(20, 0, 0), "foot_L": Vector3(-6, 0, 0),
		"thigh_R": Vector3(8, -10, -6), "shin_R": Vector3(14, 0, 0), "foot_R": Vector3(-20, 0, 0)},
	"rifle_aim": {"spine": Vector3(4, -10, 0), "chest": Vector3(3, -12, 0), "neck": Vector3(8, 10, 0), "head": Vector3(10, 12, -10),
		"thigh_L": Vector3(-16, 0, 5), "shin_L": Vector3(20, 0, 0), "foot_L": Vector3(-4, 0, 0),
		"thigh_R": Vector3(10, -12, -7), "shin_R": Vector3(14, 0, 0), "foot_R": Vector3(-24, 0, 0)},
	"walk_ready": {"spine": Vector3(8, -6, 0), "chest": Vector3(4, -8, 0), "neck": Vector3(2, 6, 0), "head": Vector3(4, 8, 0)},
	"crouch_ready": {"spine": Vector3(22, -6, 0), "chest": Vector3(8, -8, 0), "neck": Vector3(-14, 6, 0), "head": Vector3(-10, 8, 0),
		"thigh_L": Vector3(-85, 0, 6), "shin_L": Vector3(110, 0, 0), "foot_L": Vector3(-25, 0, 0),
		"thigh_R": Vector3(-20, 0, -8), "shin_R": Vector3(105, 0, 0), "foot_R": Vector3(0, 0, 0)},
	"crouch": {"spine": Vector3(14, -10, 0), "chest": Vector3(4, -12, 0), "neck": Vector3(0, 10, 0), "head": Vector3(6, 12, -8),
		"thigh_L": Vector3(-85, 0, 6), "shin_L": Vector3(110, 0, 0), "foot_L": Vector3(-25, 0, 0),
		"thigh_R": Vector3(-20, 0, -8), "shin_R": Vector3(105, 0, 0), "foot_R": Vector3(0, 0, 0)},
}
const HIP_DROP := {"crouch": 0.42, "crouch_ready": 0.42, "rifle_ready": 0.04, "tactical": 0.04, "rifle_aim": 0.03}

func setup(glb_rel: String) -> void:
	model = AS.load_glb(glb_rel)
	add_child(model)
	skel = AS.find_skeleton(model)
	if skel:
		for i in skel.get_bone_count():
			bones[skel.get_bone_name(i)] = i
	apply_pose(pose_name)

func set_pose(p: String) -> void:
	pose_name = p
	apply_pose(p)
	_update_weapon()

func apply_pose(p: String, extra := {}) -> void:
	if not skel:
		return
	for b in bones:
		skel.set_bone_pose_rotation(bones[b], Quaternion.IDENTITY)
		skel.reset_bone_pose(bones[b])
	var d: Dictionary = POSES.get(p, {})
	for b in d:
		_rot(b, d[b])
	for b in extra:
		_rot(b, extra[b], true)
	if bones.has("hips"):
		var rest := skel.get_bone_rest(bones["hips"]).origin
		skel.set_bone_pose_position(bones["hips"], rest - Vector3(0, HIP_DROP.get(p, 0.0), 0))

func _rot(b: String, e: Vector3, add := false) -> void:
	if not bones.has(b):
		return
	var q := Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))).get_rotation_quaternion()
	if add:
		q = skel.get_bone_pose_rotation(bones[b]) * q
	skel.set_bone_pose_rotation(bones[b], q)

# ------------------------------------------------------------------ weapon holding (2-bone IK)
# Weapon transform relative to the chest bone, per pose: [origin, euler_deg]
const WPOSE := {   # weapon (grip origin) in model space at rest hip height: [origin, euler_deg (+X = muzzle down)]
	"rifle_ready": [Vector3(-0.10, 1.29, 0.32), Vector3(28, 4, 0)],
	"tactical": [Vector3(-0.10, 1.29, 0.32), Vector3(28, 4, 0)],
	"rifle_aim": [Vector3(-0.085, 1.50, 0.34), Vector3(0, 0, 0)],
	"crouch": [Vector3(-0.085, 1.50, 0.38), Vector3(0, 0, 0)],
	"crouch_ready": [Vector3(-0.10, 1.30, 0.38), Vector3(28, 4, 0)],
	"walk_ready": [Vector3(-0.10, 1.29, 0.32), Vector3(28, 4, 0)],
	"pistol_aim": [Vector3(-0.03, 1.46, 0.50), Vector3(0, 0, 0)],
}
var grip_l := Vector3(0, -0.01, 0.23)
var weapon_kind := "rifle"

func hold(w: Node3D, kind := "rifle") -> void:
	weapon = w
	weapon_kind = kind
	skel.add_child(w)
	var g := AS.find_node(w, "grip_L")
	if g:
		grip_l = (g as Node3D).position
	_update_weapon()

func _rest(b: String) -> Vector3:
	return skel.get_bone_global_rest(bones[b]).origin

func _update_weapon() -> void:
	if not weapon or not skel:
		return
	var wp: Array = WPOSE.get(pose_name, WPOSE["rifle_ready"])
	var hip_shift := skel.get_bone_global_pose(bones["hips"]).origin - _rest("hips")
	var e: Vector3 = wp[1]
	var W := Transform3D(Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))), wp[0] + hip_shift)
	weapon.transform = W
	# right hand: palm on the pistol grip (grip raked ~18 deg)
	var hr := W.basis * Basis.from_euler(Vector3(deg_to_rad(-12), 0, deg_to_rad(4)))
	var tr := W * Vector3(-0.018, -0.05, -0.04) - hr * Vector3(0, -0.055, 0)
	_ik_arm("R", tr, hr, Vector3(-0.8, -0.6, -0.2))
	# left hand: under the handguard, palm up, fingers wrapping around (+X)
	var hl := W.basis * Basis.from_euler(Vector3(deg_to_rad(10), deg_to_rad(-90), deg_to_rad(80)))
	if weapon_kind == "pistol":
		hl = W.basis * Basis.from_euler(Vector3(deg_to_rad(-12), deg_to_rad(-10), deg_to_rad(-30)))
	var tl := W * (grip_l + Vector3(0.012, -0.035, 0)) - hl * Vector3(0, -0.055, 0)
	_ik_arm("L", tl, hl, Vector3(0.7, -0.7, -0.1))

func _ik_arm(side: String, target: Vector3, hand_basis: Basis, pole: Vector3) -> void:
	var ua: int = bones["upperarm_" + side]; var fa: int = bones["forearm_" + side]; var ha: int = bones["hand_" + side]
	var s_rest := _rest("upperarm_" + side); var e_rest := _rest("forearm_" + side); var w_rest := _rest("hand_" + side)
	var a := s_rest.distance_to(e_rest); var b := e_rest.distance_to(w_rest)
	var parent := skel.get_bone_global_pose(skel.get_bone_parent(ua))
	var S := parent * (s_rest - skel.get_bone_global_rest(skel.get_bone_parent(ua)).origin)
	var d: float = clamp(S.distance_to(target), 0.05, (a + b) * 0.999)
	var n := (target - S).normalized()
	var ca: float = clamp((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var p := (pole - n * pole.dot(n)).normalized()
	var E := S + n * a * ca + p * a * sqrt(1.0 - ca * ca)
	var Tq := S + n * d
	var q_up := Quaternion((e_rest - s_rest).normalized(), (E - S).normalized())
	var f_dir := q_up * (w_rest - e_rest).normalized()
	var q_fore := Quaternion(f_dir, (Tq - E).normalized()) * q_up
	var pq := parent.basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(ua, pq.inverse() * q_up)
	skel.set_bone_pose_rotation(fa, q_up.inverse() * q_fore)
	skel.set_bone_pose_rotation(ha, q_fore.inverse() * hand_basis.get_rotation_quaternion())

func attach(node: Node3D, bone: String, xf: Transform3D) -> void:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skel.add_child(ba)
	ba.add_child(node)
	node.transform = xf

func _process(dt: float) -> void:
	if speed <= 0.01 or not skel:
		return
	t += dt * speed * 1.55
	var s := sin(t + phase_off); var c := cos(t + phase_off)
	var sw: float = 26.0 * clamp(speed / 1.6, 0.4, 1.4)
	var ex := {
		"thigh_L": Vector3(-s * sw, 0, 0), "thigh_R": Vector3(s * sw, 0, 0),
		"shin_L": Vector3(max(0.0, c) * sw * 1.3, 0, 0), "shin_R": Vector3(max(0.0, -c) * sw * 1.3, 0, 0),
		"spine": Vector3(0, s * 4, 0)}
	if pose_name == "idle" or weapon == null:
		ex["upperarm_L"] = Vector3(s * sw * 0.6, 0, 0)
		ex["upperarm_R"] = Vector3(-s * sw * 0.6, 0, 0)
	apply_pose(pose_name, ex)
	_update_weapon()
	if bones.has("hips"):
		var rest := skel.get_bone_rest(bones["hips"]).origin
		skel.set_bone_pose_position(bones["hips"], rest - Vector3(0, HIP_DROP.get(pose_name, 0.0) - abs(c) * 0.025, 0))
