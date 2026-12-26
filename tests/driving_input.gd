# Run with --fixed-fps 30 and 120. The player receives identical key changes at 60 Hz.
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	GameSession.selected_vehicle_id = 69
	GameSession.selected_circuit_key = "main_world"
	var start := change_scene_to_file("res://scenes/main_screen.tscn")
	assert(start == OK)
	await scene_changed
	var menu_hud = current_scene.get_node("HUD")
	menu_hud._drive_btn.pressed.emit()
	await process_frame
	menu_hud._drawer_list.get_child(0).pressed.emit()
	await scene_changed
	var car = current_scene.get_node("car")
	await physics_frame
	assert(car.velocity.is_zero_approx())
	_key(KEY_W, true)
	for i in 55:
		await physics_frame
	assert(car.speed_kmh > 50)
	_key(KEY_W, false)
	for key in [KEY_D, KEY_LEFT]:
		_key(key, true)
		for i in 12:
			await physics_frame
		assert(car.steering > 0 if key == KEY_D else car.steering < 0)
		_key(key, false)
	print("Replay ", car.position, " speed ", car.speed_kmh, " yaw ", car.rotation.y)
	_key(KEY_S, true)
	for i in 85:
		await physics_frame
	assert(car.gear == 0 and car.velocity.is_zero_approx())
	_key(KEY_S, false)
	await physics_frame
	_key(KEY_DOWN, true)
	for i in 15:
		await physics_frame
	assert(car.gear == -1)
	_key(KEY_DOWN, false)
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await process_frame
	assert(paused)
	assert(current_scene.feedback.sounds.Idle.stream_paused)
	_key(KEY_SPACE, true)
	current_scene.get_node("sub-menu").resume_btn.pressed.emit()
	await physics_frame
	await physics_frame
	assert(not paused and car.handbrake == 0)
	_key(KEY_SPACE, false)
	await physics_frame
	await physics_frame
	_key(KEY_R, true)
	await physics_frame
	await physics_frame
	_key(KEY_R, false)
	assert(car.position.distance_to(car.spawn.origin) < 0.15 and car.gear == 0)
	car.position.y -= 300
	await physics_frame
	await physics_frame
	assert(car.position.distance_to(car.spawn.origin) < 0.15)
	current_scene.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	print("Drive keyboard, full stop, reverse, pause and recovery passed")
	quit()
