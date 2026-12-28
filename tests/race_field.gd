# godot --headless --fixed-fps 60 --script tests/race_field.gd
extends SceneTree
const DT := 1.0 / 60
const Waypoint = preload("res://scripts/racing/waypoint_driver.gd")
var failures := 0
var missed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


# Place a car immediately before a gate and simulate only the crossing.
func cross_gate(racer, index: int, after := 2.0) -> void:
	var gate: Dictionary = racer.tracker.gates[index]
	racer.tracker.rebase_race(gate.position - gate.forward * 2.0)
	racer.car.global_position = gate.position + gate.forward * after
	racer.update(DT, 1)


func _run() -> void:
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE
	GameSession.selected_circuit_key = "main_world"
	GameSession.selected_vehicle_id = 69
	var race = load("res://scenes/race.tscn").instantiate()
	root.add_child(race)
	await physics_frame
	var director = race.director
	var rival := {"slot": 2, "vehicle_id": 69}
	for bad in [[{"slot": 2, "vehicle_id": 69, "driver": null}], [rival, rival], [{"slot": 1, "vehicle_id": 69}], [{"slot": 99, "vehicle_id": 69}],
			[{"slot": 2, "vehicle_id": -1}], []]:
		check(not director.prepare_race(1, bad), "rejected invalid roster")
	check(director.prepare_race(1, [rival]), "valid grid")
	var field = director.field
	var player = field.racers[0]
	var ai = field.racers[1]
	Input.action_press("drive_throttle")
	for i in 5:
		await physics_frame
	check(field.elapsed == 0 and player.car.global_transform == player.car.spawn
		and ai.car.global_transform == ai.car.spawn, "early launch")
	director.release_grid()
	await physics_frame
	Input.action_release("drive_throttle")
	check(player.car.throttle > 0 and ai.car.throttle > 0 and player.tracker.sim_time == ai.tracker.sim_time,
		"shared start tick")
	check(race.display.field_size == 2 and race.display._rivals.size() == 1, "local HUD")
	race.set_physics_process(false)
	for racer in field.racers:
		cross_gate(racer, 0)
		check(racer.finish < 0 and racer.tracker.next_gate == 1, "grid crossing counted as finish")
	player.tracker.attempt_invalidated.connect(func(_reason): missed += 1)
	cross_gate(player, 2)
	ai.update(DT, 1)  # Both clocks advance during the missed checkpoint.
	check(missed == 1 and player.tracker.next_gate == 1 and player.finish < 0 and player.progress < 1,
		"missed gate must return behind required checkpoint")
	for gate in range(1, player.tracker.gates.size()):
		cross_gate(ai, gate)
		field._rank()
		check(field.standings[0] == ai, "gate order")
		cross_gate(player, gate)
	cross_gate(player, 0)
	cross_gate(ai, 0)
	field._rank()
	check(player.finish > 0 and player.finish == ai.finish and field.standings == [player, ai], "tie by slot")
	var frozen: float = player.finish
	field.step(DT)
	check(field.complete and player.finish == frozen, "finish order frozen")
	check(not director.player_can_drive() and player.car.collision_layer == 0, "finished car still active")
	director.restart()
	check(not field.released and not field.complete and field.elapsed == 0 and player.finish < 0
		and ai.car.collision_layer != 0 and ai.driver.station == -1, "grid restart")
	# Cross in one tick at different fractions, with the later slot first.
	for gate in player.tracker.gates.size():
		cross_gate(player, gate)
		cross_gate(ai, gate)
	cross_gate(player, 0, 1.0)
	cross_gate(ai, 0, 3.0)
	field._rank()
	check(ai.finish > 0 and ai.finish < player.finish and field.standings == [ai, player], "sub-tick order")
	director.restart()
	director.release_grid()
	# Substitute Waypoint for keyboard input and drive both real cars without teleporting.
	var controls := Waypoint.new(director.route)
	for tick in 24000:
		await physics_frame
		if director.player_can_drive():
			controls.step(player.car, DT)
		director.step(DT)
		if field.complete:
			break
	print("Grid times ", player.finish, " / ", ai.finish, " ranks ", race.display.place,
		" gates ", player.tracker.next_gate, " / ", ai.tracker.next_gate)
	check(field.complete and player.finish > 0 and ai.finish > 0, "two-car finish")
	check(race.display.place == field.standings.find(player) + 1, "HUD rank")
	race.free()
	await process_frame
	print("Race field failures=", failures)
	quit(1 if failures else 0)
