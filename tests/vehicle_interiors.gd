extends SceneTree

# Diagnostic angle only. The same view can be obstructed by a seat or driver.
func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var destination := OS.get_environment("SHOWROOM_CAPTURE")
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(destination):
		push_error("Set SHOWROOM_CAPTURE to an existing directory and use a renderer")
		quit(1)
		return
	var room = preload("res://scenes/showroom/showroom.tscn").instantiate()
	root.add_child(room)
	room.get_node("Overlay/Performance").visible = false
	var camera: Camera3D = room.get_node("Camera")
	camera.near = 0.025
	camera.fov = 72
	var fill := OmniLight3D.new()
	fill.omni_range = 1.6
	fill.light_energy = 0.45
	camera.add_child(fill)
	await process_frame
	var selected := OS.get_cmdline_user_args()
	var captured := 0
	for i in room._entries.size():
		if selected and not str(room._entries[i].catalog_id) in selected:
			continue
		if i:
			room._select(i, 1)
		var car = room._vehicle
		var id: int = car.definition.catalog_id
		assert(id == room._entries[i].catalog_id)
		var box: AABB = car.body_bounds
		camera.position = Vector3(0, box.end.y * 0.8, box.size.z * 0.065)
		if id in [5, 27, 66, 75, 88, 91, 101, 123, 132, 140, 142, 143, 159, 175, 179]:
			camera.position = Vector3(0, minf(box.end.y * 0.65, 1.04), -0.04)
		if id in [93, 95, 124, 126, 127]:
			camera.position.z = -0.05
		camera.rotation = Vector3(-0.28, 0, 0)
		await RenderingServer.frame_post_draw
		var path := destination.path_join("%03d_cabin.jpg" % id)
		assert(root.get_texture().get_image().save_jpg(path, 0.93) == OK)
		captured += 1
	print("Captured ", captured, " cabin views")
	quit()
