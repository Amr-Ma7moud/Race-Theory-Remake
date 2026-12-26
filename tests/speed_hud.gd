# godot --headless -s tests/speed_hud.gd
extends SceneTree

const MENU = preload("res://scenes/main_screen.tscn")
const HUD = preload("res://scenes/speed_hud.tscn")
const TRACKS = preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var menu := MENU.instantiate()
	root.add_child(menu)
	current_scene = menu
	assert(menu.find_child("SpeedHUD", true, false) == null)
	var menu_hud = menu.get_node("HUD")
	menu_hud._drive_btn.pressed.emit()
	await process_frame
	menu_hud._drawer_list.get_child(0).pressed.emit()
	var deadline := Time.get_ticks_msec() + 30000
	while not current_scene or current_scene.scene_file_path != "res://scenes/race.tscn" or root.get_node("LoadingScreen").visible:
		if Time.get_ticks_msec() >= deadline:
			push_error("Drive did not finish loading the race within 30 seconds")
			quit(1)
			return
		await process_frame
	var track_root := current_scene.get_node("scene/FernRun")
	var spawn := track_root.get_node("Racing/Grid").get_child(0) as Node3D
	var display = current_scene.get_node("SpeedHUD/Display")
	assert(display._route.size() > 20)
	assert(display.speed == 0 and display.gear == "N" and display.elapsed < 0)
	assert(display._has_player and display.field_size == 0)
	assert(display._player.distance_to(display._project(spawn.global_position)) < 0.05)
	await _drive(current_scene)
	assert(display.format_time(-1) == "--:--.--")
	assert(display.format_time(59.999) == "01:00.00")
	assert(display.format_time(84.56) == "01:24.56")

	display.set_vehicle(-12.6, -1, 2500, 8000, -1, 2)
	assert(display.gear == "R" and display.speed == 13)
	assert(display.throttle == 0 and display.brake == 1)
	display.set_vehicle(248, 5, 7240, 8000, 0.83, 0)
	display.set_lap(2, 3, 84.56, 102.84, -1.24, PackedFloat32Array([-0.3, -0.94]))
	display.set_standings(1, 8)
	assert(display.gear == "5" and display.rpm == 7240 and display.redline == 8000)
	assert(display.lap == 2 and display.sectors.size() == 2 and display.delta_time < 0)
	assert(display.place == 1 and display.field_size == 8)
	display.set_positions(track_root.get_node("Racing/StartFinish").global_transform)
	assert(display._has_player and display._player.is_equal_approx(display._finish))
	display.notify_racer("Wrong way", display.RED)
	display.notify_racer("Final lap", display.AMBER, 0.05)
	await create_timer(0.6).timeout
	assert(display.notice == "FINAL LAP" and display.reveal == 0)

	for expected in [display.Mode.MINIMAL, display.Mode.CINEMATIC, display.Mode.FULL]:
		var key := InputEventKey.new()
		key.keycode = KEY_H
		key.pressed = true
		root.push_input(key)
		await process_frame
		assert(display.mode == expected)

	current_scene.free()
	for track in TRACKS.slice(1):
		var world: Node = load(track.scene).instantiate()
		world.add_child(HUD.instantiate())
		root.add_child(world)
		var route = world.get_node("SpeedHUD/Display")._route
		assert(route.size() > 20 and route[0] == route[-1])
		world.free()
	print("Live HUD, four maps, heading, FOV, rear view, reset, wall, notices and modes passed")
	quit()


func _drive(race: Node) -> void:
	var car = race.anchor
	var camera: Camera3D = race.camera
	var display = race.display
	var origin: Vector2 = display._player
	var initial_fov := camera.fov
	Input.action_press("drive_throttle")
	for i in 75:
		if i == 60:
			Input.action_press("drive_left")
		await physics_frame
		assert(display.speed == roundi(absf(car.speed_kmh)))
		assert(display.rpm == car.rpm and display.redline == car.redline)
		assert(display.throttle == car.throttle and display.brake == car.brake)
		assert(display._player.is_equal_approx(display._project(car.global_position)))
	Input.action_release("drive_left")
	var forward: Vector3 = -car.global_basis.z
	assert(Vector2.UP.rotated(display._heading).is_equal_approx(Vector2(forward.x, forward.z).normalized()))
	assert(absf(camera.global_basis.x.dot(forward)) > 0.01)
	assert(display._player.distance_to(origin) > 0.5 and display.speed > 60)
	assert(display.gear == str(car.gear) and display.throttle == 1)
	assert(camera.fov > initial_fov and camera.fov <= initial_fov + 9)
	assert(display.elapsed < 0 and display.field_size == 0)
	Input.action_release("drive_throttle")
	Input.action_press("drive_brake")
	for i in 80:
		await physics_frame
	assert(display.gear == "N" and display.brake == 1)
	Input.action_release("drive_brake")
	await physics_frame
	Input.action_press("drive_brake")
	for i in 18:
		await physics_frame
	assert(display.gear == "R" and display.speed > 0)
	Input.action_release("drive_brake")
	var rear := InputEventKey.new()
	rear.physical_keycode = KEY_C
	rear.pressed = true
	Input.parse_input_event(rear)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	assert(camera.global_basis.z.dot(car.global_basis.z) < -0.9)
	rear.pressed = false
	Input.parse_input_event(rear)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	assert(camera.global_basis.z.dot(car.global_basis.z) > 0.9)
	Input.action_press("drive_recover")
	await physics_frame
	await physics_frame
	Input.action_release("drive_recover")
	assert(camera.global_basis.z.dot(car.global_basis.z) > 0.9)
	assert(camera.global_position.distance_to(car.spawn.origin) < 8)
	assert(display._player.distance_to(origin) < 0.05)
	assert(display.speed == 0 and display.gear == "N" and display.rpm == car.idle_rpm)
	assert(display.brake == 0 and display.throttle == 0 and is_equal_approx(camera.fov, initial_fov))
	await _wall(race)


func _wall(race: Node) -> void:
	var camera: Camera3D = race.camera
	var before := camera.global_position
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 5, 0.2)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_transform = race.anchor.global_transform.translated_local(Vector3(0, 1, 4))
	await physics_frame
	await physics_frame
	assert(wall.to_local(camera.global_position).z < -0.25)
	wall.queue_free()
	for i in 45:
		await physics_frame
	assert(camera.global_position.distance_to(before) < 0.1)
