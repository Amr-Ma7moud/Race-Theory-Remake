# godot --windowed --resolution 1920x1080 --disable-vsync --audio-driver Dummy --fixed-fps 60 -s tests/track_performance.gd
# Matched 75% Forward+ runs on eight Alpine sections. Alternate order to
# reduce clock/thermal bias. Includes car, camera, feedback, timing and HUD.
extends SceneTree

const SECTIONS := 8
const WARMUP := 20
const FRAMES := 60
const DT := 1.0 / 60
var intervals := [[], []]
var gpu := [[], []]
var primitives := [0, 0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if (DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus"
			or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED):
		push_error("Use a Forward+ display with --disable-vsync")
		quit(1)
		return
	GameSession.set_graphics_preset(GameSession.GraphicsPreset.PERFORMANCE)
	GameSession.selected_vehicle_id = 69
	GameSession.selected_circuit_key = "main_world"
	GameSession.selected_mode = GameSession.Mode.TIME_TRIAL
	if change_scene_to_file("res://scenes/race.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var race = current_scene
	race.set_physics_process(false)
	var track := race.get_node("scene/MainWorld") as Node3D
	var route = race.director.route
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print(RenderingServer.get_video_adapter_name(), " ", root.get_texture().get_size(), " scale ", root.scaling_3d_scale)
	for section in SECTIONS:
		var station := floori(float(section) * route.size() / SECTIONS)
		var first := Vector3.ZERO
		for variant in ([0, 1] if section % 2 == 0 else [1, 0]):
			var fast: bool = variant == 1
			GameSession.TrackDetail.apply(track, fast)
			GameSession.TrackDetail.car_shadow(race.anchor.model, fast)
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if fast else Viewport.SCALING_3D_MODE_FSR
			race.director.restart()
			race.anchor.reset_to_transform(route.get_station_transform(station))
			race.anchor.velocity = route.forwards[station] * 18.0
			race.camera.snap()
			await _drive(race, station, variant)
			if not first.is_zero_approx() and first.distance_to(race.anchor.position) > 0.05:
				push_error("Drive paths diverged at section %d" % section)
				quit(1)
				return
			first = race.anchor.position
	for variant in 2:
		print("Average primitives ", primitives[variant] / intervals[variant].size())
		var times: Array = intervals[variant]
		times.sort()
		gpu[variant].sort()
		print("%s n=%d FPS %.2f p95 %.2fms GPU median %.2fms" % [
			"Performance" if variant else "Previous", times.size(),
			times.size() * 1e6 / times.reduce(func(a, b): return a + b),
			times[ceili(times.size() * 0.95) - 1] / 1000.0, gpu[variant][times.size() >> 1]])
	race.queue_free()
	await create_timer(0.35).timeout
	quit()


func _drive(race, station: int, variant: int) -> void:
	var car = race.anchor
	var route = race.director.route
	var last := Time.get_ticks_usec()
	for frame in WARMUP + FRAMES:
		station = route.find_nearest_station(car.position, station, 6)
		var target: Vector3 = car.to_local(route.points[(station + 5) % route.size()])
		var steer := clampf(atan2(target.x, -target.z) * 3.0, -1, 1)
		car.drive(DT, steer, 0.4 if car.speed_kmh < 75 else 0.0, 0, false)
		race.feedback.update_feedback(DT)
		race.camera.update_view(DT, false)
		race.director.step(DT)
		race._update_hud()
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if frame >= WARMUP:
			intervals[variant].append(now - last)
			primitives[variant] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			gpu[variant].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		last = now
