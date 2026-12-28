# godot --windowed --resolution 1920x1080 --disable-vsync --audio-driver Dummy --fixed-fps 60 -s tests/driving_performance.gd
# One physics tick per rendered frame. Measures wall time on the same short straight.
extends SceneTree

const FRAMES := 150
const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		push_error("Use a graphical display with --disable-vsync")
		quit(1)
		return
	print(RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method())
	GameSession.selected_vehicle_id = 69
	GameSession.selected_circuit_key = "main_world"
	GameSession.selected_mode = GameSession.Mode.TIME_TRIAL
	for preset in [GameSession.GraphicsPreset.BALANCED, GameSession.GraphicsPreset.PERFORMANCE]:
		GameSession.set_graphics_preset(preset)
		if change_scene_to_file("res://scenes/race.tscn") != OK:
			quit(1)
			return
		await scene_changed
		var race = current_scene
		race.set_physics_process(false)
		for i in 25:
			await RenderingServer.frame_post_draw
		var start: Vector3 = race.anchor.position
		var intervals := PackedInt64Array()
		var begin := Time.get_ticks_usec()
		var last := begin
		for i in FRAMES:
			race.anchor.drive(DT, 0, 1, 0, false)
			race.camera.update_view(DT, false)
			race.feedback.update_feedback(DT)
			race.director.step(DT)
			race._update_hud()
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			intervals.append(now - last)
			last = now
		intervals.sort()
		print("%s %s scale %.2f distance %.2fm %.2f FPS p95 %.2fms final draws %d primitives %d" % [
			GameSession.preset_label(preset), root.get_texture().get_size(), root.scaling_3d_scale,
			start.distance_to(race.anchor.position), FRAMES * 1e6 / (last - begin),
			intervals[ceili(FRAMES * 0.95) - 1] / 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		race.queue_free()
		await process_frame
	# Allow the audio mixer to release stopped Ogg streams outside the measurement.
	await create_timer(0.35).timeout
	quit()
