extends CanvasLayer
## Touge Dusk main-screen HUD controller wired to Race Theory vehicles and circuits.

signal vehicle_selected(vehicle: Resource)
signal circuit_selected(circuit: Dictionary)
signal race_started(vehicle: Resource, circuit: Dictionary)
signal showroom_requested(vehicle: Resource)
signal graphics_changed

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const SpeedHUD = preload("res://scripts/ui/speed_hud.gd")
const SettingsPanelScene = preload("res://scenes/settings_panel.tscn")
const DrawerRow = preload("res://scripts/ui/touge_drawer_row.gd")
const CircuitCard = preload("res://scripts/ui/touge_circuit_card.gd")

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
@onready var _drawer_count: Label = $Control/DrawerHost/DrawerPanel/Margin/VBox/Header/Count
@onready var _drawer_close: Button = $Control/DrawerHost/DrawerPanel/Margin/VBox/Header/Close
@onready var _drawer_scroll: ScrollContainer = $Control/DrawerHost/DrawerPanel/Margin/VBox/Scroll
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
var _settings_panel: Control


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
	_settings_btn.pressed.connect(_open_settings)
	_quit_btn.pressed.connect(_open_confirm_quit)
	_drawer_close.pressed.connect(_close_drawer)

	_settings_panel = SettingsPanelScene.instantiate()
	_settings_panel.name = "SettingsPanel"
	add_child(_settings_panel)
	_settings_panel.graphics_changed.connect(graphics_changed.emit)
	_settings_panel.closed.connect(_on_settings_closed)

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
	if GameSession.return_drawer in ["garage", "tracks"]:
		_toggle_drawer(GameSession.return_drawer)
		GameSession.return_drawer = ""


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
	if _settings_panel and _settings_panel.visible:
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
	_remember_selection()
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


func _open_settings() -> void:
	if _drawer_host.visible:
		_drawer_host.visible = false
		_active_drawer = ""
	_menu_wrap.visible = false
	_header.visible = false
	_circuit_card.visible = false
	_settings_panel.open_panel()


func _on_settings_closed() -> void:
	_header.visible = true
	_circuit_card.visible = true
	_menu_wrap.visible = true
	_settings_btn.grab_focus()


func _toggle_drawer(kind: String) -> void:
	if _drawer_host.visible and _active_drawer == kind:
		_close_drawer()
		return
	_active_drawer = kind
	_menu_wrap.visible = false
	_drawer_host.visible = true
	_populate_drawer(kind)


func _close_drawer() -> void:
	_drawer_host.visible = false
	_menu_wrap.visible = true
	_active_drawer = ""
	_drive_btn.grab_focus()


func _clear_drawer_list() -> void:
	for child in _drawer_list.get_children():
		_drawer_list.remove_child(child)
		child.queue_free()


