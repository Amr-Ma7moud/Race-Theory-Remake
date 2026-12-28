# godot --headless --fixed-fps 60 --script tests/ai_traffic.gd [-- main_world]
extends SceneTree

const Field = preload("res://scripts/racing/race_field.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const CIRCUITS = preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS
const DT := 1.0 / 60.0
const ROSTER := [
	{"slot": 2, "vehicle_id": 69, "driver": Field.Waypoint},
	{"slot": 3, "vehicle_id": 69, "driver": Field.RacingLine},
	{"slot": 4, "vehicle_id": 69, "driver": Field.Waypoint},
	{"slot": 5, "vehicle_id": 69, "driver": Field.RacingLine},
]

var all_rl := false
var same_level := false
var player_position := 1
var chase := false
var reckless := false
var wall_hits := 0
var must_lose := false
var cautious := false
var delayed := false
var impacts := 0
var recoveries := 0
var invalidations := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var keys := OS.get_cmdline_user_args()
	if "--late" in keys:
		delayed = true
		keys.remove_at(keys.find("--late"))
	if "--cautious" in keys:
		cautious = true
		keys.remove_at(keys.find("--cautious"))
	if "--reckless" in keys:
		reckless = true
		keys.remove_at(keys.find("--reckless"))
	var laps := 1
	if "--three-laps" in keys:
		laps = 3
		keys.remove_at(keys.find("--three-laps"))
	var roster := ROSTER.duplicate(true)
	if "--rl" in keys:
		keys.remove_at(keys.find("--rl"))
		roster[1].driver = Field.RL
		roster[3].driver = Field.RL
	if "--all-rl" in keys:
		all_rl = true
		keys.remove_at(keys.find("--all-rl"))
		for slot in roster:
			slot.driver = Field.RL
	# The overtaking fixture needs a pace differential. Separate race runs
	# exercise Quick Race fields where all rivals share the selected tier.
	for slot in roster:
		slot.difficulty = "Easy" if slot.driver == Field.Waypoint else "Hard"
	for difficulty in preload("res://scripts/racing/race_pace.gd").LEVELS:
		if difficulty in keys:
			same_level = true
			player_position = preload("res://scripts/racing/race_pace.gd").grid_position(difficulty, roster.size())
			keys.remove_at(keys.find(difficulty))
			for slot in roster:
				slot.difficulty = difficulty
	# Give the Hard reference driver pole, even against Impossible opponents.
	if "--chase" in keys:
		chase = true
		keys.remove_at(keys.find("--chase"))
		player_position = 1
		for slot in roster:
			slot.vehicle_id = 126
			slot.difficulty = "Impossible"
	must_lose = reckless and roster[0].difficulty in ["Hard", "Impossible"]
	var runs := 0
	var failed := 0
	for circuit in CIRCUITS:
		if not keys.is_empty() and circuit.key not in keys:
			continue
		print("Starting mixed race ", circuit.key)
		var world: Node3D = load(circuit.scene).instantiate()
		root.add_child(world)
		var player := Field.Controller.new()
		root.add_child(player)
		player.global_transform = world.get_node("Racing/Grid/Slot01").global_transform
		var player_id := 126 if chase or reckless else 69
		if same_level or chase:
			var ids := Field.opponent_ids(player_id, roster.size(), roster[0].difficulty, circuit.key)
			print("Grid ", player_id, " vs ", ids)
			for i in roster.size():
				roster[i].vehicle_id = ids[i]
		for entry in Field.Catalog.discover():
			if entry.catalog_id == player_id:
				player.mount(Field.Loader.create(entry))
				break
		var route := Route.new()
		var field := Field.new()
		if not player.model or not route.build(world) or not field.setup(world, route, player, laps, roster, player_position):
			push_error("Cannot create mixed field on " + circuit.key)
			failed += 1
		elif not await _race(circuit.key, field, route):
			failed += 1
		field.cleanup()
		player.free()
		world.free()
		await process_frame
		runs += 1
	if runs != (CIRCUITS.size() if keys.is_empty() else keys.size()):
		push_error("Unknown or repeated circuit key")
		failed += 1
	print("Mixed races=", runs, " failures=", failed)
	quit(int(failed > 0))


func _race(key: String, field: Field, route: Route) -> bool:
	impacts = 0
	recoveries = 0
	invalidations = 0
	var pilot := Field.RacingLine.new(route)
	pilot.pace.configure("Medium" if cautious else "Hard")
	var player := field.racers[0]
	wall_hits = 0
	if reckless:
		player.car.impacted.connect(func(_speed):
			if player.car.impact_surface != &"Vehicle":
				wall_hits += 1)

	player.car.recovered.connect(pilot.reset)
	for racer in field.racers:
		racer.car.impacted.connect(func(_speed): impacts += 1)
		racer.car.recovered.connect(func(): recoveries += 1)
		racer.tracker.attempt_invalidated.connect(func(_reason): invalidations += 1)
	await physics_frame
	await physics_frame
	field.released = true
	var frames := PackedInt64Array()
	var best := [0.0, 0.0, 0.0, 0.0, 0.0]
	var last_move := [0, 0, 0, 0, 0]
	var stalls := 0
	for tick in 36000:
		var start := Time.get_ticks_usec()
		# Model a missed start and conservative driving with a fixed two-second delay.
		if player.finish < 0 and (not delayed or field.elapsed >= 2.0):
			if reckless:
				# Follow the road at full throttle, ignoring braking points.
				var car := player.car
				pilot.station = route.find_nearest_station(car.global_position, pilot.station, 8)
				var aim := route.station_at_distance(route.distances[pilot.station] + pilot.pace.fast_lookahead(car.speed_kmh))
				car.drive(DT, pilot.pace.precision_turn(car, car.to_local(route.points[aim])), 1.0, 0.0, false)
			else:
				pilot.step(player.car, DT)
		field.step(DT)
		var mask := 0
		var previous: Field.Racer
		for racer in field.standings:
			if racer.driver is Field.RL and racer.driver.fallback:
				push_error("Unexpected policy fallback")
				return false
			mask |= 1 << racer.slot
			if previous and not previous.ahead(racer):
				push_error("%s unordered ranking at tick %d" % [key, tick])
				return false
			previous = racer
			if tick % 60 == 0 and racer.finish < 0:
				var i := racer.slot - 1
				# Station progress wraps at the line. Measure forward motion across laps.
				var distance := maxi(0, racer.tracker.lap_number - 1) * route.total_length + racer.progress
				if distance > best[i] + 1.0:
					best[i] = distance
					last_move[i] = tick
				elif tick - last_move[i] == 600:
					stalls += 1
					print(key, " stalled slot=", racer.slot, " gate=", racer.tracker.next_gate, " time=", tick / 60)
		if mask != 0b111110 or field.standings.size() != 5:
			push_error("%s missing or duplicate racer at tick %d" % [key, tick])
			return false
		# Moving collision bodies must synchronize between successive physics ticks.
		await physics_frame
		frames.append(Time.get_ticks_usec() - start)
		if field.complete:
			break
	var results := []
	var stuck := 0
	var passes := 0
	for racer in field.standings:
		stuck += racer.traffic.stuck_events
		passes += racer.traffic.passes
		if racer.finish > 0.0:
			results.append("%d=%.3f" % [racer.slot, racer.finish])
		else:
			push_error("%s DNF slot %d gate %d" % [key, racer.slot, racer.tracker.next_gate])
	if reckless:
		print("Full throttle wall hits=", wall_hits, " player rank=", field.standings.find(player) + 1)
	frames.sort()
	print("%s starters=5 finishers=%d slot_times_s=%s impact_signals=%d recoveries=%d invalidations=%d stalls_10s=%d stuck_events=%d passes=%d frame_us_p99=%d frame_us_max=%d" %
		[key, results.size(), results, impacts, recoveries, invalidations, stalls, stuck, passes, frames[floori(frames.size() * 0.99)], frames[-1]])
	if must_lose and key == "fern_run" and (wall_hits == 0 or field.standings[0] == player):
		push_error("Full throttle through FernRun barriers should lose against competitive rivals")
		return false
	return (not chase or field.standings[0] != player) and field.complete and results.size() == 5 and (all_rl or same_level or passes > 0) \
		and invalidations == 0 and recoveries == 0 and stalls == 0
