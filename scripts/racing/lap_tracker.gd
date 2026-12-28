extends RefCounted
## Per-racer ordered gate tracker, sub-tick finish timing, shortcut/reverse
## validation, sector splits, and recovery station calculation.

enum State { WAITING, RUNNING, INVALID }

signal lap_started(lap_number: int)
signal lap_completed(lap_number: int, lap_time: float, improved: bool, previous_best: float, sector_times: PackedFloat32Array)
signal sector_completed(sector_index: int, sector_time: float, delta: Variant)
signal attempt_invalidated(reason: String)
signal wrong_way_changed(active: bool)

const BASE_GATE_SPACING := 200.0
const MIN_GATE_GAP := 35.0
const FINISH_CLEAR_MARGIN := 30.0
const BEND_ANGLE_THRESHOLD_DEG := 35.0
const BEND_WINDOW_M := 22.0
const BEND_OFFSET_M := 18.0
const GATE_EDGE_MARGIN := 2.0
const GATE_BELOW := 3.0
const GATE_ABOVE := 6.0
const FINISH_HYSTERESIS_M := 1.0
const WRONG_WAY_DELAY := 0.6
const WRONG_WAY_VEL_THRESHOLD := -4.0
const WRONG_WAY_FACE_DOT := -0.5
const WRONG_WAY_MIN_SPEED := 3.0
const WRONG_WAY_CLEAR_VEL := 1.5
const RECOVERY_BACK_M := 10.0
const RECOVERY_PENALTY := 1.50

var route: RefCounted
var gates: Array[Dictionary] = []
var sector_end_gates := PackedInt32Array([-1, -1])

var state: State = State.WAITING
var lap_number := 0
var lap_valid := false
var invalid_reason := ""
var next_gate := 0
var sim_time := 0.0
var lap_start_time := -1.0
var sector_times := PackedFloat32Array()
var sector_deltas := PackedFloat32Array()
var last_delta: Variant = null
var best_time := -1.0
var best_sectors := PackedFloat32Array()
var wrong_way := false

var _sector_start_time := -1.0
var _has_prev := false
var _prev_pos := Vector3.ZERO
var _prev_time := 0.0
var _left_finish_fwd := false
var _left_finish_back := false
var _wrong_way_time := 0.0
var _last_station := -1


func _init(p_route: RefCounted) -> void:
	route = p_route
	if route and route.is_valid:
		_build_gates()


func set_personal_best(time_s: float, sectors := PackedFloat32Array()) -> void:
	best_time = time_s if is_finite(time_s) and time_s > 0.0 else -1.0
	best_sectors = sectors.duplicate() if sectors.size() == 3 and best_time > 0.0 else PackedFloat32Array()


func reset_attempt() -> void:
	state = State.WAITING
	lap_number = 0
	lap_valid = false
	invalid_reason = ""
	next_gate = 0
	sim_time = 0.0
	lap_start_time = -1.0
	_sector_start_time = -1.0
	sector_times = PackedFloat32Array()
	sector_deltas = PackedFloat32Array()
	last_delta = null
	_has_prev = false
	_prev_pos = Vector3.ZERO
	_prev_time = 0.0
	_left_finish_fwd = false
	_left_finish_back = false
	_wrong_way_time = 0.0
	_last_station = -1
	if wrong_way:
		wrong_way = false
		wrong_way_changed.emit(false)


func on_recovered() -> void:
	_has_prev = false
	_last_station = -1
	_wrong_way_time = 0.0
	if wrong_way:
		wrong_way = false
		wrong_way_changed.emit(false)
	if state == State.RUNNING:
		# Advance the same clock used by the HUD, sector splits and records.
		sim_time += RECOVERY_PENALTY


func get_current_elapsed() -> float:
	if state == State.WAITING or lap_start_time < 0.0:
		return -1.0
	return maxf(0.0, sim_time - lap_start_time)


func get_recovery_station() -> int:
	if not route or not route.is_valid or gates.is_empty():
		return 0
	if state == State.WAITING:
		return 0
	# Strictly anchor recovery behind the next required gate; never jump forward.
	var target_dist: float = route.total_length
	if next_gate > 0 and next_gate < gates.size():
		target_dist = float(gates[next_gate]["distance"])
	# Recover near the driver, not up to a full checkpoint ahead. A station
	# outside the current interval can belong to another branch of a bend.
	var cleared: float = gates[next_gate - 1]["distance"]
	var progress := cleared
	if _last_station >= 0:
		var nearest: float = route.distance_at_station(_last_station)
		if nearest >= cleared and nearest <= target_dist:
			progress = nearest
	var safe_dist := maxf(cleared, progress - RECOVERY_BACK_M)
	return route.station_at_distance(safe_dist)


