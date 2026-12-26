extends CanvasLayer
## Touge Dusk main-screen HUD controller wired to Race Theory vehicles and circuits.

signal vehicle_selected(vehicle: Resource)
signal circuit_selected(circuit: Dictionary)
signal race_started(vehicle: Resource, circuit: Dictionary)
signal showroom_requested(vehicle: Resource)

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const SpeedHUD = preload("res://scripts/ui/speed_hud.gd")
const TougeButtonScript = preload("res://scripts/ui/touge_button.gd")
const UI_FONT = preload("res://resources/ui/touge_ui_font.tres")
const MONO_FONT = preload("res://resources/ui/hud_mono_font.tres")

const CIRCUITS := [
	{
		"key": "fern_run",
		"name": "FernRun Pass",
		"subtitle": "FERNRUN PASS · DUSK",
		"scene": "res://scenes/world/FernRun.tscn",
	},
	{
		"key": "main_world",
		"name": "Highland Pass",
		"subtitle": "HIGHLAND PASS · SUNSET",
		"scene": "res://scenes/world/main_world.tscn",
	},
	{
		"key": "saltwind",
		"name": "Saltwind Coast",
		"subtitle": "SALTWIND COAST · BREEZE",
		"scene": "res://scenes/world/Saltwind.tscn",
	},
	{
		"key": "red_gorge",
		"name": "RedGorge Canyon",
		"subtitle": "REDGORGE CANYON · DRY",
		"scene": "res://scenes/world/RedGorge.tscn",
	},
]

@export var auto_switch_scenes := true

@onready var _header: Control = $Control/Header
@onready var _circuit_card: Control = $Control/CircuitCard
@onready var _menu_wrap: MarginContainer = $Control/MarginContainer
@onready var _menu_box: VBoxContainer = $Control/MarginContainer/VBoxContainer
@onready var _drive_btn: Button = $Control/MarginContainer/VBoxContainer/drive
@onready var _garage_btn: Button = $Control/MarginContainer/VBoxContainer/garage
@onready var _tracks_btn: Button = $Control/MarginContainer/VBoxContainer/tracks
@onready var _showroom_btn: Button = $Control/MarginContainer/VBoxContainer/showroom
@onready var _settings_btn: Button = $Control/MarginContainer/VBoxContainer/settings
@onready var _quit_btn: Button = $Control/MarginContainer/VBoxContainer/quit
@onready var _vehicle_label: Label = $Control/ActionCluster/VehicleBadge/MarginContainer/VehicleName
@onready var _drawer_host: Control = $Control/DrawerHost
@onready var _drawer_title: Label = $Control/DrawerHost/DrawerPanel/Margin/VBox/Header/Title
@onready var _drawer_close: Button = $Control/DrawerHost/DrawerPanel/Margin/VBox/Header/Close
@onready var _drawer_list: VBoxContainer = $Control/DrawerHost/DrawerPanel/Margin/VBox/Scroll/List
@onready var _quit_backdrop: ColorRect = $Control/QuitBackdrop
@onready var _confirm_quit: PanelContainer = $Control/confirm_quit
@onready var _quit_confirm_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/HBoxContainer/confirm
@onready var _quit_deny_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/HBoxContainer/deny
@onready var _quit_close_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/Header/Close

var _entries: Array = []
var _vehicle_index := 0
var _circuit_index := 0
var _active_drawer := ""
var _menu_buttons: Array[Button] = []


static func preview_assets() -> Array:
	var entries := Catalog.discover()
	var assets := [CIRCUITS[_selected_circuit_index()]["scene"]]
	if not entries.is_empty():
		assets.append(entries[_selected_vehicle_index(entries)].model_path)
	return assets


static func _selected_vehicle_index(entries: Array) -> int:
	var target_id := GameSession.selected_vehicle_id if GameSession.selected_vehicle_id > 0 else 69
	for i in entries.size():
		if entries[i].catalog_id == target_id:
			return i
	return 0


static func _selected_circuit_index() -> int:
	var target_circuit := GameSession.selected_circuit_key if GameSession.selected_circuit_key != "" else "fern_run"
	for i in CIRCUITS.size():
		if CIRCUITS[i]["key"] == target_circuit:
			return i
	return 0


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_hud)
	_fit_hud()
	_entries = Catalog.discover()
	_vehicle_index = _selected_vehicle_index(_entries)
	_circuit_index = _selected_circuit_index()

	_menu_buttons = [_drive_btn, _garage_btn, _tracks_btn, _showroom_btn, _settings_btn, _quit_btn]
	for btn in _menu_buttons:
		btn.focus_entered.connect(_highlight_menu.bind(btn))
		btn.mouse_entered.connect(btn.grab_focus)

	_drive_btn.pressed.connect(_toggle_drawer.bind("drive"))
	_garage_btn.pressed.connect(_toggle_drawer.bind("garage"))
	_tracks_btn.pressed.connect(_toggle_drawer.bind("tracks"))
	_showroom_btn.pressed.connect(_open_showroom)
	_settings_btn.pressed.connect(_toggle_drawer.bind("settings"))
	_quit_btn.pressed.connect(_open_confirm_quit)
	_drawer_close.pressed.connect(_close_drawer)

	for btn in [_quit_confirm_btn, _quit_deny_btn]:
		btn.mouse_entered.connect(btn.grab_focus)
	_quit_confirm_btn.focus_next = _quit_deny_btn.get_path()
	_quit_confirm_btn.focus_previous = _quit_deny_btn.get_path()
	_quit_deny_btn.focus_next = _quit_confirm_btn.get_path()
	_quit_deny_btn.focus_previous = _quit_confirm_btn.get_path()
	_quit_confirm_btn.pressed.connect(_quit)
	_quit_deny_btn.pressed.connect(_close_confirm_quit)
	_quit_close_btn.pressed.connect(_close_confirm_quit)
	_quit_backdrop.gui_input.connect(_on_quit_backdrop_input)
	_confirm_quit.visible = false
	_quit_backdrop.visible = false

	_refresh_hud()
	_highlight_menu(_drive_btn)
	_drive_btn.grab_focus()


