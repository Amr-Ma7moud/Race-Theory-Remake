# godot --headless --script tests/ai_race.gd
extends SceneTree

const Driver = preload("res://scripts/racing/waypoint_driver.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const Tracker = preload("res://scripts/racing/lap_tracker.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const DT := 1.0 / 60.0
var recoveries := 0
var impacts := 0
var invalidations := 0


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
			print("Highland Pass / Waypoint / ", entry.display_name)
			car.mount(Loader.create(entry))
			break
	if not car.model:
		push_error("Unable to mount vehicle 69")
		quit(1)
		return
	car.recovered.connect(func(): recoveries += 1)
	car.impacted.connect(func(_speed): impacts += 1)
	var tracker := Tracker.new(route)
	tracker.attempt_invalidated.connect(func(_reason): invalidations += 1)
	var driver := Driver.new(route)
	await physics_frame
	await physics_frame
	var saw_start := false
	var peak_offset := 0.0
	var peak_speed := 0.0
	# Batch fixed steps against the static circuit, as in tests/driving.gd.
	for tick in 36000:
		if tick % 60 == 0:
			await physics_frame
		driver.step(car, DT)
		tracker.step(car.global_position, -car.global_basis.z, car.velocity, DT)
		var offset := route.signed_lateral_offset(driver.station, car.global_position)
		peak_offset = maxf(peak_offset, absf(offset))
		peak_speed = maxf(peak_speed, car.speed_kmh)
		if tick % 1800 == 0:
			print("station=%d target=%.1f actual=%.1f km/h" % [driver.station, driver.target_kmh, car.speed_kmh])
		if recoveries or impacts or tracker.wrong_way or invalidations:
			break
		if tracker.state == Tracker.State.RUNNING and tracker.best_time < 0.0:
			saw_start = true
		if tracker.best_time > 0.0:
			if not saw_start or tracker.best_sectors.size() != 3:
				break
			print("PASS lap=%.3fs gates=%d peak=%.1f km/h max_offset=%.2fm invalidations=0 recoveries=0 impacts=0" %
				[tracker.best_time, tracker.gates.size(), peak_speed, peak_offset])
			quit(0)
			return
	push_error("Waypoint failed at station %d gate %d recoveries=%d impacts=%d wrong_way=%s reason=%s" %
		[driver.station, tracker.next_gate, recoveries, impacts, tracker.wrong_way, tracker.invalid_reason])
	quit(1)
