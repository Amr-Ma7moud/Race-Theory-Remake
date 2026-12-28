extends Node
## Coordinates solo play and internal grid races, route validation,
## lap tracking, recovery poses, restart, and HUD/feedback notifications.

enum State { READY, DRIVING, PAUSED, RESULTS }

const Pace = preload("res://scripts/racing/race_pace.gd")
var countdown := 0.0

const Field = preload("res://scripts/racing/race_field.gd")
var field: Field

const CircuitRoute = preload("res://scripts/racing/circuit_route.gd")
const LapTracker = preload("res://scripts/racing/lap_tracker.gd")

signal state_changed(new_state: State)

var mode: GameSession.Mode = GameSession.Mode.FREE_DRIVE
var circuit_key := ""
var vehicle_id := 0
var route: RefCounted
var tracker: RefCounted
var state: State = State.READY
var timing_disabled_reason := ""
var grid_spawn := Transform3D.IDENTITY

var _car
var _camera
var _feedback
var _hud
var _submenu
var _track: Node3D
var _state_before_pause: State = State.READY


func setup(p_mode: GameSession.Mode, p_circuit_key: String, p_vehicle_id: int,
		p_track: Node3D, p_car, p_camera, p_feedback, p_hud, p_submenu) -> void:
	mode = p_mode
	circuit_key = p_circuit_key
	vehicle_id = p_vehicle_id
	_track = p_track
	_car = p_car
	_camera = p_camera
	_feedback = p_feedback
	_hud = p_hud
	_submenu = p_submenu
	grid_spawn = p_car.spawn
	timing_disabled_reason = ""

	route = CircuitRoute.from_world(p_track, circuit_key)
	_car.recovery_target = Callable(self, "get_recovery_transform")

	if mode == GameSession.Mode.QUICK_RACE:
		var opponents := []
		var ids := Field.opponent_ids(vehicle_id, clampi(GameSession.race_opponents, 1, 4), GameSession.race_difficulty, circuit_key)
		for i in ids.size():
			var use_line := GameSession.race_driver == "Racing Line" or (GameSession.race_driver == "Mixed" and i % 2 == 1)
			var strategy := Field.RacingLine if use_line else Field.Waypoint
			if GameSession.race_driver == "RL":
				strategy = Field.RL
			opponents.append({"slot": i + 2, "vehicle_id": ids[i], "driver": strategy,
				"difficulty": GameSession.race_difficulty})
		if prepare_race(clampi(GameSession.race_laps, 1, 5), opponents):
			countdown = 3.0
			return
		mode = GameSession.Mode.FREE_DRIVE
		_hud.notify_racer("GRID UNAVAILABLE · FREE DRIVE", _hud.RED, 4.0)

	if mode == GameSession.Mode.TIME_TRIAL:
		if route.is_valid:
			tracker = LapTracker.new(route)
			var record := GameSession.get_best_record(circuit_key, vehicle_id)
			if not record.is_empty():
				tracker.set_personal_best(float(record["time"]), record.get("sectors", PackedFloat32Array()))
			tracker.lap_started.connect(_on_lap_started)
			tracker.lap_completed.connect(_on_lap_completed)
			tracker.sector_completed.connect(_on_sector_completed)
			tracker.attempt_invalidated.connect(_on_attempt_invalidated)
			tracker.wrong_way_changed.connect(_on_wrong_way_changed)
			_car.recovered.connect(_on_car_recovered)
			_set_state(State.READY)
			_sync_hud_lap()
			_hud.notify_racer("TIME TRIAL · CROSS LINE", _hud.AMBER, 2.8)
		else:
			timing_disabled_reason = route.error
			mode = GameSession.Mode.FREE_DRIVE
			tracker = null
			_set_state(State.DRIVING)
			_hud.set_lap(0, 0, -1.0)
			_hud.set_lap_status("")
			push_warning("Time Trial disabled on %s: %s" % [circuit_key, route.error])
			_hud.notify_racer("TIMING DISABLED: " + route.error, _hud.RED, 4.0)
	else:
		tracker = null
		_set_state(State.DRIVING)
		_hud.set_lap(0, 0, -1.0)
		_hud.set_lap_status("")


