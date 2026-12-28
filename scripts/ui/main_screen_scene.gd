extends Node3D
## 3D showcase host for the Touge Dusk main screen: swaps live tracks and vehicles.

const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")

@onready var _world_stage: Node3D = $WorldStage
@onready var _car_anchor: Node3D = $CarAnchor
@onready var _camera: Camera3D = $CarAnchor/HeroCamera
@onready var _headlight_wash: SpotLight3D = $CarAnchor/HeadlightWash
@onready var _tail_glow: OmniLight3D = $CarAnchor/TailGlow
@onready var _hud: CanvasLayer = $HUD

var _track: Node3D
var _car: Node3D
var _cam_base := Vector3(-2.6, 1.05, 4.9)
var _cam_target := Vector3(-0.65, 0.70, -1.1)
var _elapsed := 0.0


func _ready() -> void:
	GameSession.apply_graphics(get_viewport())
	GameSession.apply_audio()
	_hud.vehicle_selected.connect(_show_vehicle)
	_hud.circuit_selected.connect(_show_circuit)
	if _hud.has_signal("graphics_changed"):
		_hud.graphics_changed.connect(_on_graphics_changed)
	_show_circuit(_hud.get_selected_circuit())
	_show_vehicle(_hud.get_selected_vehicle())


func _on_graphics_changed() -> void:
	GameSession.apply_track_graphics(_track)


func _process(delta: float) -> void:
	_elapsed += delta
	var sway := Vector3(sin(_elapsed * 0.35) * 0.045, cos(_elapsed * 0.27) * 0.02, 0.0)
	_camera.position = _cam_base + sway
	_camera.look_at(_car_anchor.to_global(_cam_target), Vector3.UP)


func _show_circuit(circuit: Dictionary) -> void:
	var path: String = circuit.get("scene", "")
	if not ResourceLoader.exists(path):
		return
	if _track:
		_world_stage.remove_child(_track)
		_track.queue_free()
		_track = null

	var packed := load(path) as PackedScene
	if not packed:
		return
	_track = packed.instantiate() as Node3D
	if not _track:
		return
	_world_stage.add_child(_track)

	for cam in _track.find_children("*", "Camera3D", true, false):
		cam.current = false
	_camera.current = true

	_apply_dusk_atmosphere(_track, String(circuit.get("key", "fern_run")))
	GameSession.apply_track_graphics(_track)

	var spawn := _find_track_spot(_track)
	_car_anchor.global_transform = spawn
	_frame_vehicle()


func _find_track_spot(track: Node3D) -> Transform3D:
	var grid := track.get_node_or_null("Racing/Grid")
	if grid and grid.get_child_count() > 0:
		return (grid.get_child(0) as Node3D).global_transform
	var marker := track.get_node_or_null("FutureVehicleSpawn") as Node3D
	if marker:
		return marker.global_transform
	return Transform3D.IDENTITY


static func _apply_dusk_atmosphere(track: Node3D, key: String) -> void:
	var env_node := track.get_node_or_null("Environment") as WorldEnvironment
	var sun := track.get_node_or_null("Sun") as DirectionalLight3D
	if env_node and env_node.environment:
		var env := env_node.environment.duplicate() as Environment
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.ssr_enabled = false
		env.glow_enabled = false
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var sky := env.sky.duplicate() as Sky
			var mat := env.sky.sky_material.duplicate() as ProceduralSkyMaterial
			# The low-resolution cirrus map breaks into squares near the horizon.
			mat.sky_cover = null
			mat.sky_curve = 0.42
			match key:
				"fern_run":
					mat.sky_top_color = Color(0.08, 0.14, 0.25, 1.0)
					mat.sky_horizon_color = Color(0.28, 0.34, 0.48, 1.0)
					mat.ground_horizon_color = Color(0.16, 0.21, 0.29, 1.0)
					env.fog_light_color = Color(0.20, 0.27, 0.39, 1.0)
					env.fog_density = 0.0019
				"main_world":
					mat.sky_top_color = Color(0.15, 0.28, 0.49)
					mat.sky_horizon_color = Color(1.0, 0.62, 0.38)
					mat.ground_horizon_color = Color(0.64, 0.44, 0.38)
					env.fog_light_color = Color(0.83, 0.62, 0.51)
					env.fog_density = 0.0012
				"saltwind":
					mat.sky_top_color = Color(0.12, 0.20, 0.34, 1.0)
					mat.sky_horizon_color = Color(0.42, 0.46, 0.56, 1.0)
					env.fog_density = 0.0013
				"red_gorge":
					mat.sky_top_color = Color(0.15, 0.16, 0.28, 1.0)
					mat.sky_horizon_color = Color(0.62, 0.38, 0.28, 1.0)
					env.fog_density = 0.0012
			sky.sky_material = mat
			env.sky = sky
		env_node.environment = env

	if sun:
		match key:
			"fern_run":
				sun.light_color = Color(0.66, 0.76, 0.96, 1.0)
				sun.light_energy = 0.62
			"main_world":
				sun.light_color = Color(1.0, 0.81, 0.65)
				sun.light_energy = 1.28
			"red_gorge":
				sun.light_color = Color(1.0, 0.78, 0.58, 1.0)
				sun.light_energy = 1.25
			_:
				sun.light_color = Color(0.86, 0.84, 0.94, 1.0)
				sun.light_energy = 0.95


func _show_vehicle(entry: Resource) -> void:
	if _car:
		_car_anchor.remove_child(_car)
		_car.queue_free()
		_car = null
	if not entry:
		return
	var next := Loader.create(entry)
	if not next:
		return
	_car = next
	_car_anchor.add_child(_car)
	if _car.panels:
		_car.panels.set_running_lights(true)
	_frame_vehicle()


func _frame_vehicle() -> void:
	var span := 4.8
	if _car and _car.body_bounds.has_volume():
		span = clampf(_car.body_bounds.size.length(), 4.2, 6.2)
	# Rear-left low 3/4 view placing the car center-right, matching Touge Dusk framing.
	_cam_base = Vector3(-span * 0.56, span * 0.22, span * 0.98)
	_cam_target = Vector3(-span * 0.11, span * 0.17, -span * 0.24)
	_camera.position = _cam_base
	_camera.look_at(_car_anchor.to_global(_cam_target), Vector3.UP)
	_headlight_wash.position = Vector3(0.0, 0.58, -span * 0.40)
	_tail_glow.position = Vector3(0.0, 0.62, span * 0.48)
