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
var impact_normal := Vector3.ZERO
var scrape_speed := 0.0
var scrape_point := Vector3.ZERO
var impact_point := Vector3.ZERO
var impact_surface := &""
var _feet: Array[Vector3] = []
var _compression := PackedFloat32Array([0, 0, 0, 0])
var _ground_query := PhysicsRayQueryParameters3D.new()
var _reverse := false
var _brake_held := false
var _impact_delay := 0.0
var _last_hit := 0.0
var _collision_yaw := 0.0
var _settle := 0.0
var race_wall_drag := false
var _wall_contact := 0.0
var _wall_recovery := 0.0
var _drift := 0.0
var _slide_window := 0.0
var drift_amount: float:
	get:
		return _drift


func mount(vehicle: Vehicle) -> bool:
	if not vehicle or vehicle.wheels.size() != 4 or not vehicle.definition.stats:
		return false
	# A fitted box keeps continuous sweeps against triangulated rails cheap.
	# The detailed convex hull can stall for multiple frames on a single scrape.
	var shape := vehicle.create_body_proxy()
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
	_ground_query.exclude = [get_rid()]
	rpm = idle_rpm
	return true


func clear_inputs() -> void:
	throttle = 0
	brake = 0
	steering = 0
	handbrake = 0
	_drift = 0
	_slide_window = 0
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
	_last_hit = 0
	_collision_yaw = 0
	_settle = 0
	_wall_contact = 0.0
	_wall_recovery = 0.0
	impact_normal = Vector3.ZERO
	scrape_speed = 0
	scrape_point = Vector3.ZERO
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
	var sens := clampf(GameSession.steering_sensitivity, 0.5, 1.6)
	# During a slide, let the opposite key catch the rear without waiting
	# for the full lock-to-lock keyboard ramp.
	var steer_rate := 9.0 if turn == 0 else 6.0 * sens
	var countersteer := turn * slip > 0.0
	if countersteer:
		steer_rate *= 1.0 + 0.75 * _drift
	steering = move_toward(steering, clampf(turn, -1, 1), delta * steer_rate)
	# Even a short tap locks the rear. Allow steering just after the tap
	# without continuing to brake for the whole drift.
	handbrake = 1.0 if hand else move_toward(handbrake, 0.0, delta * 6.0)
	_slide_window = 0.24 if hand and speed > 4.0 else maxf(0.0, _slide_window - delta)
	if countersteer and not hand:
		_slide_window = 0.0
	var angle := -steering * 0.55 / (1.0 + absf(speed) * 0.035)
	if _sample_ground(delta):
		_drive_grounded(delta, speed, angle, pedal, countersteer)
	else:
		velocity.y -= 18.0 * delta
	var before := global_position
	_slide(delta)
	var distance := (global_position - before).dot(-global_basis.z)
	speed_kmh = velocity.dot(-global_basis.z) * 3.6
	if _drift > 0 and speed_kmh > 0 and contacts >= 2:
		# Count sideways travel too, so the gauge doesn't fall as the rear swings out.
		speed_kmh = lerpf(speed_kmh, velocity.slide(global_basis.y).length() * 3.6, _drift)
	slip = velocity.dot(global_basis.x)
	_transmission()
	for i in 4:
		model.wheels[i].pose(angle, distance, _compression[i])
	model.pose_steering(angle)


