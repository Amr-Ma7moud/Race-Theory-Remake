extends Node
## Restore before splash preloads the selected car and world. Only explicit
## changes are written, so a first run never replaces an unreadable profile.

const VERSION := 2
# Up to 72 cars x 4 tracks with 20 recent times and three best-lap splits.
const MAX_PROFILE_BYTES := 1024 * 1024
const PATH := "user://profile.json"
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")

var _path := ""
var _dirty := false
var _timer := Timer.new()
var _display := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_timer.one_shot = true
	_timer.wait_time = 0.35
	add_child(_timer)
	_timer.timeout.connect(flush)
	# Standalone benchmarks and test scripts must not touch the player's data.
	var args := OS.get_cmdline_args()
	if "-s" not in args and "--script" not in args:
		open_profile(PATH)


func _exit_tree() -> void:
	flush()


func open_profile(path: String) -> void:
	_path = path
	_dirty = false
	_display.clear()
	GameSession.clear_records()
	var data := _read(path)
	if data.is_empty():
		data = _read(path + ".bak")
		if not data.is_empty():
			push_warning("Restoring the previous player profile from backup.")
	if data.is_empty():
		if FileAccess.file_exists(path):
			push_warning("Cannot read player profile. Using defaults.")
		return
	if data.version != 1 and data.version != VERSION:
		push_warning("Unknown profile version. Saving disabled to preserve it.")
		_path = ""
		return
	GameSession.selected_vehicle_id = 0
	GameSession.selected_circuit_key = ""
	var id := _index(data, "car", 0, 999999)
	var vehicles := Catalog.discover()
	for entry in vehicles:
		if entry.catalog_id == id:
			GameSession.selected_vehicle_id = entry.catalog_id
			break
	var menu = load("res://scripts/ui/main_screen_hud.gd")
	# Version 1 has settings and selections only. Upgrade on the next save.
	var records = data.get("time_trial", {}) if data.version == VERSION else {}
	for track in menu.CIRCUITS:
		if data.get("track") is String and data.track == track.key:
			GameSession.selected_circuit_key = track.key
		if records is Dictionary:
			for entry in vehicles:
				var key := GameSession.record_key(track.key, entry.catalog_id)
				if records.get(key) is Dictionary:
					_restore_record(key, records[key])
	GameSession.render_scale_index = _index(data, "scale", 0, GameSession.RENDER_SCALES.size() - 1)
	GameSession.shadow_quality = _index(data, "shadows", 2, 3) as GameSession.ShadowQuality
	GameSession.fxaa_enabled = _flag(data, "fxaa", true)
	GameSession.sync_graphics_preset()
	GameSession.master_volume = _number(data, "master", 1, 0, 1)
	GameSession.engine_volume = _number(data, "engine", 1, 0, 1)
	GameSession.effects_volume = _number(data, "effects", 1, 0, 1)
	GameSession.ambience_volume = _number(data, "ambience", 1, 0, 1)
	GameSession.steering_sensitivity = _number(data, "steering", 1, 0.6, 1.5)
	GameSession.camera_fov = _number(data, "fov", 60, 55, 75)
	GameSession.speed_fov_enabled = _flag(data, "speed_fov", true)
	GameSession.default_hud_mode = _index(data, "hud", 0, 2)
	GameSession.restore_bindings(data["keys"] if data.get("keys") is Dictionary else {})
	for key in ["fullscreen", "vsync"]:
		if data.get(key) is bool:
			set_display(key, data[key])
	GameSession.apply_audio()


func _restore_record(key: String, data: Dictionary) -> void:
	var best := _number(data, "time", -1, 0, INF)
	if not is_finite(best) or best <= 0:
		return
	var sectors := PackedFloat32Array()
	if data.get("sectors") is Array and data.sectors.size() == 3:
		for split in data.sectors:
			if typeof(split) in [TYPE_FLOAT, TYPE_INT] and split > 0 and split <= best:
				sectors.append(split)
		if sectors.size() != 3 or not is_equal_approx(sectors[0] + sectors[1] + sectors[2], best):
			sectors.clear()
	var recent := []
	if data.get("recent") is Array:
		for lap in data.recent.slice(-GameSession.RECENT_LAP_LIMIT):
			if typeof(lap) in [TYPE_FLOAT, TYPE_INT] and is_finite(lap) and lap >= best:
				recent.append(lap)
	var count := _index(data, "count", 0, 2147483647)
	GameSession.best_laps[key] = {
		"time": best, "sectors": sectors, "recent": recent,
		"count": maxi(count, maxi(1, recent.size())),
	}


func set_display(key: String, enabled: bool) -> void:
	_display[key] = enabled
	if DisplayServer.get_name() == "headless":
		return
	if key == "fullscreen":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)
	elif key == "vsync":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED)


func reset_display() -> void:
	_display.clear()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(ProjectSettings.get_setting("display/window/size/mode"))
		DisplayServer.window_set_vsync_mode(ProjectSettings.get_setting("display/window/vsync/vsync_mode", 1))


func changed() -> void:
	if not _path.is_empty():
		_dirty = true
		_timer.start()


func flush() -> void:
	if not _dirty:
		return
	var data := {
		"version": VERSION, "car": GameSession.selected_vehicle_id,
		"track": GameSession.selected_circuit_key, "scale": GameSession.render_scale_index,
		"fxaa": GameSession.fxaa_enabled, "shadows": GameSession.shadow_quality,
		"master": GameSession.master_volume, "engine": GameSession.engine_volume,
		"effects": GameSession.effects_volume, "ambience": GameSession.ambience_volume,
		"steering": GameSession.steering_sensitivity, "fov": GameSession.camera_fov,
		"speed_fov": GameSession.speed_fov_enabled, "hud": GameSession.default_hud_mode,
		"keys": GameSession.key_overrides,
		"time_trial": GameSession.best_laps,
	}
	data.merge(_display)
	if _write(JSON.stringify(data, "", true, true)):
		_dirty = false
	else:
		push_warning("Could not save player profile. Changes are still active this session.")


func _write(content: String) -> bool:
	if content.to_utf8_buffer().size() > MAX_PROFILE_BYTES:
		return false
	var tmp := _path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(content)
	file.close()
	if FileAccess.get_file_as_string(tmp) != content:
		return false
	var previous = _read(_path).get("version")
	if previous == 1 or previous == VERSION:
		if DirAccess.rename_absolute(_path, _path + ".bak") != OK:
			return false
	return DirAccess.rename_absolute(tmp, _path) == OK


func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > MAX_PROFILE_BYTES:
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {}
	var data = parser.data
	if data is Dictionary and typeof(data.get("version")) in [TYPE_INT, TYPE_FLOAT]:
		return data
	return {}


func _number(data: Dictionary, key: String, fallback: float, low: float, high: float) -> float:
	var value = data.get(key)
	return value if typeof(value) in [TYPE_FLOAT, TYPE_INT] and value >= low and value <= high else fallback


func _index(data: Dictionary, key: String, fallback: int, high: int) -> int:
	var value := _number(data, key, fallback, 0, high)
	return int(value) if value == floorf(value) else fallback


func _flag(data: Dictionary, key: String, fallback: bool) -> bool:
	return data[key] if data.get(key) is bool else fallback
