# godot --headless --script tests/ai_circuits.gd [-- fern_run saltwind]
extends SceneTree

const CIRCUITS = preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS
const Waypoint = preload("res://scripts/racing/waypoint_driver.gd")
const RL = preload("res://scripts/racing/rl/driver.gd")
const Racing = preload("res://scripts/racing/racing_line_driver.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const Tracker = preload("res://scripts/racing/lap_tracker.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const DT := 1.0 / 60.0
const LAP_COUNT := 3

var recoveries := 0
var impacts := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var selected := OS.get_cmdline_user_args()
	var compare := "--rl" in selected
	var id := 58 if "--golf" in selected else 69
	for flag in ["--rl", "--golf"]:
		if flag in selected:
			selected.remove_at(selected.find(flag))
	var strategies := [Racing, Waypoint]
	if compare:
		strategies.push_front(RL)
		GameSession.steering_sensitivity = 1.0
	var car := Controller.new()
	root.add_child(car)
	for entry in Catalog.discover():
		if entry.catalog_id == id:
			print("Solo validation / ", entry.display_name)
			car.mount(Loader.create(entry))
			break
	if not car.model:
		push_error("Unable to mount test vehicle")
		quit(1)
		return
	car.recovered.connect(func(): recoveries += 1)
	car.impacted.connect(func(_speed): impacts += 1)
	var checked := 0
	var passed := 0
	for circuit in CIRCUITS:
		if not selected.is_empty() and circuit.key not in selected:
			continue
		var world: Node3D = load(circuit.scene).instantiate()
		root.add_child(world)
		var route := Route.new()
		if not route.build(world):
			push_error("%s route error %s" % [circuit.name, route.error])
			quit(1)
			return
		car.spawn = world.get_node("Racing/Grid/Slot01").global_transform
		if compare:
			var rng := RandomNumberGenerator.new()
			rng.seed = 820 + id
			car.spawn.origin += car.spawn.basis.x * rng.randf_range(-0.35, 0.35)
		for strategy in strategies:
			var label := "%s / %s" % [circuit.name, "RL" if strategy == RL else ("Racing" if strategy == Racing else "Waypoint")]
			car.reset_to_transform(car.spawn)
			await physics_frame
			await physics_frame
			if await _drive(label, strategy.new(route), route, car):
				passed += 1
			checked += 1
		world.free()
		await process_frame
	var expected := (CIRCUITS.size() if selected.is_empty() else selected.size()) * strategies.size()
	print("Solo runs passed=%d checked=%d expected=%d laps per run=%d" % [passed, checked, expected, LAP_COUNT])
	quit(0 if checked == expected and passed == expected else 1)


func _drive(label: String, driver, route: Route, car: Controller) -> bool:
	impacts = 0
	recoveries = 0
	var tracker := Tracker.new(route)
	var laps: Array[String] = []
	var timings := PackedInt64Array()
	tracker.lap_completed.connect(func(_number, seconds, _improved, _previous, _sectors): laps.append("%.3f" % seconds))
	# Allow ten simulated minutes per lap. Batch fixed steps on static terrain.
	for tick in 36000 * LAP_COUNT:
		if tick % 60 == 0:
			await physics_frame
		var start := Time.get_ticks_usec()
		driver.step(car, DT)
		timings.append(Time.get_ticks_usec() - start)
		if driver is RL and driver.fallback:
			push_error("RL fell back")
			return false
		tracker.step(car.global_position, -car.global_basis.z, car.velocity, DT)
		if recoveries or impacts or tracker.wrong_way or tracker.state == Tracker.State.INVALID:
			break
		if laps.size() == LAP_COUNT:
			print("PASS %s laps=%s gates=%d impacts=0 recoveries=0 invalidations=0" % [label, laps, tracker.gates.size()])
			timings.sort()
			print("driver + physics us p50=", timings[timings.size()/2], " p95=", timings[floori(timings.size()*0.95)])
			return true
	push_error("%s failed laps=%s station=%d gate=%d impacts=%d recoveries=%d wrong_way=%s reason=%s speed=%.1f target=%.1f" %
		[label, laps, driver.station, tracker.next_gate, impacts, recoveries, tracker.wrong_way,
		tracker.invalid_reason, car.speed_kmh, driver.target_kmh])
	return false
