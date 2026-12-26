extends SceneTree

const SHOWROOM = preload("res://scenes/showroom/showroom.tscn")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")


func _initialize() -> void:
	call_deferred("_run")


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _check_muscle_closed(car: Node3D) -> void:
	# Check the geometry itself, since the source meshes were modeled open.
	for panel_name in ["PanelDoorFL", "PanelDoorFR", "PanelHood", "PanelTrunk", "PanelProp"]:
		var panel := car.find_child(panel_name, true, false) as MeshInstance3D
		assert(panel != null)
		var bounds := panel.global_transform * panel.get_aabb()
		if panel_name.begins_with("PanelDoor"):
			assert(bounds.position.x > -1.0 and bounds.end.x < 1.0)
		else:
			assert(bounds.end.y < 1.1)


func _run() -> void:
	var destination := OS.get_environment("SHOWROOM_CAPTURE")
	var selected := OS.get_cmdline_user_args()
	var checked := 0
	var counts := [0, 0, 0]
	for entry in Catalog.discover():
		var id := entry.catalog_id
		if selected and not str(id) in selected:
			continue
		var room = SHOWROOM.instantiate()
		room.initial_vehicle_id = id
		root.add_child(room)
		await process_frame
		var car = room._vehicle
		assert(car.wheels.size() == 4)
		assert(car.definition == entry and car.panels != null)
		checked += 1
		var motion = car.panels
		var profile: Dictionary = motion._get_light_profile(id)
		var groups := {"headlights": motion._lamps, "taillights": motion._taillights,
			"indicators": motion._signals, "brake_lights": motion._brake_lights}
		for kind in groups:
			assert(profile.has(kind) == (groups[kind].size() > 0), "%d %s" % [id, kind])
		counts[0] += int(motion._player != null)
		counts[1] += int(car.steering_wheel != null)
		counts[2] += int(not profile.is_empty())
		var hub: Vector3 = car.wheels[0].position
		if id == 12:
			_check_muscle_closed(car)
		if id == 190:
			assert(car.definition.display_name == "Daewoo Lanos 1.3")
		var start: Transform3D = car.wheels[0].rotor.global_transform
		var steer_start: Basis = car.steering_wheel.basis if car.steering_wheel else Basis.IDENTITY
		_press(KEY_W)
		room._process(0.9)
		assert(not car.wheels[0].rotor.global_transform.is_equal_approx(start))
		if car.steering_wheel:
			assert(not car.steering_wheel.basis.is_equal_approx(steer_start))
		var closed := {}
		if car.panels:
			for part in car.find_children("Panel*", "MeshInstance3D", true, false):
				closed[part] = part.transform
			if motion._player:
				assert(closed.size() == 4 if id == 190 else not closed.is_empty())
			if id == 69:
				assert(closed.size() == 3)
			if id == 189:
				assert(closed.size() == 2)
			_press(KEY_P)
			if id == 12:
				car.panels._process(0.4)
				var prop = car.find_child("PanelProp", true, false)
				var hood = car.find_child("PanelHood", true, false)
				assert(prop.transform.is_equal_approx(closed[prop]))
				assert(not hood.transform.is_equal_approx(closed[hood]))
			if id == 69:
				assert(car.panels._signals.size() > 0 and car.panels._lamps.size() > 0)
				car.panels._process(0.25)
				for signal_lamp in car.panels._signals:
					assert(signal_lamp.emission_energy_multiplier > 1.0)
				_press(KEY_P)
				car.panels._process(0.25)
				for part in closed:
					assert(part.transform.is_equal_approx(closed[part]))
				_press(KEY_P)
			car.panels._process(10.0)
			for lamp in motion._lamps + motion._taillights + motion._brake_lights:
				assert(lamp.emission_enabled and lamp.emission_energy_multiplier > 1.0)
			if id == 69:
				assert(car.panels._lamps[0].emission_energy_multiplier > 1.0)
			for part in closed:
				assert(not part.transform.is_equal_approx(closed[part]))
		if destination and DisplayServer.get_name() != "headless":
			room.get_node("Overlay/Performance").visible = false
			room.set_process(false)
			for view in ["front", "rear"]:
				await RenderingServer.frame_post_draw
				var file := destination.path_join("%03d_%s.jpg" % [id, view])
				assert(root.get_texture().get_image().save_jpg(file, 0.94) == OK)
				_press(KEY_SPACE)
		if car.panels:
			_press(KEY_P)
			car.panels._process(10.0)
			assert(not car.panels.is_processing())
			assert(car.wheels[0].position.is_equal_approx(hub))
			for lamp in motion._lamp_rest:
				var original: Dictionary = motion._lamp_rest[lamp]
				assert(lamp.emission_enabled == original.enabled and lamp.emission == original.color)
				assert(is_equal_approx(lamp.emission_energy_multiplier, original.energy))
			if id == 69:
				for lamp in car.panels._lamps + car.panels._signals:
					assert(is_equal_approx(lamp.emission_energy_multiplier, 1.0))
			for part in closed:
				assert(part.transform.is_equal_approx(closed[part]))
		_press(KEY_W)
		assert(car.wheels[0].rotor.global_transform.is_equal_approx(start))
		if id == 12:
			_press(KEY_P)
			car.panels._process(10.0)
			_press(KEY_RIGHT)
			_press(KEY_LEFT)
			_check_muscle_closed(room._vehicle)
		room.free()
	print("Motion counts ", counts)
	assert(checked == (selected.size() if selected else 72))
	if not selected:
		assert(counts == [71, 58, 69])
	print("Motion tests passed ", checked)
	quit()