func get_recovery_guard_gate() -> Dictionary:
	if gates.is_empty():
		return {}
	if next_gate >= 0 and next_gate < gates.size():
		return gates[next_gate]
	return gates[0]


func step(pos: Vector3, forward: Vector3, velocity: Vector3, dt: float) -> void:
	if not route or not route.is_valid or gates.is_empty() or dt <= 0.0:
		return
	var t_start := sim_time
	var t_end := sim_time + dt
	sim_time = t_end

	if not _has_prev:
		_has_prev = true
		_prev_pos = pos
		_prev_time = t_end
		_update_finish_band(pos)
		_last_station = route.find_nearest_station(pos)
		return

	var a := _prev_pos
	var b := pos
	_prev_pos = b
	_prev_time = t_end

	_process_gates(a, b, t_start, dt)
	_update_finish_band(b)
	_update_wrong_way(b, forward, velocity, dt)


func _update_finish_band(pos: Vector3) -> void:
	var finish := gates[0]
	var signed_d := (pos - (finish["position"] as Vector3)).dot(finish["forward"] as Vector3)
	if signed_d >= FINISH_HYSTERESIS_M:
		_left_finish_fwd = true
	elif signed_d <= -FINISH_HYSTERESIS_M:
		_left_finish_back = true


func _process_gates(a: Vector3, b: Vector3, t_start: float, dt: float) -> void:
	if a.is_equal_approx(b):
		return
	var finish := gates[0]

	if state == State.WAITING:
		var u_start := _segment_cross_gate(a, b, finish, true)
		if u_start >= 0.0:
			_begin_lap(t_start + u_start * dt, true)
			# Handle ultra-fast synthetic step that also clears gate 1+ in the same tick.
			_advance_sequential_gates(a, b, t_start, dt, u_start)
		return

	if state == State.INVALID:
		# Wait until the car has actually moved away from the line before accepting a restart.
		var u_restart := _segment_cross_gate(a, b, finish, true)
		if u_restart >= 0.0 and (_left_finish_back or _left_finish_fwd):
			_begin_lap(t_start + u_restart * dt, false)
			_advance_sequential_gates(a, b, t_start, dt, u_restart)
		return

	# State.RUNNING
	var u_min := 0.0
	var finish_bwd := _segment_cross_gate(a, b, finish, false)
	if finish_bwd >= 0.0 and next_gate <= 1 and _left_finish_fwd:
		# Reversed across finish line right after starting (beyond oscillation margin).
		_left_finish_fwd = false
		_left_finish_back = true
		_invalidate("Reverse crossing")
		return

	u_min = _advance_sequential_gates(a, b, t_start, dt, u_min)
	if state != State.RUNNING:
		return

	# Completed all ordered gates: check for valid finish crossing.
	if next_gate >= gates.size():
		var u_fin := _segment_cross_gate(a, b, finish, true)
		if u_fin >= 0.0 and u_fin >= u_min:
			_complete_lap(t_start + u_fin * dt)
		return

	# Shortcut / skipped-gate detection: forward crossing of any later gate.
	for k in range(next_gate + 1, gates.size()):
		var u_skip := _segment_cross_gate(a, b, gates[k], true)
		if u_skip >= 0.0 and u_skip >= u_min:
			_invalidate("Missed checkpoint")
			return

	# Re-crossing finish line forward after leaving it without clearing all gates.
	if next_gate > 1 or _left_finish_fwd:
		var u_early_fin := _segment_cross_gate(a, b, finish, true)
		if u_early_fin >= 0.0 and u_early_fin >= u_min:
			if next_gate == 1 and not _left_finish_back:
				return # Still near start line, ignore micro-oscillation.
			_invalidate("Missed checkpoint")
			return


func _advance_sequential_gates(a: Vector3, b: Vector3, t_start: float, dt: float, u_min: float) -> float:
	var cursor := u_min
	while next_gate > 0 and next_gate < gates.size():
		var u := _segment_cross_gate(a, b, gates[next_gate], true)
		if u < 0.0 or u < cursor:
			break
		cursor = u
		var cross_time := t_start + u * dt
		var cleared := next_gate
		next_gate += 1
		if cleared == sector_end_gates[0]:
			_record_sector(0, cross_time)
		elif cleared == sector_end_gates[1]:
			_record_sector(1, cross_time)
	return cursor


