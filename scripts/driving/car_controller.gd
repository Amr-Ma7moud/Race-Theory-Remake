extends CharacterBody3D
## Race-only body. Drivers supply one command per fixed physics tick.

signal shifted(previous: int, current: int)
signal impacted(normal_speed: float)
signal recovered

const Vehicle = preload("res://scripts/vehicles/vehicle.gd")
const HUNDRED := 100.0 / 3.6
const TRAVEL := 0.13

@export var idle_rpm := 900
@export var redline := 7800

var model: Vehicle
var stats: VehicleStats
var spawn: Transform3D
var recovery_target: Callable
var throttle := 0.0
var brake := 0.0
var steering := 0.0
var handbrake := 0.0
var speed_kmh := 0.0
var gear := 0
var rpm := 0
var slip := 0.0
var contacts := 0
# Rear wheel ray hits retain the surface and exact world position for feedback.
var rear_hits: Array[Dictionary] = [{}, {}]
var impact_point := Vector3.ZERO
var impact_surface := &""
var _feet: Array[Vector3] = []
var _compression := PackedFloat32Array([0, 0, 0, 0])
var _reverse := false
var _brake_held := false
var _impact_delay := 0.0


func mount(vehicle: Vehicle) -> bool:
	if not vehicle or vehicle.wheels.size() != 4 or not vehicle.definition.stats:
		return false
	var shape := vehicle.create_body_hull()
	if not shape:
		push_warning("Using box for #%03d" % vehicle.definition.catalog_id)
		shape = vehicle.create_body_proxy()
	if not shape:
		return false
	model = vehicle
	stats = vehicle.definition.stats
	spawn = global_transform
	shape.name = "BodyCollision"
	add_child(shape)
	add_child(vehicle)
	for wheel in model.wheels:
		_feet.append(wheel.position - Vector3.UP * wheel.radius_m)
	rpm = idle_rpm
	return true


func clear_inputs() -> void:
	throttle = 0
	brake = 0
	steering = 0
	handbrake = 0
	_reverse = false
	_brake_held = false


func recover() -> void:
	var target := spawn
	if recovery_target.is_valid():
		target = recovery_target.call()
	_reset_body(target)
	recovered.emit()


func reset_to_transform(target: Transform3D) -> void:
	_reset_body(target)


func _reset_body(target: Transform3D) -> void:
	global_transform = target
	velocity = Vector3.ZERO
	clear_inputs()
	gear = 0
	rpm = idle_rpm
	speed_kmh = 0
	impact_surface = &""
	impact_point = Vector3.ZERO
	rear_hits = [{}, {}]
	contacts = 0
	slip = 0
	_impact_delay = 0
	_compression.fill(0)
	for wheel in model.wheels:
		wheel.reset()
	model.pose_steering(0)
	reset_physics_interpolation()


func drive(delta: float, turn: float, gas: float, pedal: float, hand: bool) -> void:
	if global_position.y < spawn.origin.y - 250:
		recover()
		return
	var forward := -global_basis.z
	var speed := velocity.dot(forward)
	if pedal > 0 and not _brake_held and absf(speed) < 0.1 and gas == 0:
		_reverse = true
	_brake_held = pedal > 0
	if not _brake_held or gas > 0:
		_reverse = false
	throttle = move_toward(throttle, clampf(gas, 0, 1) if pedal == 0 else 0.0, delta * 10)
	brake = clampf(pedal, 0, 1) if not _reverse else 0.0
	steering = move_toward(steering, clampf(turn, -1, 1), delta * (9 if turn == 0 else 6))
	handbrake = move_toward(handbrake, float(hand), delta * (6 if hand else 2.6))
	var angle := -steering * 0.55 / (1.0 + absf(speed) * 0.035)
	if _sample_ground(delta):
		_drive_grounded(delta, speed, angle, pedal)
	else:
		velocity.y -= 18.0 * delta
	var before := global_position
	_slide(delta)
	var distance := (global_position - before).dot(-global_basis.z)
	speed_kmh = velocity.dot(-global_basis.z) * 3.6
	slip = velocity.dot(global_basis.x)
	_transmission()
	for i in 4:
		model.wheels[i].pose(angle, distance, _compression[i])
	model.pose_steering(angle)


