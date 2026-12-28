# godot --headless --fixed-fps 60 --script tests/rl_quick_race.gd
extends SceneTree

const Field = preload("res://scripts/racing/race_field.gd")
const Setup = preload("res://scripts/ui/quick_race_setup.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _run() -> void:
	check("RL" not in Setup.options_for("res://missing_policy.tres"), "missing policy visible")
	GameSession.selected_vehicle_id = 69
	GameSession.selected_circuit_key = "main_world"
	GameSession.race_driver = "Racing Line"
	change_scene_to_file("res://scenes/main_screen.tscn")
	await scene_changed
	var hud = current_scene.get_node("HUD")
	hud._drive_btn.pressed.emit()
	hud._drawer_list.get_child(2).pressed.emit()
	var setup = hud._drawer_list.get_child(0)
	setup.get_child(2).get_child(3).pressed.emit()
	setup.get_child(3).get_child(3).pressed.emit()
	check(GameSession.race_difficulty == "Hard", "difficulty selection")
	setup.get_child(2).get_child(3).pressed.emit()
	check(GameSession.race_difficulty == "Impossible", "Impossible selection")
	check(GameSession.race_driver == "RL", "RL selection")
	setup.start_button.pressed.emit()
	await scene_changed
	var race = current_scene
	var field: Field = race.director.field
	for tick in 240:
		await physics_frame
	check(field.released and field.racers.size() == 5, "release")
	for rival in field.racers.slice(1):
		check(rival.driver is Field.RL and not rival.driver.fallback and rival.driver.pace.level == Setup.Pace.LEVELS.find("Impossible") and rival.car.speed_kmh > 0, "RL launch")
	var stock = race.anchor.model.definition.stats
	var tuned = field.racers[1].car.stats
	check(race.anchor.stats == stock and tuned != field.racers[1].car.model.definition.stats and tuned.sprint_seconds < stock.sprint_seconds, "isolated AI tune")
	var driver = field.racers[1].driver
	driver.policy = null
	await physics_frame
	await physics_frame
	check(driver.fallback is Field.Waypoint and driver.fallback.pace == driver.pace, "in-race fallback")
	for racer in field.racers:
		racer.finish = field.elapsed
	await physics_frame
	await physics_frame
	check(race.overlay.results_visible and "WAYPOINT" in race.overlay._rows[1][0]
		and "RL" in race.overlay._rows[2][0], "results labels")
	race.overlay.retry_button.pressed.emit()
	check(not field.released and field.elapsed == 0, "retry grid")
	check(field.racers[1].car.stats == tuned and race.anchor.stats == stock, "retry preserves tuning")
	check(field.racers[1].traffic.attack, "Impossible passing on retry")
	race.queue_free()
	await process_frame
	# Audio runs on wall time even with accelerated physics.
	var deadline := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < deadline:
		await process_frame
	print("RL menu failures=", failures)
	quit(int(failures > 0))