func _populate_drawer(kind: String) -> void:
	_clear_drawer_list()
	_drawer_title.text = kind.capitalize()
	_drawer_host.offset_top = -680 if kind == "drive" else -810
	match kind:
		"drive":
			_drawer_count.text = CIRCUITS[_circuit_index]["name"].to_upper()
			var trial := GameSession.selected_mode == GameSession.Mode.TIME_TRIAL
			var free_row := DrawerRow.new(DrawerRow.Kind.FREE_DRIVE, "FREE DRIVE",
				"Explore the circuit", "UNTIMED", GameSession.selected_mode == GameSession.Mode.FREE_DRIVE)
			free_row.pressed.connect(_launch_race.bind(GameSession.Mode.FREE_DRIVE))
			_drawer_list.add_child(free_row)
			var key: String = CIRCUITS[_circuit_index]["key"]
			var car = get_selected_vehicle()
			var caption := "Beat your best lap"
			if car:
				var record := GameSession.get_best_record(key, car.catalog_id)
				if not record.is_empty() and not record.recent.is_empty():
					caption = "LAST  " + SpeedHUD.format_time(record.recent.back())
			var tt_row := DrawerRow.new(DrawerRow.Kind.TIME_TRIAL, "TIME TRIAL",
				caption, _format_best_lap(key), trial)
			tt_row.pressed.connect(_launch_race.bind(GameSession.Mode.TIME_TRIAL))
			_drawer_list.add_child(tt_row)
			var quick := DrawerRow.new(DrawerRow.Kind.QUICK_RACE, "QUICK RACE",
				"Race against AI drivers", "GRID", GameSession.selected_mode == GameSession.Mode.QUICK_RACE)
			quick.pressed.connect(_open_quick_race)
			_drawer_list.add_child(quick)
		"garage":
			_drawer_count.text = "%02d CARS" % _entries.size()
			for i in _entries.size():
				var entry = _entries[i]
				var info := "#%03d" % entry.catalog_id
				var grade := "–"
				if entry.stats:
					info += "   /   %s   /   %d HP" % [entry.stats.drive, entry.stats.power_hp]
					grade = _rating_class(entry.stats.overall()).trim_prefix("CLASS ")
				var row := DrawerRow.new(DrawerRow.Kind.VEHICLE, String(entry.display_name).to_upper(),
					info, grade, i == _vehicle_index)
				row.pressed.connect(_select_vehicle.bind(i))
				_drawer_list.add_child(row)
		"tracks":
			_drawer_count.text = "%02d CIRCUITS" % CIRCUITS.size()
			for i in CIRCUITS.size():
				var track: Dictionary = CIRCUITS[i]
				var caption := "%02d   /   %s" % [i + 1, track["subtitle"].get_slice(" · ", 1)]
				var row := DrawerRow.new(DrawerRow.Kind.CIRCUIT, track["name"].to_upper(),
					caption, _format_best_lap(track["key"]), i == _circuit_index)
				row.route = CircuitCard.route_points(track["key"])
				row.pressed.connect(_select_circuit.bind(i))
				_drawer_list.add_child(row)
	for row in _drawer_list.get_children():
		if row.selected:
			row.grab_focus()
			if kind == "garage":
				# Scroll only after the new rows have been laid out.
				get_tree().process_frame.connect(_center_vehicle, CONNECT_ONE_SHOT)
			break


func _center_vehicle() -> void:
	if _active_drawer == "garage":
		# Align the six visible rows to their edges, keeping two cars above the selection.
		var first := _drawer_list.get_child(maxi(0, _vehicle_index - 2)) as Control
		_drawer_scroll.scroll_vertical = roundi(first.position.y)


func _remember_selection() -> void:
	var entry = get_selected_vehicle()
	if entry:
		GameSession.selected_vehicle_id = entry.catalog_id
	GameSession.selected_circuit_key = get_selected_circuit()["key"]
	get_node("/root/ProfileStore").changed()


func _select_vehicle(index: int) -> void:
	if index == _vehicle_index:
		_refresh_hud()
		return
	# Keep the scroll position and focus instead of rebuilding all 72 buttons.
	if _active_drawer == "garage":
		for i in [_vehicle_index, index]:
			var row = _drawer_list.get_child(i)
			row.selected = i == index
			if row.selected:
				row.grab_focus()
	_vehicle_index = index
	_remember_selection()
	_refresh_hud()
	vehicle_selected.emit(get_selected_vehicle())


func _select_circuit(index: int) -> void:
	if index == _circuit_index:
		_refresh_hud()
		return
	_circuit_index = index
	_remember_selection()
	_refresh_hud()
	circuit_selected.emit(get_selected_circuit())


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

func _open_quick_race() -> void:
	_clear_drawer_list()
	_active_drawer = "quick"
	_drawer_host.offset_top = -760
	_drawer_title.text = "Quick Race"
	var setup := preload("res://scripts/ui/quick_race_setup.gd").new()
	_drawer_list.add_child(setup)
	setup.race_requested.connect(_launch_race.bind(GameSession.Mode.QUICK_RACE))
	setup.back_requested.connect(_toggle_drawer.bind("drive"))