func _drive_grounded(delta: float, speed: float, angle: float, pedal: float) -> void:
	# Preserve planar momentum through a slide. Reusing only forward speed
	# would discard the lateral component a second time every tick.
	speed = signf(speed) * velocity.slide(global_basis.y).length()
	var top := stats.top_speed_kmh / 3.6
	var decel := HUNDRED * HUNDRED / (2.0 * stats.stopping_metres)
	if brake > 0 or (speed < 0 and throttle > 0):
		speed = move_toward(speed, 0, decel * maxf(brake, throttle) * delta)
	elif _reverse:
		speed = move_toward(speed, -9, 6 * pedal * delta)
	elif throttle > 0:
		# Rated sprint already includes mass and drivetrain. Taper power above 100.
		var fraction := clampf((speed - HUNDRED) / maxf(1, top - HUNDRED), 0, 1)
		var taper := lerpf(1.8, 0.65, clampf(float(stats.power_hp) / stats.mass_kg, 0, 1))
		var accel := HUNDRED / stats.sprint_seconds / (1 + taper * fraction)
		speed = move_toward(speed, top, accel * throttle * delta)
	else:
		speed = move_toward(speed, 0, (1.4 + absf(speed) * 0.022) * delta)
	speed = move_toward(speed, 0, 5 * handbrake * delta)

	var handling := 0.72 + stats.handling * 0.003
	var yaw := angle * clampf(speed / 5, -1, 1) * 3.6 * handling
	var rear_grip := 0.85 if stats.drive == "RWD" else (1.15 if stats.drive == "AWD" else 1.0)
	global_basis = global_basis.rotated(global_basis.y, yaw * (1 + 0.55 * handbrake) * delta)
	var grip := lerpf(13.0, 1.65 * rear_grip, handbrake)
	var lateral := velocity.dot(global_basis.x) * exp(-grip * delta)
	# Limit slip energy when the driver straightens up.
	lateral = clampf(lateral, -absf(speed) * 0.7, absf(speed) * 0.7)
	var longitudinal := signf(speed) * sqrt(maxf(0, speed * speed - lateral * lateral))
	velocity = -global_basis.z * longitudinal + global_basis.x * lateral


func _sample_ground(delta: float) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.exclude = [get_rid()]
	var normal := Vector3.ZERO
	var height := 0.0
	contacts = 0
	for i in 4:
		var foot := to_global(_feet[i])
		query.from = foot + Vector3.UP * 0.4
		query.to = foot - Vector3.UP * 0.35
		var hit := space.intersect_ray(query)
		if i >= 2:
			rear_hits[i - 2] = hit if hit and hit.normal.y >= 0.65 else {}
		_compression[i] = -TRAVEL
		if hit.is_empty() or hit.normal.y < 0.65:
			continue
		contacts += 1
		normal += hit.normal
		_compression[i] = hit.position.y - foot.y
		height += _compression[i]
	if contacts < 2:
		return false
	height /= contacts
	if absf(height) > 0.0005:
		move_and_collide(Vector3.UP * clampf(height, -0.17, 0.17))
	var up := global_basis.y.slerp(normal.normalized(), minf(delta * 24, 1)).normalized()
	global_basis = Basis.looking_at((-global_basis.z).slide(up), up)
	for i in 4:
		_compression[i] = clampf(_compression[i] - height, -TRAVEL, TRAVEL)
	return true


func _slide(delta: float) -> void:
	_impact_delay -= delta
	var motion := velocity * delta
	for i in 4:
		if motion.is_zero_approx():
			break
		var hit := move_and_collide(motion)
		if not hit:
			break
		var n := hit.get_normal()
		var strength := -velocity.dot(n)
		if strength > 2 and _impact_delay <= 0:
			impact_point = hit.get_position()
			var surface := hit.get_collider_shape() as Node
			impact_surface = surface.name if surface else &""
			impacted.emit(strength)
			_impact_delay = 0.2
		velocity = velocity.slide(n)
		motion = hit.get_remainder().slide(n)


func _transmission() -> void:
	var previous := gear
	var ratio := absf(speed_kmh) / stats.top_speed_kmh * stats.gears
	if absf(speed_kmh) < 0.3:
		gear = 0
	elif speed_kmh < 0:
		gear = -1
	else:
		gear = maxi(1, gear)
		while gear < stats.gears and ratio >= gear:
			gear += 1
		while gear > 1 and ratio < gear - 1.15:
			gear -= 1
	var revs := absf(speed_kmh) / 33 if gear < 0 else ratio / maxi(gear, 1)
	rpm = roundi(lerpf(idle_rpm, redline, clampf(revs, 0, 1)))
	if gear != previous:
		shifted.emit(previous, gear)