func _drive_grounded(delta: float, speed: float, angle: float, pedal: float, countersteer: bool) -> void:
	# Preserve planar momentum through a slide. Reusing only forward speed
	# would discard the lateral component a second time every tick.
	# Immediately after a hit, don't turn sideways momentum back into drive.
	# Let the tires catch it before resuming the arcade drift model.
	_settle = maxf(0, _settle - delta)
	if _settle <= 0:
		speed = signf(speed) * velocity.slide(global_basis.y).length()
	elif speed < 0 and not _reverse:
		speed *= exp(-10.0 * delta)
	var incoming := velocity.dot(-global_basis.z)
	var top := stats.top_speed_kmh / 3.6
	var decel := HUNDRED * HUNDRED / (2.0 * stats.stopping_metres)
	if handbrake > 0 and brake == 0:
		# W must not drive through the handbrake, even on powerful cars.
		speed = move_toward(speed, 0, 8.0 * handbrake * delta)
	elif brake > 0 or (speed < 0 and throttle > 0):
		speed = move_toward(speed, 0, decel * maxf(brake, throttle) * delta)
	elif _reverse:
		speed = move_toward(speed, -9, 6 * pedal * delta)
	elif throttle > 0:
		# Rated sprint already includes mass and drivetrain. Taper power above 100.
		var fraction := clampf((speed - HUNDRED) / maxf(1, top - HUNDRED), 0, 1)
		var taper := lerpf(1.8, 0.65, clampf(float(stats.power_hp) / stats.mass_kg, 0, 1))
		var accel := HUNDRED / stats.sprint_seconds / (1 + taper * fraction)
		# Most of the available grip goes into cornering during a powerslide.
		accel = lerpf(accel, minf(accel, 2.2), _drift)
		# Heavy wall impacts briefly reduce traction while the car settles.
		if race_wall_drag and _wall_recovery > 0:
			accel *= lerpf(1.0, 0.20, smoothstep(0.0, 1.5, _wall_recovery))
		speed = move_toward(speed, top, accel * throttle * delta)
	else:
		speed = move_toward(speed, 0, (1.4 + absf(speed) * 0.022) * delta)

	var handling := 0.72 + stats.handling * 0.003
	var yaw := angle * clampf(speed / 5, -1, 1) * 3.6 * handling
	# Only a handbrake tap opens the slide window. Keep it alive under
	# power, with enough grace to feather a digital steering key.
	if _slide_window > 0 and _drift > 0.45 and speed > 7.0 and throttle > 0.45 and steering * slip < -0.5 and not countersteer:
		_slide_window = maxf(_slide_window, 0.16)
	var entry := 0.0
	if _slide_window > 0 and not countersteer:
		entry = smoothstep(3.5, 10.0, speed) * smoothstep(0.03, 0.35, absf(steering))
	var release := 7.5 if countersteer else 2.8
	_drift = move_toward(_drift, entry, delta * (9.0 if entry > _drift else release))
	var rear_grip := 0.85 if stats.drive == "RWD" else (1.15 if stats.drive == "AWD" else 1.0)
	# Kick the tail out on entry, then ease off yaw as the tires approach
	# the sustained angle. Steering still controls the radius of the turn.
	var sideways := absf(slip) / maxf(1.0, absf(speed))
	var catch := smoothstep(0.30, 0.61, sideways)
	var yaw_boost := 0.0 if countersteer else lerpf(0.90 / rear_grip, -0.15, catch) * _drift
	global_basis = global_basis.rotated(global_basis.y, (yaw * (1.0 + yaw_boost) + _collision_yaw) * delta)
	_collision_yaw *= exp(-8.0 * delta)
	if _settle > 0:
		var side := velocity.dot(global_basis.x) * exp(-5.0 * delta)
		var forward := velocity.dot(-global_basis.z)
		var drive_change := speed - incoming
		velocity = -global_basis.z * (forward + drive_change) + global_basis.x * side
		return
	var grip := lerpf(13.0, (1.1 + 0.9 * catch) * rear_grip, _drift * (2.0 - _drift))
	var lateral := velocity.dot(global_basis.x) * exp(-grip * delta)
	# Limit slip energy when the driver straightens up.
	lateral = clampf(lateral, -absf(speed) * 0.7, absf(speed) * 0.7)
	var longitudinal := signf(speed) * sqrt(maxf(0, speed * speed - lateral * lateral))
	velocity = -global_basis.z * longitudinal + global_basis.x * lateral


func _sample_ground(delta: float) -> bool:
	var space := get_world_3d().direct_space_state
	var normal := Vector3.ZERO
	var height := 0.0
	contacts = 0
	for i in 4:
		var foot := to_global(_feet[i])
		_ground_query.from = foot + Vector3.UP * 0.4
		_ground_query.to = foot - Vector3.UP * 0.35
		var hit := space.intersect_ray(_ground_query)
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
	_impact_delay = maxf(0, _impact_delay - delta)
	scrape_speed = 0.0
	var remaining := delta
	var blocked := Vector3.ZERO
	var wall_speed := -1.0
	for i in 4:
		var motion := velocity * remaining
		# A rival may move later this tick. Sweep along its side in the meantime.
		if motion.dot(blocked) < 0:
			motion = motion.slide(blocked)
		if motion.is_zero_approx():
			break
		var hit := move_and_collide(motion)
		if not hit:
			break
		remaining *= clampf(hit.get_remainder().length() / motion.length(), 0, 1)
		var normal := hit.get_normal()
		if absf(normal.y) >= 0.65:
			# A road seam or landing is not a barrier hit.
			velocity = velocity.slide(normal)
			continue
		# Resolve steep faces in the road plane so rail bevels cannot launch the car.
		if contacts >= 2:
			normal = normal.slide(global_basis.y).normalized()
		var other := hit.get_collider()
		if other is CharacterBody3D and other.get_script() == get_script():
			_resolve_car(other, normal, hit.get_position())
			blocked = normal
			continue
		var closing := -velocity.dot(normal)
		if closing <= 0:
			break
		var shape := hit.get_collider_shape() as Node
		var surface := shape.name if shape else &""
		wall_speed = maxf(wall_speed, closing)
		_resolve_wall(normal, closing, hit.get_position(), surface)
	if race_wall_drag:
		_apply_wall_drag(wall_speed, delta)