func prepare_race(laps: int, opponents: Array) -> bool:
	if field or tracker or state == State.PAUSED:
		return false
	var grid := Field.new()
	var position := Pace.grid_position(GameSession.race_difficulty, opponents.size()) if mode == GameSession.Mode.QUICK_RACE else 1
	if not grid.setup(_track, route, _car, laps, opponents, position):
		return false
	grid_spawn = _car.spawn
	field = grid
	_set_state(State.READY)
	_sync_field()
	return true


# Advance before reading controls so every driver starts on the same tick.
func tick_countdown(delta: float) -> void:
	if mode != GameSession.Mode.QUICK_RACE or state != State.READY:
		return
	countdown = maxf(0.0, countdown - delta)
	if countdown < 0.00001:
		countdown = 0.0
		release_grid()


func release_grid() -> void:
	if field and state == State.READY:
		field.released = true
		_set_state(State.DRIVING)


func player_can_drive() -> bool:
	return not field or (state == State.DRIVING and field.racers[0].finish < 0)


func _sync_field() -> void:
	var player := field.racers[0]
	_hud.set_standings(field.standings.find(player) + 1, field.racers.size())
	_hud.set_lap(clampi(player.tracker.lap_number, 1, field.laps), field.laps,
		player.finish if player.finish >= 0 else field.elapsed, player.tracker.best_time)


func cleanup() -> void:
	if field:
		field.cleanup()
		field = null
	if is_instance_valid(_car) and _car.recovery_target.is_valid() and _car.recovery_target.get_object() == self:
		_car.recovery_target = Callable()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		if state != State.PAUSED:
			_state_before_pause = state
			_set_state(State.PAUSED)
	elif what == NOTIFICATION_UNPAUSED:
		if state == State.PAUSED:
			_set_state(_state_before_pause)


func _set_state(next: State) -> void:
	if state == next:
		return
	state = next
	state_changed.emit(state)


func step(delta: float) -> void:
	if field:
		if state == State.DRIVING:
			field.step(delta)
			if mode == GameSession.Mode.QUICK_RACE and field.racers[0].finish >= 0:
				field.finalize_results()
				_set_state(State.RESULTS)
			_sync_field()
		return
	if state == State.PAUSED or not tracker or not is_instance_valid(_car):
		return
	tracker.step(_car.global_position, -_car.global_basis.z, _car.velocity, delta)
	_sync_hud_lap()


func recover_car() -> void:
	if player_can_drive() and is_instance_valid(_car):
		_car.recover()


func get_recovery_transform() -> Transform3D:
	if not tracker or tracker.state == LapTracker.State.WAITING or not route or not route.is_valid:
		return grid_spawn
	var station: int = tracker.get_recovery_station()
	var guard_gate: Dictionary = tracker.get_recovery_guard_gate()
	var space: PhysicsDirectSpaceState3D = _car.get_world_3d().direct_space_state if is_instance_valid(_car) else null
	var exclude: Array[RID] = []
	if is_instance_valid(_car):
		exclude.append(_car.get_rid())
	var n: int = route.size()

	# Try stations stepping slightly further back behind the gate until we find clear ground.
	for back_steps in [0, 2, 4, 8]:
		var idx := posmod(station - back_steps, n)
		var base_pos: Vector3 = route.points[idx]
		var fwd: Vector3 = route.forwards[idx]
		var right: Vector3 = route.rights[idx]
		var up: Vector3 = route.ups[idx]
		for lat in [0.0, -2.0, 2.0]:
			var candidate: Vector3 = base_pos + right * float(lat)
			if not guard_gate.is_empty():
				var behind: float = (candidate - (guard_gate["position"] as Vector3)).dot(guard_gate["forward"] as Vector3)
				if behind >= -1.0:
					continue
			if space == null:
				return Transform3D(Basis.looking_at(fwd.slide(up).normalized(), up), candidate + up * 0.05)
			var ray := PhysicsRayQueryParameters3D.create(candidate + up * 2.5, candidate - up * 2.5, 1, exclude)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or (hit.normal as Vector3).y < 0.65:
				continue
			var ground_pos: Vector3 = hit.position
			var ground_up: Vector3 = (hit.normal as Vector3).normalized()
			var aligned_fwd: Vector3 = fwd.slide(ground_up)
			if aligned_fwd.length_squared() < 0.01:
				aligned_fwd = fwd
			var pose := Transform3D(Basis.looking_at(aligned_fwd.normalized(), ground_up), ground_pos + ground_up * 0.05)
			if _is_pose_clear(space, pose, exclude):
				return pose
	return route.get_station_transform(station, 0.05)


