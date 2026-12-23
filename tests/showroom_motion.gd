extends SceneTree

const SHOWROOM = preload("res://scenes/showroom/showroom.tscn")
const EXAMPLES := [58, 71, 72, 75, 106, 123, 159, 134, 66]


func _initialize() -> void:
	call_deferred("_run")


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _run() -> void:
	var destination := OS.get_environment("SHOWROOM_CAPTURE")
	for id in EXAMPLES:
		var room = SHOWROOM.instantiate()
		room.initial_vehicle_id = id
		root.add_child(room)
		await process_frame
		var car = room._vehicle
		assert(car.wheels.size() == 4)
		assert((car.panels != null) == (id in [72, 134]))
		var start: Transform3D = car.wheels[0].rotor.global_transform
		_press(KEY_W)
		room._process(0.9)
		assert(not car.wheels[0].rotor.global_transform.is_equal_approx(start))
		if car.panels:
			var part = car.find_child("Panel*", true, false)
			var rest: Transform3D = part.transform
			_press(KEY_P)
			car.panels._process(10.0)
			assert(not part.transform.is_equal_approx(rest))
		if destination and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			assert(root.get_texture().get_image().save_jpg(destination.path_join("%03d.jpg" % id), 0.94) == OK)
		if car.panels:
			_press(KEY_P)
			car.panels._process(10.0)
			assert(not car.panels.is_processing())
		_press(KEY_W)
		assert(car.wheels[0].rotor.global_transform.is_equal_approx(start))
		room.free()
	print("Motion tests passed")
	quit()
