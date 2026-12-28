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
	assert(hud._drawer_list.get_child(supra_index).detail == "S+")
	assert(hud._drawer_list.get_child(supra_index).has_focus())
	await process_frame
	var selected_row: Control = hud._drawer_list.get_child(supra_index)
	assert(hud._drawer_scroll.get_global_rect().encloses(selected_row.get_global_rect()))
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
	for row in hud._drawer_list.get_children():
		assert(row.route.size() > 2 and row.route[0] == row.route[-1])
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
	await process_frame
	var settings = hud._settings_panel
	assert(settings != null and settings.visible and not hud._menu_wrap.visible)
	assert(settings.get_row_count() == 6) # Graphics tab
	# Graphics preset + FXAA toggle + CUSTOM state
	assert(GameSession.graphics_preset == GameSession.GraphicsPreset.BALANCED)
	assert(root.mesh_lod_threshold == 1.75)
	assert(screen._track.get_node("Rails").get_child(0).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	settings._cycle_preset(1)
	assert(GameSession.graphics_preset == GameSession.GraphicsPreset.QUALITY)
	assert(root.mesh_lod_threshold == 1.0)
	settings._cycle_preset(1)
	assert(GameSession.graphics_preset == GameSession.GraphicsPreset.PERFORMANCE)
	assert(root.mesh_lod_threshold == 3.0)
	assert(screen._track.get_node("Rails").get_child(0).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert(GameSession.render_scale_index == 2 and not GameSession.fxaa_enabled)
	assert(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and is_equal_approx(root.scaling_3d_scale, 0.75))
	assert(root.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED)
	settings._toggle_fxaa()
	assert(GameSession.fxaa_enabled and GameSession.graphics_preset == GameSession.GraphicsPreset.CUSTOM)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		assert(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR)

	# Audio tab: 4 bus sliders
	settings.select_tab(settings.Tab.AUDIO)
	assert(settings.get_row_count() == 4)
	GameSession.engine_volume = 0.0
	GameSession.apply_audio()
	var eng_bus := AudioServer.get_bus_index(&"Engine")
	if eng_bus >= 0:
		assert(AudioServer.is_bus_mute(eng_bus))

	# Gameplay tab: steering sensitivity, FOV, dynamic speed FOV, HUD mode
	settings.select_tab(settings.Tab.GAMEPLAY)
	assert(settings.get_row_count() == 4)
	settings._step_fov(5.0)
	assert(is_equal_approx(GameSession.camera_fov, 65.0))
	settings._step_steering(0.2)
	assert(is_equal_approx(GameSession.steering_sensitivity, 1.2))
	settings._cycle_hud_mode(1)
	assert(GameSession.default_hud_mode == 1)

	# Controls tab: rebind, conflict rejection, reset defaults
	settings.select_tab(settings.Tab.CONTROLS)
	assert(settings.get_row_count() == GameSession.DRIVE_ACTIONS.size() + 1)
	var conflict_ev := InputEventKey.new()
	conflict_ev.physical_keycode = KEY_W
	var conflict := GameSession.rebind_action_key(&"drive_handbrake", conflict_ev)
	assert(not conflict["ok"])
	var ok_ev := InputEventKey.new()
	ok_ev.physical_keycode = KEY_B
	var rebound := GameSession.rebind_action_key(&"drive_handbrake", ok_ev)
	assert(rebound["ok"] and GameSession.format_action_keys(&"drive_handbrake") == "B")

	# Reset defaults restores graphics, audio, gameplay and keybindings
	settings._on_reset_defaults()
	assert(GameSession.graphics_preset == GameSession.GraphicsPreset.BALANCED)
	assert(root.mesh_lod_threshold == 1.75)
	assert(screen._track.get_node("Rails").get_child(0).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	assert(is_equal_approx(root.scaling_3d_scale, 1.0) and root.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA)
	assert(is_equal_approx(GameSession.engine_volume, 1.0) and is_equal_approx(GameSession.camera_fov, 60.0))
	assert(is_equal_approx(GameSession.steering_sensitivity, 1.0) and GameSession.default_hud_mode == 0)
	assert(GameSession.format_action_keys(&"drive_handbrake") == "SPACE")

	# Escape closes Settings overlay and restores focus to Settings button
	var settings_esc := InputEventKey.new()
	settings_esc.keycode = KEY_ESCAPE
	settings_esc.pressed = true
	root.push_input(settings_esc)
	await process_frame
	assert(not settings.visible and hud._menu_wrap.visible and hud._settings_btn.has_focus())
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
	var sw_lap: String = hud._drawer_list.get_child(2).detail
	assert(sw_lap == "01:31.23")
	hud._select_vehicle(1)
	await process_frame
	assert(hud._circuit_card.best_lap == "--:--.--")
	sw_lap = hud._drawer_list.get_child(2).detail
	assert(sw_lap == "--:--.--")
	hud._select_vehicle(0)
	await process_frame
	assert(hud._circuit_card.best_lap == "01:31.23")
	sw_lap = hud._drawer_list.get_child(2).detail
	assert(sw_lap == "01:31.23")
	hud._drawer_close.pressed.emit()

	var launched := []
	hud.race_started.connect(func(v, c): launched.append([v, c, GameSession.selected_mode]))
	hud._drive_btn.pressed.emit()
	await process_frame
	assert(hud._drawer_host.visible and hud._drawer_title.text == "Drive")
	assert(hud._drawer_list.get_child_count() == 3)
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
