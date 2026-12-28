extends Node3D

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")

@export var initial_vehicle_id := 0
@onready var _camera := $Camera
@onready var _entries := Catalog.discover()
var _index := -1
var _vehicle: Node3D
var _preview := false
var _elapsed := 0.0


func _ready() -> void:
	$Overlay/Performance.action_requested.connect(_action)
	var target_id := initial_vehicle_id
	if target_id <= 0 and GameSession.selected_vehicle_id > 0:
		target_id = GameSession.selected_vehicle_id
	var start := 0
	for i in _entries.size():
		if _entries[i].catalog_id == target_id:
			start = i
			break
	_select(start, 1)
	if not _vehicle:
		push_warning("No displayable vehicles found.")


func _select(start: int, step: int) -> void:
	for offset in _entries.size():
		var i := posmod(start + offset * step, _entries.size())
		if i == _index:
			return
		var entry = _entries[i]
		var next := Loader.create(entry)
		if not next:
			continue
		add_child(next)
		if not _camera.focus(next):
			next.free()
			continue
		if _vehicle:
			_vehicle.free()
		_vehicle = next
		$Overlay/Performance.show_entry(entry, i, _entries.size())
		$Overlay/Performance.set_panels(false)
		_index = i
		print("Showroom #%03d · %s" % [entry.catalog_id, entry.display_name])
		return


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	_action(event.keycode)


func _action(key: Key) -> void:
	match key:
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER:
			if key != KEY_ESCAPE and _vehicle:
				GameSession.selected_vehicle_id = _vehicle.definition.catalog_id
				get_node("/root/ProfileStore").changed()
			get_viewport().set_input_as_handled()
			get_node("/root/LoadingScreen").load_main_menu()
			return
		KEY_S:
			$Overlay/Performance.visible = not $Overlay/Performance.visible
		KEY_LEFT:
			_select(_index - 1, -1)
		KEY_RIGHT:
			_select(_index + 1, 1)
		KEY_P:
			if _vehicle and _vehicle.panels:
				_vehicle.panels.toggle()
				$Overlay/Performance.set_panels(_vehicle.panels._target > 0)
		KEY_W:
			_preview = not _preview
			$Overlay/Performance.set_wheels(_preview)
			_elapsed = 0.0
			if _vehicle:
				for wheel in _vehicle.wheels:
					wheel.reset()
				_vehicle.pose_steering(0.0)
		KEY_SPACE:
			_camera.reverse_view()
		_:
			return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _preview or not _vehicle:
		return
	_elapsed += delta
	var steer := deg_to_rad(12.0) * sin(_elapsed * 1.6)
	for wheel in _vehicle.wheels:
		wheel.pose(steer, delta * 0.75, 0.0)
	_vehicle.pose_steering(steer)
