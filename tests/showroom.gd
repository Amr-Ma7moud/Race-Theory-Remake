extends SceneTree

const SHOWROOM = preload("res://scenes/showroom/showroom.tscn")
var room
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)


func _run() -> void:
	room = SHOWROOM.instantiate()
	var start := OS.get_environment("SHOWROOM_START").to_int()
	var limit := OS.get_environment("SHOWROOM_COUNT").to_int()
	if start:
		room.initial_vehicle_id = preload("res://scripts/vehicles/vehicle_catalog.gd").discover()[start].catalog_id
	root.add_child(room)
	await process_frame
	_check(room._entries.size() == 70, "Expected the full 70-car roster")
	var camera = room.get_node("Camera")
	_press(KEY_S)
	_check(not room.get_node("Overlay/Performance").visible, "Hide ratings")
	_press(KEY_S)
	_check(room.get_node("Overlay/Performance").visible, "Show ratings")
	var previous: WeakRef
	var last_id := 0
	var capture := OS.get_environment("SHOWROOM_CAPTURE")
	for entry in room._entries.slice(start, start + limit if limit else room._entries.size()):
		var id: int = entry.catalog_id
		_check(id > last_id, "Catalog order")
		last_id = id
		if previous:
			_press(KEY_RIGHT)
			await process_frame
			_check(previous.get_ref() == null, "Old vehicle retained")
		_check(room._vehicle.name == "Vehicle%03d" % id, "Selection %d" % id)
		_check(room._vehicle.definition == entry, "Definition %d" % id)
		_check(room.get_node("Overlay/Performance").current == entry, "Stats %d" % id)
		_check(room.find_children("Vehicle*", "Node3D", false, false).size() == 1, "Multiple cars")
		var box: AABB = camera._bounds
		print("Vehicle ", id, " ", box)
		var bottom := box.position.y
		# Rotated local bounding boxes can extend below the actual tire vertices.
		if absf(bottom) > 0.005:
			bottom = INF
			for mesh in room._vehicle.find_children("*", "MeshInstance3D", true, false):
				for surface in mesh.mesh.get_surface_count():
					for vertex in mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
						bottom = minf(bottom, (mesh.global_transform * vertex).y)
		_check(absf(bottom) < 0.005, "Floor contact %d" % id)
		_check(box.size.z > 3 and box.size.z < 6, "Length %d" % id)
		for rear in [false, true]:
			_check(camera._rear == rear, "Camera angle")
			for i in 8:
				var corner := box.get_endpoint(i)
				_check(not camera.is_position_behind(corner) and root.get_visible_rect().has_point(camera.unproject_position(corner)), "Framing %d" % id)
			if capture and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var path := capture.path_join("%03d_%d.jpg" % [id, int(rear)])
				_check(root.get_texture().get_image().save_jpg(path, 0.92) == OK, "Capture failed")
			_press(KEY_SPACE)
		previous = weakref(room._vehicle)
	if room._index == room._entries.size() - 1:
		_press(KEY_RIGHT)
		_check(room._index == 0, "Forward wrap")
		_press(KEY_LEFT)
		_check(room._index == room._entries.size() - 1, "Backward wrap")
	print("Showroom checks ", "FAILED" if failed else "passed")
	quit(int(failed))
