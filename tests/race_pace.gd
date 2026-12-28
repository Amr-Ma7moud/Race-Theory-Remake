# godot --headless --fixed-fps 60 --script tests/race_pace.gd -- 69 main_world
extends SceneTree

const Field = preload("res://scripts/racing/race_field.gd")
const Pace = preload("res://scripts/racing/race_pace.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const Menu = preload("res://scripts/ui/main_screen_hud.gd")
const DT := 1.0 / 60
var hits := 0
var recoveries := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var id := int(args[0]) if args.size() else 69
	var key := args[1] if args.size() > 1 else "main_world"
	var laps := 3 if "--flying" in args else 1
	var car := Field.Controller.new()
	root.add_child(car)
	for entry in Field.Catalog.discover():
		if entry.catalog_id == id:
			car.mount(Field.Loader.create(entry))
			break
	var world: Node3D
	for circuit in Menu.CIRCUITS:
		if circuit.key == key:
			world = load(circuit.scene).instantiate()
			root.add_child(world)
			break
	var route := Route.new()
	if not world or not car.model or not route.build(world):
		quit(1)
		return
	car.spawn = world.get_node("Racing/Grid/Slot01").global_transform
	car.impacted.connect(func(_strength): hits += 1)
	car.recovered.connect(func(): recoveries += 1)
	print(key, " ", id, " top=", car.stats.top_speed_kmh)
	for strategy in [Field.RacingLine, Field.Waypoint, Field.RL]:
		var prev := INF
		for level in (["Impossible"] if laps > 1 else Pace.LEVELS):
			var driver = strategy.new(route)
			driver.pace.configure(level)
			car.stats = driver.pace.rival_stats(car.model.definition.stats)
			car.reset_to_transform(car.spawn)
			hits = 0
			recoveries = 0
			var tracker := Field.Tracker.new(route)
			var peak := 0.0
			var worst := 0.0
			for tick in 30000:
				if tick % 60 == 0:
					await physics_frame
				driver.step(car, DT)
				tracker.step(car.global_position, -car.global_basis.z, car.velocity, DT)
				peak = maxf(peak, car.speed_kmh)
				worst = maxf(worst, absf(route.signed_lateral_offset(driver.station, car.global_position)))
				if tracker.lap_number > laps or hits or recoveries or tracker.state == Field.Tracker.State.INVALID:
					break
			var ok := tracker.lap_number > laps and tracker.best_time > 0 and tracker.best_time < prev and hits == 0 and recoveries == 0
			if peak > car.stats.top_speed_kmh * Pace.TOP[driver.pace.level] + 1 or (driver is Field.RL and driver.fallback):
				ok = false
			print("%s %s %s lap=%.3f peak=%.1f offset=%.2f hits=%d resets=%d station=%d" %
				["PASS" if ok else "FAIL", strategy.resource_path.get_file(), level, tracker.best_time, peak, worst, hits, recoveries, driver.station])
			if not ok:
				failed += 1
			if tracker.best_time > 0:
				prev = tracker.best_time
	quit(int(failed > 0))
