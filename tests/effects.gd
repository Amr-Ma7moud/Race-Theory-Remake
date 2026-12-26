extends SceneTree

const ROOT := "res://scenes/effects/"
const BUDGET := {"TireSmoke": 32, "Dust": 26, "Sparks": 30, "Rain": 1050}
const CLIPS := {"EngineRev": 5.0, "BrakeSqueal": 2.4, "TireSkid": 3.0, "TireRoll": 5.6, "CoastalWind": 9.6}

var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _check(valid: bool, detail: String) -> void:
	if not valid:
		push_error(detail)
		failed = true


func _run() -> void:
	for effect in BUDGET:
		var particles := load(ROOT + effect + ".tscn").instantiate() as GPUParticles3D
		_check(particles.emitting and particles.amount > 0 and particles.amount <= BUDGET[effect], effect)
		_check(particles.process_material != null and particles.draw_pass_1 != null, effect)
		_check(particles.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, effect)
		_check(particles.visibility_aabb.has_volume() and particles.fixed_fps == 30, effect)
		particles.free()
	for clip in CLIPS:
		var player := load(ROOT + "audio/" + clip + ".tscn").instantiate() as AudioStreamPlayer
		var stream := player.stream as AudioStreamOggVorbis
		_check(stream.loop == (clip in ["TireRoll", "CoastalWind"]), clip + " loop")
		_check(absf(stream.get_length() - CLIPS[clip]) < 0.05, clip + " duration")
		player.volume_db = -80
		root.add_child(player)
		await process_frame
		_check(player.playing, clip + " autoplay")
		player.free()
	var folder := OS.get_environment("FX_CAPTURE")
	var capture := not folder.is_empty() and DisplayServer.get_name() != "headless"
	for variant in ["Day", "Rain", "Night", "Water"]:
		var scene := load(ROOT + variant + "Preview.tscn").instantiate() as Node3D
		root.add_child(scene)
		await process_frame
		_check(scene.get_node("Sky").environment != null, variant)
		_check(scene.has_node("Rain") == (variant == "Rain"), variant + " weather")
		if variant == "Water":
			_check(scene.get_node("Water").material_override is ShaderMaterial, variant)
		else:
			_check(scene.get_node("Stage/Camera").current, variant + " camera")
			var fir := scene.get_node("Stage/Fir").material_override as StandardMaterial3D
			_check(fir != null and fir.albedo_texture != null and fir.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "Fir cutout")
			for part in ["Grass", "Sea0"]:
				_check(scene.get_node("Stage/" + part).material_override is ShaderMaterial, part)
			for effect in ["TireSmoke", "Dust", "Sparks"]:
				_check(scene.get_node("Stage/" + effect) is GPUParticles3D, effect)
		if capture:
			for i in 96:
				await RenderingServer.frame_post_draw
				if i in [60, 91]:
					var path := folder.path_join("%s%d.jpg" % [variant, i])
					_check(root.get_texture().get_image().save_jpg(path, 0.94) == OK, path)
			print(variant, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		scene.free()
	print("Effects checks ", "failed" if failed else "passed")
	quit(int(failed))