func _fit_hud() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var factor := minf(viewport_size.x / 1920.0, viewport_size.y / 1080.0)
	$Control.scale = Vector2.ONE * factor
	$Control.size = viewport_size / maxf(factor, 0.001)


func get_selected_vehicle() -> Resource:
	return _entries[_vehicle_index] if not _entries.is_empty() else null


func get_selected_circuit() -> Dictionary:
	return CIRCUITS[_circuit_index]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if _confirm_quit.visible:
		if event.keycode == KEY_ESCAPE or event.is_action_pressed("quit"):
			_close_confirm_quit()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quit"):
		_open_confirm_quit()
		get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE:
			if _drawer_host.visible:
				_close_drawer()
				get_viewport().set_input_as_handled()
		KEY_BRACKETLEFT:
			_cycle_vehicle(-1)
			get_viewport().set_input_as_handled()
		KEY_BRACKETRIGHT:
			_cycle_vehicle(1)
			get_viewport().set_input_as_handled()


func _highlight_menu(target: Button) -> void:
	for btn in _menu_buttons:
		if "selected" in btn:
			btn.selected = btn == target

func _cycle_vehicle(step: int) -> void:
	if _entries.is_empty():
		return
	_select_vehicle(posmod(_vehicle_index + step, _entries.size()))

func _rating_class(score: int) -> String:
	if score >= 90:
		return "CLASS S+"
	if score >= 80:
		return "CLASS S"
	if score >= 68:
		return "CLASS A"
	return "CLASS B"


func _format_best_lap(circuit_key: String) -> String:
	var entry = get_selected_vehicle()
	if not entry:
		return "--:--.--"
	return SpeedHUD.format_time(GameSession.get_best_lap(circuit_key, entry.catalog_id))


func _refresh_hud() -> void:
	var track: Dictionary = CIRCUITS[_circuit_index]
	_header.subtitle = track["subtitle"]
	_circuit_card.track_key = track["key"]
	_circuit_card.best_lap = _format_best_lap(track["key"])

	if _entries.is_empty():
		_vehicle_label.text = "NO VEHICLES"
		_circuit_card.footer_text = "CLASS S · RWD"
	else:
		var entry = _entries[_vehicle_index]
		_vehicle_label.text = String(entry.display_name).to_upper().replace("(1994)", "’94")
		_vehicle_label.tooltip_text = entry.display_name
		if entry.stats:
			var cls := _rating_class(entry.stats.overall())
			_circuit_card.footer_text = "%s · %s" % [cls, entry.stats.drive]
		else:
			_circuit_card.footer_text = "#%03d" % entry.catalog_id

	if _drawer_host.visible and _active_drawer in ["tracks", "drive"]:
		_populate_drawer(_active_drawer)


func _launch_race(mode: GameSession.Mode = GameSession.Mode.FREE_DRIVE) -> void:
	var track: Dictionary = CIRCUITS[_circuit_index]
	var entry = get_selected_vehicle()
	if not entry:
		push_error("Select a vehicle first")
		return
	GameSession.selected_mode = mode
	GameSession.selected_vehicle_id = entry.catalog_id
	GameSession.selected_circuit_key = track["key"]
	race_started.emit(entry, track)
	if auto_switch_scenes:
		get_node("/root/LoadingScreen").load_scene("res://scenes/race.tscn", [track["scene"], entry.model_path])


func _open_showroom() -> void:
	var entry = get_selected_vehicle()
	if entry:
		GameSession.selected_vehicle_id = entry.catalog_id
	GameSession.selected_circuit_key = get_selected_circuit()["key"]
	showroom_requested.emit(entry)
	var path := "res://scenes/showroom/showroom.tscn"
	if auto_switch_scenes and ResourceLoader.exists(path):
		get_node("/root/LoadingScreen").load_scene(path, [entry.model_path] if entry else [])


func _toggle_drawer(kind: String) -> void:
	if _drawer_host.visible and _active_drawer == kind:
		_close_drawer()
		return
	_active_drawer = kind
	_populate_drawer(kind)
	_menu_wrap.visible = false
	_drawer_host.visible = true


