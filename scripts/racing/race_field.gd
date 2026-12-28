extends RefCounted
## Internal grid race. Slot numbers are one-based, persistent racer IDs.
const Traffic = preload("res://scripts/racing/traffic.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Tracker = preload("res://scripts/racing/lap_tracker.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const RacingLine = preload("res://scripts/racing/racing_line_driver.gd")
const RL = preload("res://scripts/racing/rl/driver.gd")
const Waypoint = preload("res://scripts/racing/waypoint_driver.gd")

# Pick distinct cars near the player's pace. Keep the closest match as
# the lead rival and rotate the rest of the shortlist between circuits.
static func opponent_ids(player_id: int, count: int, difficulty: String, circuit: String) -> Array[int]:
	var catalog := Catalog.discover()
	var player: VehicleDefinition
	for entry in catalog:
		if entry.catalog_id == player_id:
			player = entry
			break
	var ids: Array[int] = []
	if not player:
		return ids
	var target := player.stats
	var ratio := 1.0
	match difficulty:
		"Easy": ratio = 0.92
		"Hard": ratio = 1.04
		"Impossible": ratio = 1.12
	var scores := {}
	for entry in catalog:
		if entry.model_path == player.model_path:
			continue
		var stats := entry.stats
		var score := 3.0 * absf(float(stats.top_speed_kmh) / target.top_speed_kmh - ratio)
		score += absf(stats.sprint_seconds / target.sprint_seconds - 1.0 / ratio)
		score += 0.5 * absf(stats.stopping_metres / target.stopping_metres - 1.0)
		score += absf(stats.handling - target.handling) / 100.0
		scores[entry.catalog_id] = score
	var pool := scores.keys()
	pool.sort_custom(func(a, b): return scores[a] < scores[b])
	pool.resize(mini(pool.size(), 8))
	if pool.is_empty():
		return ids
	ids.append(pool.pop_front())
	var rng := RandomNumberGenerator.new()
	rng.seed = (circuit + str(player_id) + difficulty).hash()
	while ids.size() < count and not pool.is_empty():
		ids.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return ids


class Racer:
	var slot: int
	var car: Controller
	var driver: RefCounted
	var tracker: Tracker
	var traffic := Traffic.new()
	var finish := -1.0
	var projected := false
	var progress := 0.0
	var layer: int
	var mask: int
	var original_recovery: Callable

	func _init(id: int, body: Controller, route: RefCounted, ai: RefCounted) -> void:
		slot = id
		car = body
		driver = ai
		tracker = Tracker.new(route)
		layer = car.collision_layer
		mask = car.collision_mask
		original_recovery = car.recovery_target
		car.race_wall_drag = true
		car.recovery_target = recovery_pose
		car.recovered.connect(rebase)

	func reset() -> void:
		traffic = Traffic.new()
		traffic.attack = driver != null and driver.pace.LEVELS[driver.pace.level] == "Impossible"
		finish = -1.0
		projected = false
		car.collision_layer = layer
		car.collision_mask = mask
		car.reset_to_transform(car.spawn)
		tracker.reset_attempt()
		tracker.set_personal_best(-1.0)
		rebase()

	func recovery_pose() -> Transform3D:
		var waiting := tracker.state == Tracker.State.WAITING
		var route = tracker.route
		var candidate: int = tracker.get_recovery_station()
		if waiting:
			candidate = route.find_nearest_station(car.spawn.origin)
		var guard := tracker.get_recovery_guard_gate()
		var proxy := car.get_node("BodyCollision") as CollisionShape3D
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = proxy.shape
		query.exclude = [car.get_rid()]
		query.collision_mask = mask
		var space := car.get_world_3d().direct_space_state
		for back in range(16):
			var pose: Transform3D = route.get_station_transform(candidate - back, 0.12)
			if waiting and back == 0:
				pose = car.spawn
			if (pose.origin - guard.position).dot(guard.forward) >= -1.0:
				continue
			query.transform = pose * proxy.transform
			if space.intersect_shape(query, 1).is_empty():
				return pose
		return car.global_transform

	func rebase() -> void:
		traffic.reset_tracking()
		if driver:
			driver.reset()
		tracker.rebase_race(car.global_position)
		progress = tracker.race_progress(car.global_position)

	func update(delta: float, laps: int) -> void:
		if finish >= 0:
			return
		tracker.step(car.global_position, -car.global_basis.z, car.velocity, delta)
		if tracker.state == Tracker.State.INVALID:
			car.recover()
		progress = tracker.race_progress(car.global_position)
		if tracker.lap_number > laps:
			# Crossing time is interpolated within this tick, measured from GO.
			finish = tracker.lap_start_time
			car.clear_inputs()
			car.velocity = Vector3.ZERO
			car.speed_kmh = 0.0
			car.collision_layer = 0
			car.collision_mask = 0

	func ahead(other: Racer) -> bool:
		if finish != other.finish:
			return finish >= 0 and (other.finish < 0 or finish < other.finish)
		if tracker.lap_number != other.tracker.lap_number:
			return tracker.lap_number > other.tracker.lap_number
		if tracker.next_gate != other.tracker.next_gate:
			return tracker.next_gate > other.tracker.next_gate
		if finish < 0 and progress != other.progress:
			return progress > other.progress
		return slot < other.slot

var racers: Array[Racer] = []
var standings: Array[Racer] = []
var laps := 0
var elapsed := 0.0
var released := false
var complete := false


func setup(track: Node3D, route: RefCounted, player: Controller, count: int, opponents: Array, player_position := 1) -> bool:
	if player_position < 1 or player_position > opponents.size() + 1:
		return false
	var grid := track.get_node_or_null("Racing/Grid")
	if not racers.is_empty() or not grid or not route.is_valid or count < 1 or opponents.is_empty():
		return false
	var used := {1: true}
	var catalog := {}
	for entry in Catalog.discover():
		catalog[entry.catalog_id] = entry
	for config in opponents:
		if not config is Dictionary or not config.get("slot") is int:
			return false
		if config.get("driver", Waypoint) not in [Waypoint, RacingLine, RL]:
			return false
		var slot: int = config.slot
		if slot < 2 or slot > grid.get_child_count() or used.has(slot) or not catalog.has(config.get("vehicle_id")):
			return false
		used[slot] = true

	laps = count
	racers.append(Racer.new(1, player, route, null))
	for config in opponents:
		var body := Controller.new()
		player.get_parent().add_child(body)
		body.global_transform = grid.get_child(config.slot - 1).global_transform
		var model = Loader.create(catalog[config.vehicle_id])
		if not body.mount(model):
			if model:
				model.free()
			body.free()
			cleanup()
			return false
		GameSession.apply_car_graphics(model)
		var strategy: Script = config.get("driver", Waypoint)
		var driver = strategy.new(route)
		driver.pace.configure(config.get("difficulty", "Medium"))
		body.stats = driver.pace.rival_stats(body.stats, player.stats)
		# Repeatable differences in corner commitment within a single tier.
		driver.pace.corner_margin = [0.0, 0.01, 0.03, 0.045][(config.slot - 2) % 4]
		racers.append(Racer.new(config.slot, body, route, driver))
	# Rotate spawn transforms while keeping racer 1 as the player for HUD and timing.
	var start := racers[player_position - 1].car.spawn
	for i in range(player_position - 1, 0, -1):
		racers[i].car.spawn = racers[i - 1].car.spawn
	player.spawn = start
	reset()
	return true


func reset() -> void:
	released = false
	complete = false
	elapsed = 0.0
	for racer in racers:
		racer.reset()
	_rank()


func step(delta: float) -> void:
	if not released or complete:
		return
	elapsed += delta
	for racer in racers:
		if racer.finish < 0:
			racer.traffic.observe(racer.tracker.route, racer.car)
	for racer in racers:
		if racer.driver and racer.finish < 0:
			var can_pass: bool = racer.driver.pace.level > 0 or racer.driver is RacingLine or racer.driver is RL
			racer.traffic.plan(racer.tracker.route, racers, can_pass, delta)
			if racer.traffic.stalled >= 4.0:
				racer.traffic.stuck_events += 1
				racer.car.recover()
			else:
				racer.driver.step(racer.car, delta, racer.traffic)
	for racer in racers:
		racer.update(delta, laps)
	_rank()
	complete = standings.back().finish >= 0


func finalize_results() -> void:
	if complete or racers[0].finish < 0:
		return
	# Only predict unfinished totals. Actual crossings and recorded best laps stand.
	for racer in racers:
		if racer.finish >= 0:
			continue
		var length: float = racer.tracker.route.total_length
		var total := length * laps
		var covered := maxi(0, racer.tracker.lap_number - 1) * length + racer.progress
		var average := covered / maxf(elapsed, 0.001)
		if covered < 1.0:
			average = total / maxf(elapsed, 0.001)
		racer.finish = elapsed + maxf(0.001, (total - covered) / maxf(average, 1.0))
		racer.projected = true
	_rank()
	complete = true


func _rank() -> void:
	standings.assign(racers)
	standings.sort_custom(func(a: Racer, b: Racer): return a.ahead(b))


func cleanup() -> void:
	for racer in racers:
		if not is_instance_valid(racer.car):
			continue
		racer.car.race_wall_drag = false
		racer.car.recovered.disconnect(racer.rebase)
		racer.car.recovery_target = racer.original_recovery
		racer.car.collision_layer = racer.layer
		racer.car.collision_mask = racer.mask
		if racer.driver:
			racer.car.queue_free()
	racers.clear()
	standings.clear()
