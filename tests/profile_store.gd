# Run twice with --headless -s tests/profile_store.gd -- write, then -- read.
# The test never opens the player's profile.
extends SceneTree

const PATH := "user://profile_test.json"
var store


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	store = root.get_node("ProfileStore")
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] == "write":
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(PATH + suffix):
				DirAccess.remove_absolute(PATH + suffix)
		store.open_profile(PATH)
		assert(GameSession.selected_vehicle_id == 0 and GameSession.selected_circuit_key == "")
		change_scene_to_file("res://scenes/main_screen.tscn")
		await scene_changed
		var hud = current_scene.get_node("HUD")
		hud._garage_btn.pressed.emit()
		var first = hud._drawer_list.get_child(0)
		first.pressed.emit()
		assert(first == hud._drawer_list.get_child(0) and first.selected)
		hud._drawer_close.pressed.emit()
		hud._select_circuit(1)
		hud._open_settings()
		var panel = hud._settings_panel
		panel._cycle_preset(-1)
		panel._step_fov(5)
		panel._toggle_speed_fov()
		panel._step_steering(0.2)
		GameSession.master_volume = 0.45
		GameSession.engine_volume = 0.25
		GameSession.ambience_volume = 0.0
		GameSession.effects_volume = 0.7
		panel._apply_audio_change()
		store.set_display("fullscreen", false)
		store.set_display("vsync", false)
		await create_timer(0.5).timeout
		assert(FileAccess.file_exists(PATH))
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var pause_menu = current_scene.submenu
		pause_menu.open_menu()
		pause_menu.settings_btn.pressed.emit()
		assert(paused)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_B
		assert(GameSession.rebind_action_key(&"drive_handbrake", key).ok)
		pause_menu._settings_panel._cycle_hud_mode(1)
		await create_timer(0.5).timeout
		assert(FileAccess.file_exists(PATH + ".bak"))
		pause_menu.close_menu()
		# Quit before the next debounce interval to exercise shutdown flushing.
		var h := InputEventKey.new()
		h.keycode = KEY_H
		h.pressed = true
		current_scene.display._unhandled_key_input(h)
		assert(GameSession.default_hud_mode == 2)
		current_scene.free()
		await create_timer(0.4).timeout # Release race audio before testing shutdown.
		GameSession.record_lap("main_world", 3, 95.0, PackedFloat32Array([30, 32, 33]))
		GameSession.record_lap("main_world", 3, 90.25, PackedFloat32Array([30, 30, 30.25]))
		GameSession.record_lap("main_world", 3, 98.0, PackedFloat32Array([30, 32, 36]))
		GameSession.record_lap("fern_run", 3, 82.0, PackedFloat32Array([26, 26, 30]))
		for i in 25:
			GameSession.record_lap("main_world", 69, 80.0 + i, PackedFloat32Array([25, 25, 30 + i]))
		GameSession.record_lap("main_world", 3, NAN, PackedFloat32Array())
		store.changed()
		print("Profile write and paused autosave passed")
		if not args.is_empty():
			quit()
			return
		store.flush()
		GameSession.reset_settings_to_defaults()
		GameSession.selected_vehicle_id = 0
		GameSession.selected_circuit_key = ""
	store.open_profile(PATH)
	assert(GameSession.selected_vehicle_id == 3 and GameSession.selected_circuit_key == "main_world")
	var record := GameSession.get_best_record("main_world", 3)
	assert(record.time == 90.25 and record.sectors == PackedFloat32Array([30, 30, 30.25]))
	assert(record.count == 3 and record.recent == [95.0, 90.25, 98.0])
	assert(GameSession.get_best_lap("fern_run", 3) == 82.0)
	assert(GameSession.get_best_lap("fern_run", 69) == -1.0)
	var other := GameSession.get_best_record("main_world", 69)
	assert(other.time == 80.0 and other.count == 25 and other.recent.size() == 20)
	assert(other.recent.front() == 85.0 and other.recent.back() == 104.0)
	assert(GameSession.graphics_preset == GameSession.GraphicsPreset.PERFORMANCE)
	assert(GameSession.camera_fov == 65 and not GameSession.speed_fov_enabled)
	assert(is_equal_approx(GameSession.steering_sensitivity, 1.2))
	assert(GameSession.default_hud_mode == 2 and GameSession.format_action_keys(&"drive_handbrake") == "B")
	assert(GameSession.master_volume == 0.45 and GameSession.engine_volume == 0.25)
	assert(GameSession.effects_volume == 0.7 and GameSession.ambience_volume == 0)
	assert(store._display == {"fullscreen": false, "vsync": false})
	assert(AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambience")))
	GameSession.selected_mode = GameSession.Mode.TIME_TRIAL
	change_scene_to_file("res://scenes/race.tscn")
	await scene_changed
	assert(current_scene.director.tracker.best_sectors == record.sectors)
	assert(current_scene.display.best == record.time)
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE
	change_scene_to_file("res://scenes/main_screen.tscn")
	await scene_changed
	assert(current_scene._car.definition.catalog_id == 3 and current_scene._track.name == "MainWorld")
	assert(is_equal_approx(root.scaling_3d_scale, 0.75))
	var hud = current_scene.get_node("HUD")
	assert(hud._circuit_card.best_lap == "01:30.25")
	hud._drive_btn.pressed.emit()
	assert(hud._drawer_list.get_child(1).caption == "LAST  01:38.00")
	hud._drawer_close.pressed.emit()
	hud._open_settings()
	hud._settings_panel._on_reset_defaults()
	store.flush()
	var reset = store._read(PATH)
	assert(reset.has("keys") and reset["keys"].is_empty() and reset.hud == 0)
	assert(reset.car == 3 and reset.track == "main_world" and not reset.has("fullscreen"))
	_replace("{")
	store.open_profile(PATH)
	assert(GameSession.default_hud_mode == 2 and GameSession.format_action_keys(&"drive_handbrake") == "B")
	assert(GameSession.get_best_lap("main_world", 3) == 90.25)
	_replace(JSON.stringify({"version": 1, "car": 88888, "track": "missing", "hud": 99,
		"master": "bad", "keys": {"drive_handbrake": KEY_W}}))
	GameSession.selected_vehicle_id = 0
	GameSession.selected_circuit_key = ""
	store.open_profile(PATH)
	assert(GameSession.selected_vehicle_id == 0 and GameSession.selected_circuit_key == "")
	assert(GameSession.default_hud_mode == 0 and GameSession.master_volume == 1.0)
	assert(GameSession.format_action_keys(&"drive_handbrake") == "SPACE")
	GameSession.restore_bindings({"drive_throttle": KEY_S, "drive_brake": KEY_W})
	assert(GameSession.format_action_keys(&"drive_throttle") == "S")
	assert(GameSession.format_action_keys(&"drive_brake") == "W")
	GameSession.restore_bindings({"drive_throttle": KEY_ESCAPE})
	assert(GameSession.key_overrides.is_empty())
	assert(GameSession.best_laps.is_empty())
	_replace('{"version":1,"car":69,"track":"fern_run","fov":65}')
	store.open_profile(PATH)
	store.changed()
	store.flush()
	assert(store._read(PATH).version == 2 and store._read(PATH + ".bak").version == 1)
	assert(GameSession.camera_fov == 65 and GameSession.selected_vehicle_id == 69)
	_replace(JSON.stringify({"version": 2, "time_trial": {
		"fern_run:69": {"time": 80, "sectors": [1, "bad", 5], "recent": [82, -1, null, 40]},
		"fern_run:3": {"time": -5}, "unknown:69": {"time": 1}, "main_world:99999": {"time": 20}
	}}))
	store.open_profile(PATH)
	assert(GameSession.best_laps.size() == 1)
	var restored := GameSession.get_best_record("fern_run", 69)
	assert(restored.time == 80 and restored.sectors.is_empty() and restored.recent == [82.0])
	_replace('{"version":99}')
	store.open_profile(PATH)
	store.changed()
	store.flush()
	assert(store._read(PATH).version == 99)
	print("Profile reload, live preview, reset, backup, malformed values and future version passed")
	quit()


func _replace(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