func _close_drawer() -> void:
	_drawer_host.visible = false
	_menu_wrap.visible = true
	_active_drawer = ""
	_drive_btn.grab_focus()


func _clear_drawer_list() -> void:
	for child in _drawer_list.get_children():
		_drawer_list.remove_child(child)
		child.queue_free()


func _make_drawer_row(title_txt: String, right_txt: String, is_active: bool) -> Button:
	var btn := TougeButtonScript.new()
	btn.flat = true
	btn.custom_minimum_size = Vector2(0.0, 46.0)
	btn.cuts = Vector4(0.0, 6.0, 20.0, 0.0)
	btn.show_chevron = true
	btn.selected = is_active

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 38)
	margin.add_theme_constant_override("margin_right", 28)
	btn.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var left := Label.new()
	left.text = title_txt
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.clip_text = true
	left.add_theme_font_override("font", UI_FONT)
	left.add_theme_font_size_override("font_size", 16)
	left.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0))
	hbox.add_child(left)

	var right := Label.new()
	right.text = right_txt
	right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_theme_font_override("font", MONO_FONT)
	right.add_theme_font_size_override("font_size", 13)
	right.add_theme_color_override("font_color", Color(0.98, 0.78, 0.35) if is_active else Color(0.68, 0.75, 0.84))
	hbox.add_child(right)

	return btn


func _populate_drawer(kind: String) -> void:
	_clear_drawer_list()
	match kind:
		"drive":
			_drawer_title.text = "Drive"
			var track: Dictionary = CIRCUITS[_circuit_index]
			var best_txt := _format_best_lap(track["key"])
			var free_row := _make_drawer_row("FREE DRIVE", "OPEN TRACK", GameSession.selected_mode == GameSession.Mode.FREE_DRIVE)
			free_row.pressed.connect(_launch_race.bind(GameSession.Mode.FREE_DRIVE))
			_drawer_list.add_child(free_row)
			var tt_row := _make_drawer_row("TIME TRIAL", "BEST " + best_txt, GameSession.selected_mode == GameSession.Mode.TIME_TRIAL)
			tt_row.pressed.connect(_launch_race.bind(GameSession.Mode.TIME_TRIAL))
			_drawer_list.add_child(tt_row)
			var focus_row := tt_row if GameSession.selected_mode == GameSession.Mode.TIME_TRIAL else free_row
			focus_row.grab_focus()
		"garage":
			_drawer_title.text = "VEHICLES"
			for i in _entries.size():
				var entry = _entries[i]
				var info := "#%03d" % entry.catalog_id
				if entry.stats:
					info = "#%03d · %s · %d HP" % [entry.catalog_id, entry.stats.drive, entry.stats.power_hp]
				var row := _make_drawer_row(String(entry.display_name).to_upper(), info, i == _vehicle_index)
				row.pressed.connect(_select_vehicle.bind(i))
				_drawer_list.add_child(row)
		"tracks":
			_drawer_title.text = "Tracks"
			for i in CIRCUITS.size():
				var track: Dictionary = CIRCUITS[i]
				var row := _make_drawer_row(String(track["name"]).to_upper(), _format_best_lap(track["key"]), i == _circuit_index)
				row.pressed.connect(_select_circuit.bind(i))
				_drawer_list.add_child(row)
		"settings":
			_drawer_title.text = "Settings"
			var is_fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			var fs_row := _make_drawer_row("FULLSCREEN MODE", "ON" if is_fs else "OFF", is_fs)
			fs_row.pressed.connect(_toggle_fullscreen)
			_drawer_list.add_child(fs_row)

			var vsync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
			var vs_row := _make_drawer_row("VERTICAL SYNC (VSYNC)", "ON" if vsync else "OFF", vsync)
			vs_row.pressed.connect(_toggle_vsync)
			_drawer_list.add_child(vs_row)


func _select_vehicle(index: int) -> void:
	_vehicle_index = index
	_refresh_hud()
	vehicle_selected.emit(get_selected_vehicle())
	if _active_drawer == "garage":
		_populate_drawer("garage")


func _select_circuit(index: int) -> void:
	_circuit_index = index
	_refresh_hud()
	circuit_selected.emit(get_selected_circuit())
	if _active_drawer == "tracks":
		_populate_drawer("tracks")


func _toggle_fullscreen() -> void:
	var is_fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN
	)
	_populate_drawer("settings")


func _toggle_vsync() -> void:
	var enabled := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_DISABLED if enabled else DisplayServer.VSYNC_ENABLED
	)
	_populate_drawer("settings")

func _open_confirm_quit() -> void:
	if _confirm_quit.visible:
		return
	_quit_backdrop.visible = true
	_confirm_quit.visible = true
	_quit_deny_btn.grab_focus()


func _close_confirm_quit() -> void:
	_confirm_quit.visible = false
	_quit_backdrop.visible = false
	if _drawer_host.visible:
		_drawer_close.grab_focus()
	else:
		_quit_btn.grab_focus()


func _on_quit_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_confirm_quit()


func _quit() -> void:
	get_tree().quit()
