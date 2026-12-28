extends RefCounted
## One headless training worker. The caller owns the circuit and its child cars.
const Route = preload("res://scripts/racing/circuit_route.gd")
const Tracker = preload("res://scripts/racing/lap_tracker.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const Waypoint = preload("res://scripts/racing/waypoint_driver.gd")
const DT := 1.0 / 60.0
const OBS_SIZE := 21
const HORIZONS := [0.0, 12.0, 35.0, 80.0]

var car: Controller
var rival: Controller
var route := Route.new()
var tracker: Tracker
var station := -1
var ticks := 0
var reason := "reset_required"
var impacts := 0
var _peer: Waypoint
var _recovered := false
var _best := 0.0
var _last_advance := 0
var _outside := 0
var _dirty := false
var _limit := 0
var _prev_position := Vector3.ZERO


func setup(world: Node3D, vehicle_id := 69, traffic := false) -> bool:
	if car or not route.build(world):
		return false
	for entry in Catalog.discover():
		if entry.catalog_id != vehicle_id:
			continue
		car = _spawn(world, entry, 2 if traffic else 1)
		if not car:
			return false
		car.impacted.connect(_on_impact)
		car.recovered.connect(_on_recovery)
		if traffic:
			rival = _spawn(world, entry, 1)
			if not rival:
				return false
			_peer = Waypoint.new(route)
		return true
	return false


func _spawn(world: Node3D, entry, slot: int) -> Controller:
	var body := Controller.new()
	world.add_child(body)
	body.global_transform = world.get_node("Racing/Grid/Slot%02d" % slot).global_transform
	var model = Loader.create(entry)
	if body.mount(model):
		return body
	if model:
		model.free()
	body.free()
	return null


func _on_impact(_speed: float) -> void:
	impacts += 1


func _on_recovery() -> void:
	_recovered = true


func reset(episode_seed: int, max_steps := 36000) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = episode_seed
	var pose := car.spawn
	pose.origin += pose.basis.x * rng.randf_range(-0.35, 0.35)
	car.reset_to_transform(pose)
	if rival:
		rival.reset_to_transform(rival.spawn)
		_peer.reset()
	tracker = Tracker.new(route)
	tracker.rebase_race(car.global_position)
	station = route.find_nearest_station(car.global_position)
	_prev_position = car.global_position
	_limit = maxi(1, max_steps)
	_best = 0.0
	_last_advance = 0
	_outside = 0
	_dirty = false
	_recovered = false
	impacts = 0
	ticks = 0
	reason = ""
	return _result(0.0)


func step(action: Array) -> Dictionary:
	if not reason.is_empty():
		return _result(0.0)
	if action.size() != 4:
		return _fail("invalid_action")
	for value in action:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value):
			return _fail("invalid_action")
	var previous_hits := impacts
	car.drive(DT, clampf(action[0], -1.0, 1.0), clampf(action[1], 0.0, 1.0),
		clampf(action[2], 0.0, 1.0), action[3] >= 0.5)
	if rival:
		_peer.step(rival, DT)
	ticks += 1
	if _recovered or not car.global_transform.is_finite() or not car.velocity.is_finite():
		return _fail("lost_control")
	var travelled := _prev_position.distance_to(car.global_position)
	_prev_position = car.global_position
	if travelled > car.stats.top_speed_kmh / 3.6 * DT + 1.0:
		return _fail("discontinuity")
	station = route.find_nearest_station(car.global_position, station, 12)
	tracker.step(car.global_position, -car.global_basis.z, car.velocity, DT)
	if tracker.state == Tracker.State.INVALID:
		return _fail("invalid_gate")
	if tracker.wrong_way:
		return _fail("wrong_way")

	var off := absf(route.signed_lateral_offset(station, car.global_position)) > route.widths[station] * 0.5
	_outside = _outside + 1 if off else 0
	_dirty = _dirty or off or impacts > 0
	var reward := -0.001 - (impacts - previous_hits) * 2.0
	if off:
		reward -= 0.05
	if _outside >= 120 or car.global_position.distance_to(route.points[station]) > 20.0:
		return _fail("off_track")

	# Pay only for previously unseen progress within the ordered gate interval.
	# Discard off-road gains instead of banking them until the car rejoins.
	if tracker.state == Tracker.State.RUNNING:
		var finished := tracker.lap_number > 1
		var progress := route.total_length if finished else tracker.race_progress(car.global_position)
		var gain := maxf(0.0, progress - _best)
		_best = maxf(_best, progress)
		if not off and gain > 0.0 and car.velocity.dot(route.forwards[station]) > 0.0:
			reward += minf(gain, travelled) * 0.02
			_last_advance = ticks
		if finished:
			reason = "finish"
			reward += 5.0 if _dirty else 20.0
	if reason.is_empty():
		if ticks - _last_advance >= 480:
			return _fail("stalled")
		if ticks >= _limit:
			reason = "timeout"
	return _result(reward)


func _fail(cause: String) -> Dictionary:
	reason = cause
	return _result(-5.0)


func _result(reward: float) -> Dictionary:
	var obs := observe(route, car, -1 if reason == "lost_control" else station, rival)
	for i in obs.size():
		if not is_finite(obs[i]):
			obs.fill(0.0)
			reason = "invalid_observation"
			reward = -5.0
			break
		obs[i] = clampf(obs[i], -1.0, 1.0)
	return {"observation": obs, "reward": reward, "reason": reason, "ticks": ticks,
		"terminated": not reason.is_empty() and reason != "timeout", "truncated": reason == "timeout"}


static func observe(route: Route, car: Controller, station: int, rival: Controller = null) -> PackedFloat32Array:
	var obs := PackedFloat32Array()
	obs.resize(OBS_SIZE)
	if station >= 0:
		var side := car.global_basis.x
		var forward := -car.global_basis.z
		obs[0] = car.velocity.dot(forward) / 100.0
		obs[1] = car.slip / 30.0
		obs[2] = route.signed_lateral_offset(station, car.global_position) * 2.0 / route.widths[station]
		obs[3] = car.steering
		var k := 4
		for ahead in HORIZONS:
			var i := route.station_at_distance(route.distances[station] + ahead)
			obs[k] = route.forwards[i].dot(side)
			obs[k + 1] = route.forwards[i].dot(forward)
			obs[k + 2] = route.widths[i] / 30.0
			k += 3
		if rival and car.global_position.distance_to(rival.global_position) <= 100.0:
			var diff := rival.global_position - car.global_position
			var rel := rival.velocity - car.velocity
			obs[16] = 1.0
			obs[17] = diff.dot(side) / 100.0
			obs[18] = diff.dot(forward) / 100.0
			obs[19] = rel.dot(side) / 100.0
			obs[20] = rel.dot(forward) / 100.0
	return obs
