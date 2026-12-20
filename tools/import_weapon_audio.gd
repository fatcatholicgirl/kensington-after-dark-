## Called by build_field_audio.py. Bake the shot mixes into a single engine resource.
extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var clips := {}
	for file in DirAccess.get_files_at(args[0]):
		if not file.ends_with(".wav"): continue
		var clip := AudioStreamWAV.load_from_file(args[0].path_join(file))
		if not clip:
			quit(1)
			return
		clips[file] = clip
	var res := Resource.new()
	res.set_meta("shots", clips)
	quit(ResourceSaver.save(res, args[1], ResourceSaver.FLAG_COMPRESS) if clips.size() > 0 else 1)