func _is_pose_clear(space: PhysicsDirectSpaceState3D, pose: Transform3D, exclude: Array[RID]) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = 0.75
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, pose.origin + pose.basis.y * 1.05)
	query.exclude = exclude
	query.collision_mask = 1
	return space.intersect_shape(query, 1).is_empty()


func restart() -> void:
	if is_instance_valid(_submenu) and _submenu.visible:
		_submenu.close_menu()
	elif get_tree().paused:
		get_tree().paused = false
	if is_instance_valid(_car):
		_car.reset_to_transform(grid_spawn)
	if is_instance_valid(_feedback):
		_feedback.clear()
	if is_instance_valid(_camera):
		_camera.snap()
	if field:
		field.reset()
		countdown = 3.0 if mode == GameSession.Mode.QUICK_RACE else 0.0
		_hud.set_lap_status("")
		_hud.clear_notice()
		_set_state(State.READY)
		_sync_field()
	elif tracker:
		tracker.reset_attempt()
		_set_state(State.READY)
		_sync_hud_lap()
		_hud.clear_notice()
		_hud.notify_racer("TIME TRIAL · CROSS LINE", _hud.AMBER, 2.4)
	else:
		_set_state(State.DRIVING)
		_hud.set_lap(0, 0, -1.0)
		_hud.set_lap_status("")
		_hud.clear_notice()


func _sync_hud_lap() -> void:
	if not tracker or not is_instance_valid(_hud):
		return
	match tracker.state:
		LapTracker.State.WAITING:
			_hud.set_lap(0, 0, -1.0, tracker.best_time, null, PackedFloat32Array())
			_hud.set_lap_status("READY", _hud.AMBER)
		LapTracker.State.RUNNING:
			_hud.set_lap(tracker.lap_number, 0, tracker.get_current_elapsed(),
				tracker.best_time, tracker.last_delta, tracker.sector_deltas)
			_hud.set_lap_status("")
		LapTracker.State.INVALID:
			_hud.set_lap(tracker.lap_number, 0, tracker.get_current_elapsed(),
				tracker.best_time, null, PackedFloat32Array())
			_hud.set_lap_status("INVALID", _hud.RED)


func _on_car_recovered() -> void:
	if tracker:
		tracker.on_recovered()
		_sync_hud_lap()
		if tracker.state == LapTracker.State.RUNNING:
			_hud.notify_racer("RECOVERED  +%.1f s" % LapTracker.RECOVERY_PENALTY, _hud.AMBER, 2.0)


func _on_lap_started(lap_num: int) -> void:
	_set_state(State.DRIVING)
	if lap_num == 1:
		_hud.notify_racer("LAP 01 STARTED", _hud.GREEN, 1.5)


func _on_sector_completed(sector_idx: int, sector_time: float, delta: Variant) -> void:
	if delta == null:
		_hud.notify_racer("S%d  %s" % [sector_idx + 1, _hud.format_time(sector_time)], _hud.AMBER, 1.4)
	else:
		var color: Color = _hud.GREEN if float(delta) <= 0.0 else _hud.RED
		_hud.notify_racer("S%d  %+.3f" % [sector_idx + 1, float(delta)], color, 1.5)


func _on_lap_completed(lap_num: int, lap_time: float, improved: bool,
		_previous_best: float, sector_times: PackedFloat32Array) -> void:
	if mode != GameSession.Mode.TIME_TRIAL or not tracker or not tracker.lap_valid:
		return
	GameSession.record_lap(circuit_key, vehicle_id, lap_time, sector_times)
	get_node("/root/ProfileStore").changed()
	if improved:
		_hud.notify_racer("NEW BEST · %s" % _hud.format_time(lap_time), _hud.GREEN, 3.0)
	else:
		_hud.notify_racer("LAP %02d · %s" % [lap_num, _hud.format_time(lap_time)], _hud.AMBER, 2.5)


func _on_attempt_invalidated(reason: String) -> void:
	_hud.notify_racer("INVALID · " + reason, _hud.RED, 2.6)


func _on_wrong_way_changed(active: bool) -> void:
	if active:
		_hud.notify_racer("WRONG WAY", _hud.RED, 3.0)
	else:
		_hud.clear_notice("WRONG WAY")
