extends Node3D

const Menu = preload("res://scripts/ui/main_screen_hud.gd")
const Preview = preload("res://scripts/ui/main_screen_scene.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const ChaseCamera = preload("res://scripts/driving/chase_camera.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Feedback = preload("res://scripts/driving/vehicle_feedback.gd")
const Director = preload("res://scripts/racing/race_director.gd")

const Overlay = preload("res://scripts/ui/race_overlay.gd")
var overlay: Overlay
var _circuit_name := ""
var _leaving := false
var feedback: Feedback
var director: Director
var _wait_for_release := false
var _focused := true

@onready var anchor: Controller = $car
@onready var camera: ChaseCamera = $car/chase_camera
@onready var display = $SpeedHUD/Display
@onready var submenu = $"sub-menu"

func _ready() -> void:
	GameSession.apply_graphics(get_viewport())
	GameSession.apply_audio()
	var key := GameSession.selected_circuit_key
	if key.is_empty():
		key = "fern_run"  # F6 without visiting the menu
	var vehicle_id := GameSession.selected_vehicle_id
	if vehicle_id == 0:
		vehicle_id = 69  # F6 default, Toyota Supra

	var track := load_track(key)
	if track == null:
		push_error("Cannot load circuit " + key)
		return
	Preview._apply_dusk_atmosphere(track, key)
	GameSession.apply_track_graphics(track)

	var grid := track.get_node_or_null("Racing/Grid")
	if grid == null or grid.get_child_count() == 0:
		push_error("Missing starting grid on " + key)
		return
	var slot := grid.get_child(0) as Node3D
	if slot == null:
		push_error("First grid slot must be a Node3D")
		return
	anchor.global_transform = slot.global_transform

	var model := load_car(vehicle_id)
	if model == null:
		push_error("Cannot load vehicle %d" % vehicle_id)
		return
	if not anchor.mount(model):
		model.free()
		push_error("Cannot mount vehicle %d" % vehicle_id)
		return

	GameSession.apply_car_graphics(model)
	feedback = Feedback.new()
	add_child(feedback)
	feedback.bind(anchor, track)
	tree_exiting.connect(feedback.shutdown)
	anchor.recovered.connect(_block_held_inputs)
	camera.follow(anchor)
	anchor.recovered.connect(camera.snap)
	director = Director.new()
	add_child(director)
	director.setup(GameSession.selected_mode, key, vehicle_id, track, anchor, camera, feedback, display, submenu)
	tree_exiting.connect(director.cleanup)
	submenu.restart_requested.connect(_on_restart_requested)
	submenu.graphics_changed.connect(_on_graphics_changed)
	submenu.settings_changed.connect(_on_settings_changed)
	display.mode = GameSession.default_hud_mode
	display.bind_track(track, director.route)
	if director.mode == GameSession.Mode.QUICK_RACE:
		slot = grid.get_child(director.Pace.grid_position(GameSession.race_difficulty, director.field.racers.size() - 1) - 1)
		camera.snap()
		overlay = Overlay.new()
		add_child(overlay)
		overlay.retry_requested.connect(_on_restart_requested)
		overlay.garage_requested.connect(_return_to_menu.bind("garage"))
		overlay.tracks_requested.connect(_return_to_menu.bind("tracks"))
		overlay.menu_requested.connect(_return_to_menu.bind(""))
		overlay.show_countdown("3")
	_update_hud()
	print("Race loaded ", key, " / ", model.name, " / ", slot.name, " / ", GameSession.mode_label(director.mode))


func load_track(key: String) -> Node3D:
	for circuit in Menu.CIRCUITS:
		if circuit["key"] == key:
			_circuit_name = circuit["name"]
			var packed := load(circuit["scene"]) as PackedScene
			if packed == null:
				return null
			var track := packed.instantiate() as Node3D
			if track:
				$scene.add_child(track)
			return track
	return null


func load_car(vehicle_id: int) -> Node3D:
	for entry in Catalog.discover():
		if entry.catalog_id == vehicle_id:
			return Loader.create(entry)
	return null


func _return_to_menu(drawer: String) -> void:
	if _leaving:
		return
	_leaving = true
	GameSession.return_drawer = drawer
	get_node("/root/LoadingScreen").load_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if overlay and overlay.results_visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		submenu.open_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_block_held_inputs()
		if is_instance_valid(anchor):
			anchor.clear_inputs()


func _block_held_inputs() -> void:
	_wait_for_release = true


func _on_restart_requested() -> void:
	_block_held_inputs()
	if is_instance_valid(director):
		director.restart()
		if overlay:
			display.show()
			overlay.show_countdown("3")
			_update_hud()


func _on_graphics_changed() -> void:
	GameSession.apply_car_graphics(anchor.model)
	if director.field:
		for racer in director.field.racers:
			if racer.driver:
				GameSession.apply_car_graphics(racer.car.model)
	var track := $scene.get_child(0) as Node3D if $scene.get_child_count() > 0 else null
	if track:
		GameSession.apply_track_graphics(track)


func _on_settings_changed() -> void:
	if is_instance_valid(display):
		display.mode = GameSession.default_hud_mode
	if is_instance_valid(camera) and is_instance_valid(anchor) and anchor.model:
		camera.update_view(0.0, false, true)


func _physics_process(delta: float) -> void:
	if not anchor.model or not _focused or _leaving or (overlay and overlay.results_visible):
		return
	if overlay:
		director.tick_countdown(delta)
		var text := str(ceili(director.countdown)) if director.countdown > 0 else ("GO!" if director.field.elapsed < 0.8 else "")
		overlay.show_countdown(text)
	var steer := Input.get_axis("drive_left", "drive_right")
	var gas := Input.get_action_strength("drive_throttle")
	var pedal := Input.get_action_strength("drive_brake")
	var hand := Input.is_action_pressed("drive_handbrake") or Input.is_action_just_pressed("drive_handbrake")
	if not director.player_can_drive():
		anchor.clear_inputs()
	elif _wait_for_release:
		_wait_for_release = steer != 0 or gas > 0 or pedal > 0 or hand or Input.is_action_pressed("drive_recover")
		anchor.drive(delta, 0, 0, 0, false)
	elif Input.is_action_just_pressed("drive_recover"):
		director.recover_car()
	else:
		anchor.drive(delta, steer, gas, pedal, hand)

	feedback.update_feedback(delta)
	camera.update_view(delta, not _wait_for_release and Input.is_action_pressed("drive_rear_view"))
	director.step(delta)
	_update_hud()
	if overlay and director.state == Director.State.RESULTS:
		display.hide()
		feedback.clear()
		overlay.show_results(director.field, _circuit_name)


func _update_hud() -> void:
	display.set_vehicle(anchor.speed_kmh, anchor.gear, anchor.rpm, anchor.redline,
		anchor.throttle, maxf(anchor.brake, anchor.handbrake))
	var rivals := PackedVector3Array()
	if director.field:
		for racer in director.field.racers:
			if racer.driver:
				rivals.append(racer.car.global_position)
	display.set_positions(anchor.global_transform, rivals)
