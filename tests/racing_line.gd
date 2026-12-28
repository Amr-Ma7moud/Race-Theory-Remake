# godot --headless --script tests/racing_line.gd
extends SceneTree

const Waypoint = preload("res://scripts/racing/waypoint_driver.gd")
const Racing = preload("res://scripts/racing/racing_line_driver.gd")
const Line = preload("res://scripts/racing/racing_line.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const Tracker = preload("res://scripts/racing/lap_tracker.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const DT := 1.0 / 60.0
var incidents := 0
var laps: Array[float] = []
var bends: Array[int] = []
var trace_stations: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: Node3D = load("res://scenes/world/main_world.tscn").instantiate()
	root.add_child(world)
	var route := Route.new()
	if not route.build(world):
		push_error(route.error)
		quit(1)
		return
	var car := Controller.new()
	root.add_child(car)
	car.global_transform = world.get_node("Racing/Grid/Slot01").global_transform
	for entry in Catalog.discover():
		if entry.catalog_id == 69:
			car.mount(Loader.create(entry))
			break
	if not car.model or not _validate_line(route, car.stats):
		push_error("Supra or racing line validation failed")
		quit(1)
		return
	print("Highland Pass / ", car.model.definition.display_name, " / sharp bends ", bends)
	car.recovered.connect(func(): incidents += 1)
	car.impacted.connect(func(_speed): incidents += 1)
	await physics_frame
	await physics_frame
	var racing := await _drive("Racing", Racing.new(route), route, car)
	if racing <= 0.0:
		quit(1)
		return
	car.reset_to_transform(car.spawn)
	var easy := await _drive("Waypoint", Waypoint.new(route), route, car)
	if easy <= 0.0 or racing >= easy:
		push_error("Expected faster clean laps than Waypoint")
		quit(1)
		return
	print("PASS median Racing %.3fs Waypoint %.3fs incidents=%d" % [racing, easy, incidents])
	quit(0)


func _validate_line(route: Route, stats: VehicleStats) -> bool:
	var line: Line = Line.for_route(route)
	if line != Line.for_route(route):
		return false
	var speeds := line.speeds_for(stats)
	var weaker := stats.duplicate() as VehicleStats
	weaker.stopping_metres *= 1.5
	var slow := line.speeds_for(weaker)
	var braking_changes := false
	var peak := 0.0
	for i in route.size():
		var offset := route.points[i].distance_to(line.points[i])
		peak = maxf(peak, offset)
		if offset > route.widths[i] * 0.5 - 1.99 or not is_finite(speeds[i]) or speeds[i] <= 0:
			return false
		if slow[i] > speeds[i] + 0.001:
			return false
		braking_changes = braking_changes or slow[i] < speeds[i] - 0.1
	# Compare the same three sharp bends at least 100 m apart.
	for n in 3:
		var best := -1
		for i in route.size():
			if best >= 0 and line.curvature[i] <= line.curvature[best]:
				continue
			var nearby := false
			for j in bends:
				var diff := absf(route.distances[i] - route.distances[j])
				if minf(diff, route.total_length - diff) < 100.0:
					nearby = true
			if not nearby:
				best = i
		if best < 0:
			return false
		bends.append(best)
		for delta in [-30.0, 0.0, 30.0]:
			trace_stations.append(route.station_at_distance(route.distances[best] + delta))
	return braking_changes and peak > 0.5


func _drive(label: String, driver, route: Route, car: Controller) -> float:
	laps.clear()
	var tracker := Tracker.new(route)
	tracker.attempt_invalidated.connect(func(_reason): incidents += 1)
	tracker.lap_completed.connect(func(_number, seconds, _improved, _previous, _sectors): laps.append(seconds))
	var peak := 0.0
	var traces := {}
	# Batch fixed steps on the static circuit without resetting between laps.
	for tick in 108000:
		if tick % 60 == 0:
			await physics_frame
		var completed := laps.size()
		driver.step(car, DT)
		tracker.step(car.global_position, -car.global_basis.z, car.velocity, DT)
		peak = maxf(peak, car.speed_kmh)
		if incidents or tracker.wrong_way:
			break
		if driver.station in trace_stations and not traces.has(driver.station):
			traces[driver.station] = "%.1f/%.1f" % [driver.target_kmh, car.speed_kmh]
		if laps.size() > completed:
			print("%s lap %d %.3fs peak %.1f km/h targets/actual %s" %
				[label, laps.size(), laps.back(), peak, traces])
			if traces.size() != trace_stations.size():
				break
			traces.clear()
			peak = 0.0
			if laps.size() == 3:
				laps.sort()
				return laps[1]
	push_error("%s station %d gate %d incidents=%d wrong_way=%s reason=%s" %
		[label, driver.station, tracker.next_gate, incidents, tracker.wrong_way, tracker.invalid_reason])
	return -1.0
