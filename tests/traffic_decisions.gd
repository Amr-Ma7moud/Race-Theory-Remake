# godot --headless --fixed-fps 60 --script tests/traffic_decisions.gd
extends SceneTree

const Field = preload("res://scripts/racing/race_field.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const DT := 1.0 / 60.0
var failures := 0
var impacts := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _run() -> void:
	var world: Node3D = load("res://scenes/world/main_world.tscn").instantiate()
	root.add_child(world)
	var route := Route.new()
	var player := Field.Controller.new()
	root.add_child(player)
	player.global_transform = world.get_node("Racing/Grid/Slot01").global_transform
	for entry in Field.Catalog.discover():
		if entry.catalog_id == 69:
			player.mount(Field.Loader.create(entry))
			break
	var field := Field.new()
	var config := [{"slot": 2, "vehicle_id": 69, "driver": Field.RacingLine}]
	if not player.model or not route.build(world) or not field.setup(world, route, player, 1, config):
		quit(1)
		return
	var ai := field.racers[1]
	var lead := field.racers[0]
	await physics_frame
	await physics_frame
	for racer in field.racers:
		racer.traffic.observe(route, racer.car)
	var t := ai.traffic
	t.station = 0
	t.along = route.total_length - 15.0
	# A stopped car 180 m ahead is inside the braking distance at 360 km/h.
	t.speed = 100.0
	lead.traffic.along = 165.0
	lead.traffic.lateral = 0.0
	t.lateral = 0.0
	t.plan(route, field.racers, false, DT)
	check(t.cap_kmh < 360.0, "braking horizon beyond 100 m")
	t.speed = 24.0
	t.lateral = 0.0
	lead.traffic.along = 5.0
	lead.traffic.lateral = 0.0
	lead.traffic.speed = 12.0
	t.plan(route, field.racers, false, DT)
	check(t.cap_kmh < 85.0 and not t.passing_slot, "Waypoint follows across finish seam")
	t.plan(route, field.racers, true, DT)
	check(t.passing_slot == 1 and t.holding_lane, "clear straight pass")
	var standard_cap := t.cap_kmh
	t.attack = true
	t.plan(route, field.racers, true, DT)
	check(t.cap_kmh > standard_cap, "Impossible closes faster in a passing lane")
	t.attack = false
	var blocker := Field.Traffic.new()
	blocker.along = t.along + 9.0
	blocker.lateral = t.lane
	blocker.half_width = 1.0
	blocker.half_length = 2.0
	var traffic: Array = [ai, lead, {"traffic": blocker, "slot": 3, "finish": -1.0}]
	var side := t.lane
	t.plan(route, traffic, true, DT)
	check(t.lane * side < 0, "choose free side")
	var second := Field.Traffic.new()
	second.along = blocker.along
	second.lateral = t.lane
	second.half_width = 1.0
	second.half_length = 2.0
	traffic.append({"traffic": second, "slot": 4, "finish": -1.0})
	t.plan(route, traffic, true, DT)
	check(not t.passing_slot, "abort blocked pass")
	t.plan(route, field.racers, true, DT)
	t.station = 750
	t.along = route.distances[t.station]
	lead.traffic.along = t.along + 20
	t.plan(route, field.racers, true, DT)
	check(not t.passing_slot, "abort before hairpin")

	t.attack = true
	t.speed = 40.0
	lead.traffic.speed = 45.0
	lead.traffic.along = t.along - 24.0
	t.plan(route, field.racers, true, DT)
	var bend := route.forwards[route.station_at_distance(t.along + 65.0)].dot(route.rights[t.station])
	check(t.holding_lane and t.lane * bend > 0, "defend the inside against a closing player")
	lead.traffic.along = t.along - 9.0
	t.plan(route, field.racers, true, DT)
	check(not t.holding_lane, "no late defensive move")
	lead.traffic.along = t.along - 24.0
	t.plan(route, field.racers, true, DT)
	check(not t.holding_lane, "no defensive weaving")

	# A stationary vehicle on the grid straight must be passed without contact.
	field.reset()
	ai.car.impacted.connect(func(_speed): impacts += 1)
	player.reset_to_transform(route.get_station_transform(route.station_at_distance(42.0)))
	lead.rebase()
	field.released = true
	for tick in 500:
		await physics_frame
		field.step(DT)
		if ai.traffic.passes:
			break
	print("Stopped car passes=", ai.traffic.passes, " impacts=", impacts)
	check(ai.traffic.passes == 1 and impacts == 0, "real pass")
	field.reset()
	ai.driver = Field.Waypoint.new(route)
	ai.driver.pace.configure("Medium")
	field.released = true
	player.reset_to_transform(route.get_station_transform(route.station_at_distance(42.0)))
	lead.rebase()
	for tick in 500:
		await physics_frame
		field.step(DT)
		if ai.traffic.passes:
			break
	check(ai.traffic.passes == 1 and impacts == 0, "Medium waypoint passes safely")
	ai.driver.pace.configure("Easy")
	field.reset()
	field.released = true
	player.reset_to_transform(route.get_station_transform(route.station_at_distance(42.0)))
	lead.rebase()
	for tick in 700:
		await physics_frame
		field.step(DT)
	var gap := player.global_position.distance_to(ai.car.global_position)
	print("Waypoint stationary gap=", gap, " speed=", ai.car.speed_kmh)
	check(gap > 4.5 and gap < 10 and absf(ai.car.speed_kmh) < 1 and impacts == 0
		and ai.traffic.stuck_events == 0, "queue safely without recovering")
	# Remove the obstruction and hold the rival at rest to simulate a wedged car.
	lead.finish = field.elapsed
	var before := ai.tracker.next_gate
	var progress := ai.progress
	for tick in 260:
		await physics_frame
		ai.car.velocity = Vector3.ZERO
		field.step(DT)
		if ai.traffic.stuck_events:
			break
	check(ai.traffic.stuck_events == 1 and ai.tracker.next_gate == before
		and ai.progress < progress, "stuck recovery behind prior position")
	field.cleanup()
	print("Traffic decision failures=", failures)
	quit(int(failures > 0))
