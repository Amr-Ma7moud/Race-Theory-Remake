extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _click(button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _run() -> void:
	GameSession.selected_vehicle_id = 69
	var menu = load("res://scenes/main_screen.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	menu.get_node("HUD")._select_circuit(2)
	menu.get_node("HUD")._showroom_btn.pressed.emit()
	await scene_changed
	await process_frame
	var display = current_scene.get_node("Overlay/Performance")
	assert(display.current.catalog_id == 69)
	var camera: Camera3D = current_scene.get_node("Camera")
	for button in display._buttons.values():
		var rect: Rect2 = button.get_global_rect()
		assert(rect.has_area() and root.get_visible_rect().encloses(rect))
	var rear: bool = camera._rear
	_click(display._buttons[KEY_SPACE])
	assert(camera._rear != rear)
	_click(display._buttons[KEY_SPACE])
	assert(camera._rear == rear)
	var scroll := InputEventMouseButton.new()
	scroll.button_index = MOUSE_BUTTON_WHEEL_DOWN
	scroll.pressed = true
	for step in 8:
		root.push_input(scroll)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(0, -1000)
	root.push_input(drag)
	assert(camera.get_camera_transform().origin.y > camera.near)
	_click(display._buttons[KEY_P])
	assert(display._buttons[KEY_P].selected)
	_click(display._buttons[KEY_W])
	assert(current_scene._preview)
	_click(display._buttons[KEY_RIGHT])
	assert(not display._buttons[KEY_P].selected)
	var chosen: int = display.current.catalog_id
	assert(chosen != 69)
	_click(display._buttons[KEY_ENTER])
	await scene_changed
	assert(current_scene._car.definition.catalog_id == chosen)
	assert(current_scene._track.name == "Saltwind")
	await process_frame
	current_scene.get_node("HUD")._showroom_btn.pressed.emit()
	await scene_changed
	await process_frame
	display = current_scene.get_node("Overlay/Performance")
	_click(display._buttons[KEY_LEFT])
	assert(display.current.catalog_id == 69)
	_click(display._buttons[KEY_ESCAPE])
	await scene_changed
	assert(current_scene._car.definition.catalog_id == chosen)
	assert(current_scene._track.name == "Saltwind")
	await process_frame
	print("Showroom mouse controls, select, back and circuit retention passed")
	quit()
