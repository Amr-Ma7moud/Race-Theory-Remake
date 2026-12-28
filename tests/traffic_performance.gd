# godot --windowed --resolution 1280x720 --disable-vsync --audio-driver Dummy --fixed-fps 60 --script tests/traffic_performance.gd
extends SceneTree

const Field = preload("res://scripts/racing/race_field.gd")
const FRAMES := 120
const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		push_error("Requires a graphical display and --disable-vsync")
		quit(1)
		return
	GameSession.selected_vehicle_id = 69
	GameSession.selected_circuit_key = "main_world"
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE
	GameSession.set_graphics_preset(GameSession.GraphicsPreset.BALANCED)
	if change_scene_to_file("res://scenes/race.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var race = current_scene
	race.set_physics_process(false)
	var rivals := []
	var rl := "--rl" in OS.get_cmdline_user_args()
	for slot in range(2, 6):
		rivals.append({"slot": slot, "vehicle_id": 69, "driver": Field.RL if rl else (Field.Waypoint if slot % 2 == 0 else Field.RacingLine)})
	if not race.director.prepare_race(1, rivals):
		quit(1)
		return
	# Keep the four opponents in view for the grid launch.
	race.camera.update_view(DT, true, true)
	race._update_hud()
	for i in 25:
		await RenderingServer.frame_post_draw
	race.director.release_grid()
	var intervals := PackedInt64Array()
	var start := Time.get_ticks_usec()
	var last := start
	for i in FRAMES:
		race.anchor.drive(DT, 0, 1, 0, false)
		race.director.step(DT)
		race.camera.update_view(DT, true)
		race.feedback.update_feedback(DT)
		race._update_hud()
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append(now - last)
		last = now
	intervals.sort()
	print("Five-car Highland grid | %s %s | Balanced %s scale %.2f | %.2f FPS p95 %.2fms max %.2fms" %
		[RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(),
		root.get_texture().get_size(), root.scaling_3d_scale, FRAMES * 1e6 / (last - start),
		intervals[ceili(FRAMES * 0.95) - 1] / 1000.0, intervals[-1] / 1000.0])
	race.queue_free()
	await process_frame
	# Let the mixer release stopped engine streams before exiting.
	await create_timer(0.35).timeout
	quit(0)