# Use the strongest hit per physics tick. Multiple sweeps at a rail seam
# must not multiply the loss. A brief brush below 2 m/s is free of extra drag.
func _apply_wall_drag(closing: float, delta: float) -> void:
	_wall_recovery = maxf(0.0, _wall_recovery - delta)
	if closing < 0.0:
		_wall_contact = maxf(0.0, _wall_contact - delta * 0.5)
		return
	_wall_contact = minf(0.25, _wall_contact + delta)
	# Give an isolated hit more leeway. Keep the full penalty for riding a rail.
	var sustained := smoothstep(0.05, 0.18, _wall_contact)
	var impact := lerpf(0.72, 0.80, sustained) * smoothstep(2.0, 10.5, closing)
	_wall_recovery = maxf(_wall_recovery, lerpf(1.7, 2.2, sustained) * smoothstep(4.0, 10.5, closing))
	var rubbing := 2.6 * sustained
	var excess := maxf(0.0, velocity.length() - 8.0)
	velocity = velocity.move_toward(Vector3.ZERO, excess * (1.0 - (1.0 - impact) * exp(-rubbing * delta)))


func _resolve_car(other, normal: Vector3, point: Vector3) -> void:
	# Inelastic normal impulse. Leave longitudinal travel intact in side rubs.
	# Never move the other body directly: its own sweep must test the rails.
	var closing := (other.velocity as Vector3).dot(normal) - velocity.dot(normal)
	if closing <= 0:
		return
	var share := stats.mass_kg / float(stats.mass_kg + other.stats.mass_kg)
	velocity += normal * closing * (1.0 - share)
	other.velocity -= normal * closing * share
	_record_impact(normal, closing, point, &"Vehicle")
	other._record_impact(-normal, closing, point, &"Vehicle")


func _resolve_wall(normal: Vector3, closing: float, point: Vector3, surface: StringName) -> void:
	var tangent := velocity.slide(normal)
	var rail := surface == &"Rails"
	# Friction is limited by the normal impulse. A grazing pass keeps most
	# of its speed while a square hit gives a short, bounded rebound.
	tangent = tangent.move_toward(Vector3.ZERO, closing * (0.14 if rail else 0.24))
	var rebound := minf(2.6, maxf(0, closing - 2.0) * (0.14 if rail else 0.09))
	velocity = tangent + normal * rebound
	if rail and tangent.length() > scrape_speed:
		scrape_speed = tangent.length()
		scrape_point = point
	_record_impact(normal, closing, point, surface)


func _record_impact(normal: Vector3, closing: float, point: Vector3, surface: StringName) -> void:
	if closing < 1.5:
		return
	_settle = 0.32
	_drift = 0.0
	_slide_window = 0.0
	# A front corner turns away from the wall, a rear corner turns inward.
	# Suppress spurious spin from arbitrary contact points on flat bumpers.
	var lever := clampf(to_local(point).z / maxf(1.0, model.body_bounds.size.z * 0.5), -1, 1)
	var torque := lever * normal.dot(global_basis.x) * closing
	_collision_yaw = clampf(_collision_yaw + torque * 0.13, -1.9, 1.9)
	if _impact_delay > 0 and closing < _last_hit * 1.8:
		return
	impact_normal = normal
	impact_point = point
	impact_surface = surface
	_last_hit = closing
	_impact_delay = 0.22
	impacted.emit(closing)


func _transmission() -> void:
	var previous := gear
	var ratio := absf(speed_kmh) / stats.top_speed_kmh * stats.gears
	if absf(speed_kmh) < 0.3 or (_settle > 0 and speed_kmh < 0 and not _reverse):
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
