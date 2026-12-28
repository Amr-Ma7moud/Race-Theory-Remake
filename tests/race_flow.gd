# godot --headless --fixed-fps 60 --script tests/race_flow.gd
extends SceneTree

const Field = preload("res://scripts/racing/race_field.gd")
const DT := 1.0 / 60
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _launch(second: bool) -> void:
	var hud = current_scene.get_node("HUD")
	if second:
		check(hud._active_drawer == "garage", "results to garage")
		for i in hud._entries.size():
			if hud._entries[i].catalog_id == 58:
				hud._drawer_list.get_child(i).pressed.emit()
				break
		hud._drawer_close.pressed.emit()
		hud._tracks_btn.pressed.emit()
		hud._drawer_list.get_child(2).pressed.emit()
		hud._drawer_close.pressed.emit()
	hud._drive_btn.pressed.emit()
	hud._drawer_list.get_child(2).pressed.emit()
	var setup = hud._drawer_list.get_child(0)
	if second:
		setup.get_child(0).get_child(1).pressed.emit()
		setup.get_child(0).get_child(1).pressed.emit()
		setup.get_child(1).get_child(3).pressed.emit()
		setup.get_child(2).get_child(1).pressed.emit()
		setup.get_child(3).get_child(3).pressed.emit()
	setup.start_button.pressed.emit()
	await scene_changed
	await physics_frame


func _check_grids() -> void:
	var catalog := Field.Catalog.discover()
	var paths := {}
	for entry in catalog:
		paths[entry.catalog_id] = entry.model_path
	var grids := 0
	for entry in catalog:
		for level in preload("res://scripts/racing/race_pace.gd").LEVELS:
			for circuit in preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS:
				var ids := Field.opponent_ids(entry.catalog_id, 4, level, circuit.key)
				var seen := {}
				seen[entry.model_path] = true
				check(ids.size() == 4, "full starting grid")
				for id in ids:
					check(not seen.has(paths[id]), "duplicate car in grid for %d" % entry.catalog_id)
					seen[paths[id]] = true
				grids += 1
	print("Catalog grids checked=", grids)


func _run() -> void:
	_check_grids()
	GameSession.selected_vehicle_id = 69
	GameSession.selected_circuit_key = "fern_run"
	var records := GameSession.best_laps.duplicate(true)
	change_scene_to_file("res://scenes/main_screen.tscn")
	await scene_changed
	await _launch(false)
	var race = current_scene
	var director = race.director
	var field: Field = director.field
	check(field.laps == 3 and field.racers.size() == 5 and field.racers[1].driver is Field.Waypoint
		and field.racers[2].driver is Field.RacingLine and field.racers[1].driver.pace.level == 1, "mixed roster")
	check(race.anchor.spawn == director._track.get_node("Racing/Grid/Slot02").global_transform, "Medium starts P2")
	var models := {}
	for racer in field.racers:
		var path: String = racer.car.model.definition.model_path
		check(not models.has(path), "unique car model")
		models[path] = true
	Input.action_press("drive_throttle")
	for tick in 60:
		await physics_frame
	check(race.anchor.global_transform == race.anchor.spawn and field.elapsed == 0, "early start")
	race.submenu.open_menu()
	var left: float = director.countdown
	for tick in 8:
		await physics_frame
	check(left == director.countdown and paused, "countdown pause")
	Input.action_release("drive_throttle")
	race.submenu.resume_btn.pressed.emit()
	for tick in 130:
		await physics_frame
	check(field.elapsed > 0 and field.elapsed < 0.3, "release time")
	race.submenu.open_menu()
	var elapsed := field.elapsed
	var pose := field.racers[1].car.global_transform
	for tick in 8:
		await physics_frame
	check(field.elapsed == elapsed and field.racers[1].car.global_transform == pose, "race pause")
	race.submenu.restart_btn.pressed.emit()
	check(field.elapsed == 0 and director.countdown == 3.0, "restart countdown")
	for tick in 182:
		await physics_frame
	# Use a pilot instead of human input during the three full physical laps.
	race.set_physics_process(false)
	var pilot := Field.RacingLine.new(director.route)
	pilot.pace.configure("Impossible")
	for tick in 25000:
		await physics_frame
		if director.player_can_drive():
			pilot.step(race.anchor, DT)
		director.step(DT)
		if director.state == director.State.RESULTS:
			break
	race.set_physics_process(true)
	await physics_frame
	await physics_frame
	print("Race results player=", field.racers[0].finish, " total=", field.elapsed)
	check(race.overlay.results_visible and race.overlay._rows.size() == 5, "results visible")
	check(field.racers[0].tracker.lap_number == 4 and field.racers[0].tracker.best_time > 0, "three timed laps")
	check(absf(field.elapsed - field.racers[0].finish) <= DT, "results on finish tick")
	check(field.complete and not field.racers[0].projected, "actual player finish")
	for sound in race.feedback.sounds.values():
		check(not sound.playing, "sound after results")
	for i in field.standings.size():
		var entrant := field.standings[i]
		check(race.overlay._rows[i][3] == entrant.car.model.definition.display_name, "result car name")
		check(entrant.finish >= 0 and race.overlay._rows[i][2].begins_with("~") == entrant.projected, "marked totals")
		if entrant.projected:
			check(entrant.finish > field.elapsed, "estimated after player")
	check(GameSession.best_laps == records, "Time Trial records changed")
	race.overlay.retry_button.pressed.emit()
	check(not race.overlay.results_visible and field.elapsed == 0 and field.racers.size() == 5, "retry")
	for racer in field.racers:
		check(not racer.projected and racer.finish < 0 and racer.tracker.best_time < 0 and racer.car.collision_layer != 0, "retry clears racer")
	# Simulate the finish boundary to exercise navigation without repeating the long race.
	# Halfway through a three-lap race at 90 seconds projects a 180-second total.
	field.elapsed = 90.0
	field.racers[0].finish = 90.0
	field.racers[1].tracker.lap_number = 2
	field.racers[1].progress = director.route.total_length * 0.5
	field.finalize_results()
	check(is_equal_approx(field.racers[1].finish, 180.0) and field.racers[1].projected, "remaining distance forecast")
	director.restart()
	director.release_grid()
	field.racers[0].finish = 0.01
	field.racers[1].finish = 0.009
	await physics_frame
	await physics_frame
	check(race.overlay.results_visible and race.overlay._rank == 2, "preserve actual order")
	check(field.racers[1].finish == 0.009 and not field.racers[1].projected, "preserve actual time")
	check(field.racers[2].projected and field.racers[2].finish > field.elapsed, "waiting rival projected")
	race.overlay.garage_button.pressed.emit()
	await scene_changed
	await process_frame
	await _launch(true)
	race = current_scene
	field = race.director.field
	check(race.anchor.spawn == race.director._track.get_node("Racing/Grid/Slot01").global_transform, "Easy starts P1")
	check(race.director.vehicle_id == 58 and race.director.circuit_key == "saltwind", "changed car and track")
	check(field.laps == 1 and field.racers.size() == 2 and field.racers[1].driver is Field.RacingLine
		and field.racers[1].driver.pace.level == 0, "changed setup")
	race.submenu.open_menu()
	race.submenu.quit_race_btn.pressed.emit()
	check(race.submenu.confirm_quit_box.visible, "quit confirmation")
	race.submenu.confirm_quit()
	await scene_changed
	check(not paused and current_scene.has_node("HUD") and field.racers.is_empty(), "menu cleanup")
	current_scene.queue_free()
	await process_frame
	await create_timer(0.4).timeout
	print("Quick Race failures=", failures)
	quit(int(failures > 0))
