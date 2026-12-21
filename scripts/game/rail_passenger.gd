## Seated rider in the car's local frame. Reuse the street cast and voice
## bank without attaching sidewalk AI or combat hitboxes.
extends Node3D
const ACTOR = preload("res://scripts/game/actor.gd")
const PEOPLE = [
	["cit_commuter","Val","septa"], ["cit_worker","Frank","everyday"],
	["cit_eagles","Ray","eagles"], ["cit_youngwoman","Maya","septa"],
	["cit_neighbor","Jo","slang"], ["cit_grandma","Dot","everyday"],
	["cit_youngguy","Mal","eagles"], ["cit_corner","Luis","slang"]
]
var L
var model_name: String
var actor
var speaker: String
var female := false
var voice := "voice_02"
var vpitch := 1.
var vplayer: AudioStreamPlayer3D
var talking := 0.
var topic: String
var visits := 0
var glance := 0.
var pose := {
	"thigh_L": Vector3(-81,0,1), "thigh_R": Vector3(-95,8,0),
	"shin_L": Vector3(80,0,0), "shin_R": Vector3(83,0,0),
	"foot_L": Vector3(1,0,0), "foot_R": Vector3(0,0,0),
	"upperarm_L": Vector3(-19,0,8), "forearm_L": Vector3(-36,0,0),
	"upperarm_R": Vector3(-24,0,-9), "forearm_R": Vector3(-29,0,0),
	"spine": Vector3(6,0,0)
}

func setup(level, index: int, seat: Vector3) -> void:
	L = level
	var person: Array = PEOPLE[index % PEOPLE.size()]
	model_name = person[0]
	topic = person[2]
	position = seat
	rotation.y = PI if seat.z>0. else 0.
	L.world.pop.assign_voice(self)
	speaker = person[1]
	actor = ACTOR.new()
	add_child(actor)
	actor.setup("assets/characters/%s.glb" % model_name)
	actor.position.y = .545 - actor._rest("hips").y
	actor.clock = float(index)*.78
	actor.civ_pose = pose
	actor.lod = true
	actor.lod_div = 3

func talk() -> void:
	if talking>0.: return
	var category := topic if visits%2==0 else "everyday" if topic!="everyday" else "septa"
	talking = L.world.pop.V.speak(self,category,L.hud,true)
	if talking>0.: visits += 1

func _process(dt: float) -> void:
	talking = maxf(0.,talking-dt)
	var offset := to_local(L.player.global_position)
	actor.lod = offset.length_squared()>36.
	if actor.lod: return
	var turn := clampf(rad_to_deg(atan2(offset.x,maxf(.2,offset.z))),-48.,48.)
	var engaged: bool = talking>0. or (L.player.riding and offset.length_squared()<3.)
	glance = lerpf(glance,turn if engaged else 0.,1.-exp(-dt*5.))
	var beat := sin(actor.clock*6.) if talking>0. else 0.
	pose.head = Vector3((-15. if engaged else 5.)+beat*3.,glance,0.)
	pose.forearm_R = Vector3(-62.+beat*12. if talking>0. else -29.,0.,0.)