func _begin_lap(cross_time: float, first_start: bool) -> void:
	state = State.RUNNING
	lap_valid = true
	invalid_reason = ""
	lap_number = 1 if first_start else (lap_number + 1 if lap_number > 0 else 1)
	lap_start_time = cross_time
	_sector_start_time = cross_time
	next_gate = 1
	sector_times = PackedFloat32Array()
	sector_deltas = PackedFloat32Array()
	last_delta = null
	_left_finish_fwd = false
	_left_finish_back = false
	lap_started.emit(lap_number)


func _record_sector(sector_idx: int, cross_time: float) -> void:
	var split := maxf(0.0, cross_time - _sector_start_time)
	var cum := maxf(0.0, cross_time - lap_start_time)
	_sector_start_time = cross_time
	sector_times.append(split)
	var delta: Variant = null
	if best_sectors.size() == 3:
		delta = split - best_sectors[sector_idx]
		sector_deltas.append(float(delta))
		var best_cum := 0.0
		for i in sector_idx + 1:
			best_cum += best_sectors[i]
		last_delta = cum - best_cum
	sector_completed.emit(sector_idx, split, delta)


func _complete_lap(cross_time: float) -> void:
	var lap_time := maxf(0.0, cross_time - lap_start_time)
	var s3_time := maxf(0.0, cross_time - _sector_start_time)
	sector_times.append(s3_time)
	var finished_sectors := sector_times.duplicate()
	var prev_best := best_time
	var improved := false
	if lap_valid and (best_time < 0.0 or lap_time < best_time):
		improved = true
		best_time = lap_time
		best_sectors = finished_sectors.duplicate()
	if prev_best >= 0.0:
		last_delta = lap_time - prev_best
	else:
		last_delta = null
	lap_completed.emit(lap_number, lap_time, improved, prev_best, finished_sectors)

	# Immediately roll into the next flying lap at the interpolated crossing time.
	lap_number += 1
	lap_start_time = cross_time
	_sector_start_time = cross_time
	next_gate = 1
	lap_valid = true
	invalid_reason = ""
	sector_times = PackedFloat32Array()
	sector_deltas = PackedFloat32Array()
	_left_finish_fwd = false
	_left_finish_back = false
	lap_started.emit(lap_number)


func _invalidate(reason: String) -> void:
	lap_valid = false
	invalid_reason = reason
	state = State.INVALID
	attempt_invalidated.emit(reason)


func _update_wrong_way(pos: Vector3, forward: Vector3, velocity: Vector3, dt: float) -> void:
	var window := 20 if _last_station >= 0 else -1
	_last_station = route.find_nearest_station(pos, _last_station, window)
	if _last_station < 0:
		return
	var route_fwd: Vector3 = route.forwards[_last_station]
	var vel_dot := velocity.dot(route_fwd)
	var face_dot := forward.normalized().dot(route_fwd) if forward.length_squared() > 0.001 else 1.0
	var speed := velocity.length()
	var going_wrong := (vel_dot < WRONG_WAY_VEL_THRESHOLD) or (face_dot < WRONG_WAY_FACE_DOT and speed > WRONG_WAY_MIN_SPEED)
	var corrected := vel_dot > WRONG_WAY_CLEAR_VEL or (face_dot > 0.35 and vel_dot >= -0.25)

	if going_wrong:
		_wrong_way_time += dt
		if not wrong_way and _wrong_way_time >= WRONG_WAY_DELAY:
			wrong_way = true
			wrong_way_changed.emit(true)
	elif corrected:
		_wrong_way_time = 0.0
		if wrong_way:
			wrong_way = false
			wrong_way_changed.emit(false)


static func _segment_cross_gate(a: Vector3, b: Vector3, gate: Dictionary, forward_dir: bool) -> float:
	var origin: Vector3 = gate["position"]
	var normal: Vector3 = gate["forward"]
	var da := (a - origin).dot(normal)
	var db := (b - origin).dot(normal)
	if forward_dir:
		if not (da < 0.0 and db >= 0.0):
			return -1.0
	else:
		if not (da > 0.0 and db <= 0.0):
			return -1.0
	var denom := da - db
	if absf(denom) < 1e-6:
		return -1.0
	var u := clampf(da / denom, 0.0, 1.0)
	var hit := a.lerp(b, u)
	var offset := hit - origin
	var lat := offset.dot(gate["right"] as Vector3)
	if lat < -float(gate["left_width"]) or lat > float(gate["right_width"]):
		return -1.0
	var vert := offset.dot(gate["up"] as Vector3)
	if vert < -GATE_BELOW or vert > GATE_ABOVE:
		return -1.0
	return u


