extends SceneTree

const MAIN_SCREEN = preload("res://scenes/main_screen.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var screen = MAIN_SCREEN.instantiate()
	var hud: CanvasLayer = screen.get_node("HUD")
	hud.auto_switch_scenes = false
	root.add_child(screen)
	await process_frame
	await process_frame

	assert(hud._entries.size() == 72)
	assert(screen._track != null and screen._track.name == "FernRun")
	assert(screen._car != null and screen._car.definition.catalog_id == 69)
	assert(hud._vehicle_label.text == "TOYOTA SUPRA MK IV ’94")
	assert(screen._car.is_visible_in_tree() and screen._track.is_visible_in_tree())
	assert(screen.is_processing() and screen._camera.current)
	var supra_index: int = hud._vehicle_index
	hud._garage_btn.grab_focus()
	assert(hud._garage_btn.selected and not hud._drive_btn.selected)
	hud._drive_btn.grab_focus()
	assert(hud._drive_btn.selected and not hud._garage_btn.selected)
	assert(hud._header.subtitle == "FERNRUN PASS · DUSK")
	assert(hud._circuit_card.track_key == "fern_run")

	var menu: VBoxContainer = hud._menu_box
	assert(menu.get_children() == [
		hud._drive_btn, hud._garage_btn, hud._tracks_btn,
		hud._showroom_btn, hud._settings_btn, hud._quit_btn,
	])
	var first_h: float = menu.get_child(0).size.y
	for btn in menu.get_children():
		assert(btn.size_flags_vertical == Control.SIZE_EXPAND_FILL)
		assert(btn.size.x > 400.0 and btn.size.y >= 50.0)
		assert(absf(btn.size.y - first_h) < 2.0)

	# Selecting a different car in Garage swaps the live 3D car on the track
	var first_car: Node = screen._car
	hud._garage_btn.pressed.emit()
	await process_frame
	assert(hud._drawer_host.visible and not hud._menu_wrap.visible)
	assert(hud._drawer_list.get_child_count() == 72)
	hud._drawer_list.get_child(0).pressed.emit()
	await process_frame
	assert(screen._car != null and screen._car != first_car)
	assert(screen._car.definition == hud._entries[0])
	assert(screen._car.is_visible_in_tree() and screen._track.is_visible_in_tree())
	hud._drawer_close.pressed.emit()
	hud._select_vehicle(supra_index)
	assert(screen._car.is_visible_in_tree() and screen._track.is_visible_in_tree())

	# Selecting a different circuit swaps the live 3D track and updates header + spline
	var first_track: Node = screen._track
	hud._tracks_btn.pressed.emit()
	await process_frame
	assert(hud._drawer_host.visible and hud._drawer_list.get_child_count() == 4)
	hud._drawer_list.get_child(2).pressed.emit()
	await process_frame
	assert(screen._track != null and screen._track != first_track)
	assert(screen._track.name == "Saltwind")
	assert(screen._car.is_visible_in_tree() and screen._track.is_visible_in_tree())
	hud._select_vehicle(0)
	assert(hud._circuit_card.track_key == "saltwind")
	assert(hud._header.subtitle == "SALTWIND COAST · BREEZE")

	# Escape closes drawer and restores left menu
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	assert(not hud._drawer_host.visible and hud._menu_wrap.visible)

	var showroom := []
	hud.showroom_requested.connect(func(entry): showroom.append(entry))
	hud._showroom_btn.pressed.emit()
	assert(showroom == [hud._entries[0]])
	hud._settings_btn.pressed.emit()
	assert(hud._drawer_host.visible and hud._drawer_title.text == "Settings")
	assert(hud._drawer_list.get_child_count() == 2)
	hud._drawer_close.pressed.emit()
	hud._quit_btn.pressed.emit()
	assert(hud._confirm_quit.visible and hud._quit_deny_btn.has_focus())
	hud._quit_deny_btn.pressed.emit()
	assert(not hud._confirm_quit.visible and hud._quit_btn.has_focus())

	# Drive opens the mode drawer with Free Drive and Time Trial, updates session and emits race_started
	GameSession.clear_records()
	GameSession.selected_vehicle_id = 0
	GameSession.selected_circuit_key = ""
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE
	assert(hud._circuit_card.best_lap == "--:--.--")

	# Personal bests are isolated by circuit and vehicle on both circuit card and tracks drawer
	var car_a_id: int = hud._entries[0].catalog_id
	var car_b_id: int = hud._entries[1].catalog_id
	GameSession.record_best_lap("saltwind", car_a_id, 91.23, PackedFloat32Array([30.0, 31.0, 30.23]))
	hud._select_vehicle(0)
	assert(hud._circuit_card.best_lap == "01:31.23")
	hud._tracks_btn.pressed.emit()
	await process_frame
	var sw_label: Label = hud._drawer_list.get_child(2).get_child(0).get_child(0).get_child(1)
	assert(sw_label.text == "01:31.23")
	hud._select_vehicle(1)
	await process_frame
	assert(hud._circuit_card.best_lap == "--:--.--")
	sw_label = hud._drawer_list.get_child(2).get_child(0).get_child(0).get_child(1)
	assert(sw_label.text == "--:--.--")
	hud._select_vehicle(0)
	await process_frame
	assert(hud._circuit_card.best_lap == "01:31.23")
	sw_label = hud._drawer_list.get_child(2).get_child(0).get_child(0).get_child(1)
	assert(sw_label.text == "01:31.23")
	hud._drawer_close.pressed.emit()

	var launched := []
	hud.race_started.connect(func(v, c): launched.append([v, c, GameSession.selected_mode]))
	hud._drive_btn.pressed.emit()
	await process_frame
	assert(hud._drawer_host.visible and hud._drawer_title.text == "Drive")
	assert(hud._drawer_list.get_child_count() == 2)
	hud._drawer_list.get_child(0).pressed.emit()
	assert(launched.size() == 1)
	assert(launched[0][0] == hud._entries[0])
	assert(launched[0][1]["key"] == "saltwind")
	assert(launched[0][2] == GameSession.Mode.FREE_DRIVE)
	assert(GameSession.selected_vehicle_id == car_a_id)
	assert(GameSession.selected_circuit_key == "saltwind")
	assert(GameSession.selected_mode == GameSession.Mode.FREE_DRIVE)

	hud._drawer_list.get_child(1).pressed.emit()
	assert(launched.size() == 2)
	assert(launched[1][2] == GameSession.Mode.TIME_TRIAL)
	assert(GameSession.selected_mode == GameSession.Mode.TIME_TRIAL)
	hud._drawer_close.pressed.emit()

	GameSession.clear_records()
	GameSession.selected_vehicle_id = 0
	GameSession.selected_circuit_key = ""
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE

	screen.free()
	print("Main screen 3D + Touge Dusk HUD checks passed")
	quit()
