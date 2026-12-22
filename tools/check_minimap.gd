## godot --headless -s tools/check_minimap.gd
extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var hud = preload("res://scripts/game/game_hud.gd").new()
	hud.cam = Camera3D.new()
	root.add_child(hud.cam)
	var failures := []
	var center := Vector2(44, 40)
	# Check camera axes directly rather than computing a second bearing.
	# With a right turn from north, east should move from right to up.
	for yaw in range(-360, 361, 5):
		for pitch in [-55, 0, 42]:
			hud.cam.rotation_degrees = Vector3(pitch, yaw, 0)
			var front: Vector3 = -hud.cam.global_basis.z
			var right: Vector3 = hud.cam.global_basis.x
			var forward := Vector2(front.x, front.z).normalized()
			var starboard := Vector2(right.x, right.z).normalized()
			var map: Transform2D = hud.minimap_transform(center, 0.85)
			if not (map * (forward * 20)).is_equal_approx(center + Vector2.UP * 17):
				failures.append(["street forward", yaw, pitch])
			if not (map * (starboard * 20)).is_equal_approx(center + Vector2.RIGHT * 17):
				failures.append(["street right", yaw, pitch])
			var radar: Transform2D = hud.minimap_transform()
			if (radar * -starboard).distance_to(Vector2.LEFT) > 0.00001:
				failures.append(["standalone left", yaw, pitch])
	for heading in [0, 90, 180, 270]:
		hud.cam.rotation_degrees = Vector3(0, -heading, 0)
		var compass: Transform2D = hud.minimap_transform()
		var north: Vector2 = [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT][heading / 90]
		if (compass * Vector2.UP).distance_to(north) > 0.00001 or posmod(roundi(rad_to_deg(hud.map_heading())), 360) != heading:
			failures.append(["compass", heading])
	hud.cam.free()
	hud.free()
	print("Minimap orientation and bearings. Failures ", failures.slice(0, 5))
	quit(0 if failures.is_empty() else 1)