func _build_gates() -> void:
	gates.clear()
	var total: float = route.total_length
	var s1_dist := total / 3.0
	var s2_dist := total * 2.0 / 3.0

	var distances: Array[float] = [0.0, s1_dist, s2_dist]

	# Add base spacing gates.
	var base_count := maxi(6, roundi(total / BASE_GATE_SPACING))
	for i in range(1, base_count):
		_try_add_distance(distances, total * i / base_count, total, MIN_GATE_GAP)

	# Add gates before and after tight shortcut-prone bends.
	var n: int = route.size()
	var step_m := total / n
	var win_stations := maxi(2, roundi(BEND_WINDOW_M / maxf(step_m, 0.5)))
	var threshold := deg_to_rad(BEND_ANGLE_THRESHOLD_DEG)
	var in_bend := false
	for i in n:
		var a_idx := posmod(i - win_stations, n)
		var b_idx := (i + win_stations) % n
		var angle := (route.forwards[a_idx] as Vector3).angle_to(route.forwards[b_idx] as Vector3)
		if not in_bend and angle >= threshold:
			in_bend = true
			_try_add_distance(distances, route.distances[i] - BEND_OFFSET_M, total, 25.0)
		elif in_bend and angle < threshold * 0.65:
			in_bend = false
			_try_add_distance(distances, route.distances[i] + BEND_OFFSET_M, total, 25.0)

	distances.sort()
	sector_end_gates = PackedInt32Array([-1, -1])
	for idx in distances.size():
		var d := distances[idx]
		var sample: Dictionary = route.sample_at_distance(d)
		var is_finish := idx == 0
		var pos: Vector3 = route.finish_position if is_finish else sample["position"]
		var fwd: Vector3 = route.finish_forward if is_finish else sample["forward"]
		var up: Vector3 = sample["up"]
		var right: Vector3 = fwd.cross(up).normalized()
		gates.append({
			"index": idx,
			"station": int(sample["station"]),
			"distance": d,
			"position": pos,
			"forward": fwd,
			"right": right,
			"up": up,
			"left_width": float(sample["left_width"]) + GATE_EDGE_MARGIN,
			"right_width": float(sample["right_width"]) + GATE_EDGE_MARGIN,
			"is_finish": is_finish,
		})
		if is_equal_approx(d, s1_dist):
			sector_end_gates[0] = idx
		elif is_equal_approx(d, s2_dist):
			sector_end_gates[1] = idx


func _try_add_distance(list: Array[float], dist: float, total: float, min_gap: float) -> void:
	var wrapped := fposmod(dist, total)
	if wrapped < FINISH_CLEAR_MARGIN or total - wrapped < FINISH_CLEAR_MARGIN:
		return
	for existing in list:
		var delta := absf(wrapped - existing)
		delta = minf(delta, total - delta)
		if delta < min_gap:
			return
	list.append(wrapped)


# Grid races keep the clock and last cleared gate on recovery. Never sweep
# the teleport segment or apply the Time Trial recovery penalty.
func rebase_race(pos: Vector3) -> void:
	if state == State.INVALID:
		state = State.RUNNING
		lap_valid = true
		invalid_reason = ""
	_has_prev = true
	_prev_pos = pos
	_prev_time = sim_time
	_last_station = route.find_nearest_station(pos)
	_wrong_way_time = 0.0
	wrong_way = false
	_left_finish_back = false
	_left_finish_fwd = false
	_update_finish_band(pos)


func race_progress(pos: Vector3) -> float:
	if state == State.WAITING:
		return (pos - route.finish_position).dot(route.finish_forward)
	var low := float(gates[next_gate - 1].distance)
	var high := float(gates[next_gate].distance) if next_gate < gates.size() else float(route.total_length)
	var along: float = route.distance_at_station(_last_station)
	along += (pos - route.points[_last_station]).dot(route.forwards[_last_station])
	if low == 0 and along > route.total_length * 0.5:
		along -= route.total_length
	elif high == route.total_length and along < route.total_length * 0.5:
		along += route.total_length
	return clampf(along, low, high)
