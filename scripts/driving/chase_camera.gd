extends Camera3D
## World-space chase rig. Advance after the controller has finished each physics tick.

const Controller = preload("res://scripts/driving/car_controller.gd")
const BASE_FOV := 60.0
const PROBE_RADIUS := 0.22

var _car: Controller
var _probe := PhysicsShapeQueryParameters3D.new()
var _heading := Vector3.FORWARD
var _offset := Vector3.ZERO
var _distance := 6.0
var _height := 1.25
var _extension := 1.0
var _rear := false
var _kick := Vector3.ZERO
var _kick_time := 0.0


func follow(car: Controller) -> void:
	_car = car
	_car.impacted.connect(_on_impact)
	var bounds := car.model.body_bounds
	_distance = clampf(3.1 + bounds.size.z * 0.65, 5.5, 7.1)
	_height = clampf(bounds.end.y + 0.15, 1.25, 2.1)
	var sphere := SphereShape3D.new()
	sphere.radius = PROBE_RADIUS
	_probe.shape = sphere
	_probe.exclude = [car.get_rid()]
	top_level = true
	near = 0.06
	snap()
	make_current()


func _on_impact(strength: float) -> void:
	# Camera inertia points into the struck side. Keep it inside the wall probe.
	var weight := smoothstep(1.5, 22.0, strength)
	_kick = (Vector3.DOWN * 0.16 - _car.impact_normal * 0.38) * weight
	_kick_time = 0.0


func snap() -> void:
	update_view(0.0, false, true)
	reset_physics_interpolation()


func update_view(delta: float, rear: bool, instant := false) -> void:
	var forward := -_car.global_basis.z
	var speed := absf(_car.speed_kmh)
	if _car.speed_kmh > 8:
		# Look further down the path while the car is sideways.
		var follow_motion := lerpf(0.28, 0.72, _car.drift_amount)
		forward = forward.slerp(_car.velocity.normalized(), follow_motion)
	var cut := instant or rear != _rear
	_rear = rear
	_heading = forward if cut else _heading.slerp(forward, 1.0 - exp(-10.0 * delta))
	var direction := -_heading if rear else _heading
	var up := Vector3.UP.slerp(_car.global_basis.y, 0.18)
	var pivot := _car.global_position + up * _height
	# Dampen the offset separately so fast cars never outrun their camera.
	var desired := up * 1.05 - direction * _distance
	_offset = desired if cut else _offset.lerp(desired, 1.0 - exp(-16.0 * delta))
	var displacement := Vector3.ZERO
	if cut:
		_kick = Vector3.ZERO
	elif not _kick.is_zero_approx():
		_kick_time += delta
		displacement = _kick * sin(39.0 * _kick_time) * exp(-11.0 * _kick_time)
		if _kick_time >= 0.45:
			_kick = Vector3.ZERO
	_probe.transform = Transform3D(Basis.IDENTITY, pivot)
	_probe.motion = _offset + displacement
	var safe := get_world_3d().direct_space_state.cast_motion(_probe)[0]
	# Retract immediately on contact, ease out after clearing a wall.
	_extension = safe if cut else minf(safe, _extension + delta * 1.8)
	global_position = pivot + _probe.motion * _extension
	look_at(pivot + direction * 2.8 - up * 0.38, up)
	var target := GameSession.camera_fov + (9.0 * smoothstep(0.0, 220.0, speed) if GameSession.speed_fov_enabled else 0.0)
	fov = target if cut else lerpf(fov, target, 1.0 - exp(-5.0 * delta))
