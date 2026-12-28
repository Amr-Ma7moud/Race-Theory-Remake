# Run headless for the flow, or with --windowed --resolution 1920x1080 --disable-vsync for timing.
extends SceneTree

const MENU := "res://scenes/main_screen.tscn"
const RACE := "res://scenes/race.tscn"
const SAMPLES := 120


func _initialize() -> void:
	_run.call_deferred()


func _loaded(path: String) -> void:
	var deadline := Time.get_ticks_msec() + 45000
	while not current_scene or current_scene.scene_file_path != path or root.get_node("LoadingScreen").visible:
		if Time.get_ticks_msec() >= deadline:
			push_error("Timed out loading " + path)
			quit(1)
			return
		await process_frame
	await process_frame


func _escape() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = pressed
		root.push_input(key)
		await process_frame


func _run() -> void:
	var graphical := DisplayServer.get_name() != "headless"
	if graphical:
		root.content_scale_size = Vector2i(1920, 1080)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var startup: String = ProjectSettings.get_setting("application/run/main_scene")
	var result := change_scene_to_file(startup)
	assert(result == OK)
	await scene_changed
	assert(current_scene.scene_file_path == "res://scenes/splash_screen.tscn")
	await _loaded(MENU)
	var hud = current_scene.get_node("HUD")
	hud._garage_btn.pressed.emit()
	await process_frame
	var supra := -1
	for i in hud._entries.size():
		if hud._entries[i].catalog_id == 69:
			supra = i
	assert(supra >= 0)
	hud._drawer_list.get_child(supra).pressed.emit()
	hud._drawer_close.pressed.emit()
	hud._tracks_btn.pressed.emit()
	await process_frame
	assert(hud.CIRCUITS[1]["key"] == "main_world")
	hud._drawer_list.get_child(1).pressed.emit()
	hud._drawer_close.pressed.emit()
	await process_frame
	hud._drive_btn.pressed.emit()
	await process_frame
	assert(hud._drawer_host.visible and hud._drawer_title.text == "Drive")
	hud._drawer_list.get_child(0).pressed.emit()
	await _loaded(RACE)
	var car := current_scene.get_node("car") as Node3D
	var slot := current_scene.get_node("scene/MainWorld/Racing/Grid/Slot01") as Node3D
	assert(car.has_node("BodyCollision") and car.has_node("Vehicle069"))
	assert(car.spawn.is_equal_approx(slot.global_transform))
	assert(car.global_position.distance_to(slot.global_position) < 0.15)
	assert(car.velocity.is_zero_approx())
	assert(root.get_camera_3d() == car.get_node("chase_camera"))
	print("Startup, Garage, Tracks and Drive reached Alpine with #069")
	if graphical:
		await _benchmark(car)
	var menu = current_scene.get_node("sub-menu")
	await _escape()
	assert(paused and menu.visible and menu.resume_btn.has_focus())
	assert(not menu.restart_btn.disabled and menu.restart_btn.focus_mode == Control.FOCUS_ALL)
	assert(not menu.settings_btn.disabled and menu.settings_btn.focus_mode == Control.FOCUS_ALL)
	# Opening Settings while paused preserves pause and Escape closes Settings only
	menu.settings_btn.pressed.emit()
	await process_frame
	assert(paused and menu._settings_panel.visible and not menu._menu_wrap.visible)
	await _escape()
	assert(paused and not menu._settings_panel.visible and menu._menu_wrap.visible and menu.settings_btn.has_focus())
	menu.resume_btn.pressed.emit()
	assert(not paused and not menu.visible)
	await _escape()
	for action in ["escape", "deny", "close", "confirm"]:
		menu.quit_race_btn.pressed.emit()
		assert(menu.confirm_quit_box.visible and menu.quit_back_drop.visible)
		assert(menu._quit_deny_btn.has_focus())
		match action:
			"escape": await _escape()
			"deny": menu._quit_deny_btn.pressed.emit()
			"close": menu._quit_close_btn.pressed.emit()
			"confirm":
				menu._quit_confirm_btn.pressed.emit()
				break
		assert(paused and menu.visible and menu.quit_race_btn.has_focus())
		assert(not menu.confirm_quit_box.visible and not menu.quit_back_drop.visible)
	await _loaded(MENU)
	assert(not paused and current_scene.get_node("HUD")._drive_btn.has_focus())
	current_scene.queue_free()
	await process_frame
	await process_frame
	print("Pause, resume, confirmation focus, Escape, deny, Close and return passed")
	quit()


func _benchmark(car: Node3D) -> void:
	for i in 30:
		await RenderingServer.frame_post_draw
	var start := car.global_position
	assert(root.get_texture().get_size() == Vector2(1920, 1080))
	assert(DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED)
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in SAMPLES:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	assert(Vector2(car.global_position.x - start.x, car.global_position.z - start.z).length() < 0.05)
	times.sort()
	var mean: float = times.reduce(func(a, b): return a + b, 0.0) / SAMPLES
	print(OS.get_processor_name(), " / ", RenderingServer.get_video_adapter_name(),
		" / ", RenderingServer.get_current_rendering_method(), " / 1080p scale ", root.scaling_3d_scale)
	print("Stationary Alpine n=%d mean=%.2f ms p95=%.2f ms max=%.2f ms FPS=%.2f" %
		[SAMPLES, mean, times[ceili(SAMPLES * 0.95) - 1], times[-1], 1000.0 / mean])
