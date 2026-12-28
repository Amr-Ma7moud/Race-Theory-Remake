# godot --headless --script tests/lap_tracker.gd
extends SceneTree

const CircuitRoute = preload("res://scripts/racing/circuit_route.gd")
const LapTracker = preload("res://scripts/racing/lap_tracker.gd")
const CIRCUITS = preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS
const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _run() -> void:
	GameSession.clear_records()
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE
	GameSession.selected_vehicle_id = 0
	GameSession.selected_circuit_key = ""

	# 1. Validate route extraction, closure, direction and lap logic on all four circuits.
	for circuit in CIRCUITS:
		var world: Node3D = load(circuit["scene"]).instantiate()
		root.add_child(world)
		var route = CircuitRoute.from_world(world)
		check(route.is_valid, "%s route invalid: %s" % [circuit["key"], route.error])
		if route.is_valid:
			check(route.distances[0] == 0.0, "%s finish distance != 0" % circuit["key"])
			check(route.total_length > 1000.0, "%s length too short" % circuit["key"])
			check(route.points.size() > 1000, "%s not full resolution" % circuit["key"])
			var finish := world.get_node("Racing/StartFinish") as Node3D
			var slot := world.get_node("Racing/Grid/Slot01") as Node3D
			check(route.points[0].distance_to(finish.global_position) < 1.0,
				"%s station 0 far from StartFinish" % circuit["key"])
			check(route.forwards[0].dot(-finish.global_basis.z.normalized()) > 0.9,
				"%s start direction mismatch" % circuit["key"])
			var slot_idx: int = route.find_nearest_station(slot.global_position)
			check(route.forwards[slot_idx].dot(-slot.global_basis.z.normalized()) > 0.9,
				"%s slot direction mismatch" % circuit["key"])
			_test_tracker_on_route(circuit["key"], route)
		world.free()
		await process_frame

	# 2. Validate invalid-route detection and Free Drive fallback.
	await _test_invalid_routes()

	# 3. Validate live race scene integration: Free Drive, Time Trial, pause, recovery, restart, PB isolation.
	await _test_live_modes()

	GameSession.clear_records()
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE
	GameSession.selected_vehicle_id = 0
	GameSession.selected_circuit_key = ""

	print("Lap tracker tests complete, failures=", failures)
	quit(0 if failures == 0 else 1)


func _test_tracker_on_route(key: String, route) -> void:
	var tracker = LapTracker.new(route)
	check(tracker.gates.size() >= 12, "%s expected >=12 gates, got %d" % [key, tracker.gates.size()])
	check(tracker.sector_end_gates[0] > 0 and tracker.sector_end_gates[1] > tracker.sector_end_gates[0],
		"%s invalid sector boundary gates" % key)
	for i in tracker.gates.size():
		var g: Dictionary = tracker.gates[i]
		check(float(g["left_width"]) >= 5.0 and float(g["right_width"]) >= 5.0,
			"%s gate %d too narrow" % [key, i])
		if i > 0:
			check(float(g["distance"]) > float(tracker.gates[i - 1]["distance"]),
				"%s gates not ordered at %d" % [key, i])

	var events := {
		"started": 0,
		"completed": [],
		"sectors": [],
		"invalid": [],
		"wrong_way": [],
	}
	tracker.lap_started.connect(func(_n): events["started"] += 1)
	tracker.lap_completed.connect(func(n, t, imp, prev, secs):
		events["completed"].append({"lap": n, "time": t, "improved": imp, "prev": prev, "sectors": secs}))
	tracker.sector_completed.connect(func(idx, t, d):
		events["sectors"].append({"idx": idx, "time": t, "delta": d}))
	tracker.attempt_invalidated.connect(func(reason): events["invalid"].append(reason))
	tracker.wrong_way_changed.connect(func(active): events["wrong_way"].append(active))

	# First crossing with known sub-tick interpolation:
	# Tick 0 at -1.0m, Tick 1 moves +4.0m to +3.0m -> crosses at u = 0.25 of tick 1 (t = 1*DT + 0.25*DT).
	var fin: Dictionary = tracker.gates[0]
	var f_pos: Vector3 = fin["position"]
	var f_fwd: Vector3 = fin["forward"]
	tracker.step(f_pos - f_fwd * 1.0, f_fwd, f_fwd * 240.0, DT)
	check(tracker.state == LapTracker.State.WAITING and tracker.get_current_elapsed() < 0.0,
		"%s should wait behind finish" % key)
	tracker.step(f_pos + f_fwd * 0.2, f_fwd, f_fwd * 72.0, DT)
	var expected_start := DT + (1.0 / 1.2) * DT
	check(tracker.state == LapTracker.State.RUNNING and events["started"] == 1,
		"%s failed first forward start" % key)
	check(absf(tracker.lap_start_time - expected_start) < 0.0005,
		"%s sub-tick interpolation off: got %.6f want %.6f" % [key, tracker.lap_start_time, expected_start])

	# Stationary and micro-oscillation on the finish line must not duplicate or invalidate.
	tracker.step(f_pos + f_fwd * 0.2, f_fwd, Vector3.ZERO, DT)
	tracker.step(f_pos - f_fwd * 0.2, f_fwd, -f_fwd * 2.0, DT)
	tracker.step(f_pos + f_fwd * 0.25, f_fwd, f_fwd * 2.0, DT)
	tracker.step(f_pos, f_fwd, Vector3.ZERO, DT)
	check(events["started"] == 1 and events["completed"].is_empty() and events["invalid"].is_empty(),
		"%s finish oscillation was not suppressed" % key)

	# Reverse crossing beyond hysteresis margin invalidates current attempt.
	tracker.step(f_pos + f_fwd * 2.0, f_fwd, f_fwd * 10.0, DT)
	tracker.step(f_pos - f_fwd * 2.0, f_fwd, -f_fwd * 10.0, DT)
	check(tracker.state == LapTracker.State.INVALID and events["invalid"].size() == 1,
		"%s reverse crossing did not invalidate" % key)
	check(String(events["invalid"][0]).contains("Reverse"),
		"%s wrong reverse reason: %s" % [key, events["invalid"][0]])

	# Next forward crossing restarts cleanly; drive reverse crossing while WAITING on fresh tracker.
	var wait_tracker = LapTracker.new(route)
	wait_tracker.step(f_pos + f_fwd * 3.0, f_fwd, -f_fwd * 10.0, DT)
	wait_tracker.step(f_pos - f_fwd * 3.0, f_fwd, -f_fwd * 10.0, DT)
	check(wait_tracker.state == LapTracker.State.WAITING,
		"%s reverse crossing while waiting started clock" % key)

	# Two consecutive valid laps with synthetic known step speed.
	# Lap 1: drive every gate at speed_1 -> longer time; Lap 2: faster speed_2 -> beats PB.
	tracker.reset_attempt()
	events["started"] = 0
	events["completed"].clear()
	events["sectors"].clear()
	events["invalid"].clear()

	var speed_1 := 50.0 # m/s (180 km/h)
	_drive_synthetic_lap(tracker, route, speed_1, DT, true)
	check(events["completed"].size() == 1, "%s lap 1 did not complete" % key)
	var lap1: Dictionary = events["completed"][0]
	var expected_lap1: float = route.total_length / speed_1
	check(lap1["improved"] and absf(float(lap1["time"]) - expected_lap1) <= DT,
		"%s lap 1 time mismatch: got %.4f want %.4f" % [key, lap1["time"], expected_lap1])
	check(events["sectors"].size() == 2 and events["sectors"][0]["delta"] == null,
		"%s lap 1 sectors unexpected" % key)

	var speed_2 := 62.5 # m/s (225 km/h) — faster than lap 1
	_drive_synthetic_lap(tracker, route, speed_2, DT, false)
	check(events["completed"].size() == 2, "%s lap 2 did not complete" % key)
	var lap2: Dictionary = events["completed"][1]
	var expected_lap2: float = route.total_length / speed_2
	check(lap2["improved"] and float(lap2["time"]) < float(lap1["time"]),
		"%s lap 2 did not beat lap 1" % key)
	check(absf(float(lap2["time"]) - expected_lap2) <= DT,
		"%s lap 2 time mismatch: got %.4f want %.4f" % [key, lap2["time"], expected_lap2])
	check(tracker.last_delta != null and float(tracker.last_delta) < 0.0,
		"%s lap 2 negative delta missing" % key)
	check(events["sectors"].size() == 4 and float(events["sectors"][2]["delta"]) < 0.0,
		"%s lap 2 sector delta should be negative" % key)

	# Missed gate / shortcut detour around gate 1 must invalidate immediately and refuse to record a best time.
	var prev_best: float = tracker.best_time
	var g1_skip: Dictionary = tracker.gates[1]
	var g2: Dictionary = tracker.gates[2]
	var detour: Vector3 = (g1_skip["position"] as Vector3) + (g1_skip["right"] as Vector3) * (float(g1_skip["right_width"]) + 30.0)
	tracker.step(detour, g1_skip["forward"], (g1_skip["forward"] as Vector3) * 40.0, DT)
	tracker.step((g2["position"] as Vector3) - (g2["forward"] as Vector3) * 2.0, g2["forward"], (g2["forward"] as Vector3) * 40.0, DT)
	tracker.step((g2["position"] as Vector3) + (g2["forward"] as Vector3) * 2.0, g2["forward"], (g2["forward"] as Vector3) * 40.0, DT)
	check(tracker.state == LapTracker.State.INVALID and events["invalid"].size() == 1,
		"%s skipped gate did not invalidate" % key)
	check(is_equal_approx(tracker.best_time, prev_best), "%s invalid attempt modified PB" % key)

	tracker.on_recovered()
	check(tracker.state == LapTracker.State.INVALID, "%s recovery cleared a missed gate" % key)

	# Recovery while behind gate 1 must NOT jump ahead to gate 5 even if car teleported near gate 5.
	tracker.reset_attempt()
	tracker.step(f_pos - f_fwd * 5.0, f_fwd, f_fwd * 50.0, DT)
	tracker.step(f_pos + f_fwd * 5.0, f_fwd, f_fwd * 50.0, DT)
	check(tracker.next_gate == 1, "%s expected next_gate == 1" % key)
	var gate5: Dictionary = tracker.gates[5]
	var rec_station: int = tracker.get_recovery_station()
	var rec_dist: float = route.distance_at_station(rec_station)
	check(rec_dist < float(tracker.gates[1]["distance"]) and rec_dist < float(gate5["distance"]),
		"%s recovery jumped ahead of next_gate" % key)
	check(rec_dist <= 5.0, "%s recovery advanced the car toward gate 1" % key)
	var elapsed: float = tracker.get_current_elapsed()
	tracker.on_recovered()
	check(tracker.state == LapTracker.State.RUNNING and tracker.lap_valid and is_equal_approx(tracker.get_current_elapsed(), elapsed + LapTracker.RECOVERY_PENALTY),
		"%s recovery should keep timing with a penalty" % key)
	# First step after recovery must NOT count a teleport crossing through gate 1.
	var g1: Dictionary = tracker.gates[1]
	tracker.step((g1["position"] as Vector3) + (g1["forward"] as Vector3) * 4.0, g1["forward"], Vector3.ZERO, DT)
	check(tracker.next_gate == 1, "%s teleport after recovery crossed gate 1" % key)

	# Two recoveries must count exactly once each in the lap and sector total.
	tracker.on_recovered()
	tracker.set_personal_best(-1.0)
	_drive_synthetic_lap(tracker, route, speed_2, DT, false)
	var expected: float = elapsed + DT + expected_lap2 + 2 * LapTracker.RECOVERY_PENALTY # Includes the teleport sample above.
	check(events["completed"].size() == 3 and absf(tracker.best_time - expected) <= DT,
		"%s recovered lap did not count with both penalties" % key)
	var splits: PackedFloat32Array = tracker.best_sectors
	check(splits.size() == 3 and absf(splits[0] + splits[1] + splits[2] - expected) <= DT,
		"%s recovered sector total mismatch" % key)

	# High-speed crossing (150 m single tick across finish line) must still trigger.
	tracker.reset_attempt()
	tracker.step(f_pos - f_fwd * 75.0, f_fwd, f_fwd * 9000.0, DT)
	tracker.step(f_pos + f_fwd * 75.0, f_fwd, f_fwd * 9000.0, DT)
	check(tracker.state == LapTracker.State.RUNNING, "%s high-speed crossing missed finish" % key)
	check(absf(tracker.lap_start_time - (DT + 0.5 * DT)) < 0.001,
		"%s high-speed crossing timestamp off" % key)

	# Sustained reverse travel triggers wrong_way and correcting clears it.
	var ww_events: Array = []
	var ww_tracker = LapTracker.new(route)
	ww_tracker.wrong_way_changed.connect(func(active): ww_events.append(active))
	var mid: Dictionary = route.sample_at_distance(route.total_length * 0.5)
	var m_pos: Vector3 = mid["position"]
	var m_fwd: Vector3 = mid["forward"]
	for i in 60:
		ww_tracker.step(m_pos - m_fwd * i * 0.2, m_fwd, -m_fwd * 12.0, DT)
	check(ww_tracker.wrong_way and ww_events == [true], "%s wrong_way did not trigger" % key)
	for i in 10:
		ww_tracker.step(m_pos + m_fwd * i * 0.2, m_fwd, m_fwd * 12.0, DT)
	check(not ww_tracker.wrong_way and ww_events == [true, false], "%s wrong_way did not clear" % key)


func _drive_synthetic_lap(tracker, route, speed_mps: float, dt: float, start_behind: bool) -> void:
	var total: float = route.total_length
	var step_m := speed_mps * dt
	var d := -5.0 if start_behind else 0.0
	if start_behind:
		var s0: Dictionary = route.sample_at_distance(total + d)
		tracker.step(s0["position"], s0["forward"], (s0["forward"] as Vector3) * speed_mps, dt)
	var end_d := total + 5.0
	while d < end_d:
		d += step_m
		var sample: Dictionary = route.sample_at_distance(d)
		tracker.step(sample["position"], sample["forward"], (sample["forward"] as Vector3) * speed_mps, dt)
		if d >= total and tracker.state == LapTracker.State.RUNNING and tracker.next_gate == 1 and tracker.lap_start_time > 0.0 and not start_behind:
			break
		if start_behind and d >= total and tracker.lap_number >= 2:
			break


func _test_invalid_routes() -> void:
	# Missing deck node.
	var empty := Node3D.new()
	root.add_child(empty)
	var r0 = CircuitRoute.from_world(empty)
	check(not r0.is_valid and not r0.error.is_empty(), "empty world should be invalid")
	empty.free()

	# Bad vertex count (not divisible by 24).
	var bad_world := Node3D.new()
	var circuit_node := Node3D.new()
	circuit_node.name = "Circuit"
	var deck_body := StaticBody3D.new()
	deck_body.name = "Deck"
	var col := CollisionShape3D.new()
	col.name = "Collision"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.FORWARD]))
	col.shape = shape
	deck_body.add_child(col)
	circuit_node.add_child(deck_body)
	bad_world.add_child(circuit_node)
	var racing := Node3D.new()
	racing.name = "Racing"
	var fin := Marker3D.new()
	fin.name = "StartFinish"
	racing.add_child(fin)
	bad_world.add_child(racing)
	root.add_child(bad_world)
	var r1 = CircuitRoute.from_world(bad_world)
	check(not r1.is_valid and r1.error.contains("layout"), "bad vertex count should fail: " + r1.error)
	bad_world.free()

	# Reversed StartFinish direction on a real world must fail validation and fall back to Free Drive.
	var fern: Node3D = load(CIRCUITS[0]["scene"]).instantiate()
	root.add_child(fern)
	var finish := fern.get_node("Racing/StartFinish") as Node3D
	finish.rotate_y(PI)
	var r2 = CircuitRoute.from_world(fern)
	check(not r2.is_valid and r2.error.contains("direction"), "reversed StartFinish should fail: " + r2.error)
	var Director = preload("res://scripts/racing/race_director.gd")
	var dummy_car := CharacterBody3D.new()
	dummy_car.set_script(preload("res://scripts/driving/car_controller.gd"))
	var dummy_hud := Control.new()
	dummy_hud.set_script(preload("res://scripts/ui/speed_hud.gd"))
	var fallback_dir = Director.new()
	root.add_child(dummy_car)
	root.add_child(dummy_hud)
	root.add_child(fallback_dir)
	fallback_dir.setup(GameSession.Mode.TIME_TRIAL, "fern_run", 69, fern, dummy_car, null, null, dummy_hud, null)
	check(fallback_dir.mode == GameSession.Mode.FREE_DRIVE and fallback_dir.tracker == null,
		"invalid route did not fall back to Free Drive")
	check(not fallback_dir.timing_disabled_reason.is_empty() and dummy_hud.notice.contains("TIMING DISABLED"),
		"invalid route did not explain why timing is disabled")
	fallback_dir.cleanup()
	fallback_dir.free()
	dummy_hud.free()
	dummy_car.free()
	fern.free()


func _test_live_modes() -> void:
	# Free Drive: no lap timer, no record writes.
	GameSession.clear_records()
	GameSession.selected_mode = GameSession.Mode.FREE_DRIVE
	GameSession.selected_circuit_key = "fern_run"
	GameSession.selected_vehicle_id = 69
	var free_race = load("res://scenes/race.tscn").instantiate()
	root.add_child(free_race)
	await physics_frame
	await physics_frame
	check(free_race.director.mode == GameSession.Mode.FREE_DRIVE, "expected Free Drive")
	check(free_race.director.tracker == null, "Free Drive should have no tracker")
	check(free_race.display.elapsed < 0.0 and free_race.display.status_text.is_empty(),
		"Free Drive HUD timer should remain hidden")
	free_race.free()
	await process_frame

	# Time Trial: waiting state, pause freezes clock, recovery adds time and stays behind gate,
	# restart returns to Slot01/READY and preserves personal best.
	GameSession.clear_records()
	GameSession.selected_mode = GameSession.Mode.TIME_TRIAL
	GameSession.selected_circuit_key = "fern_run"
	GameSession.selected_vehicle_id = 69
	GameSession.record_best_lap("fern_run", 69, 95.0, PackedFloat32Array([31.0, 32.0, 32.0]))
	var tt_race = load("res://scenes/race.tscn").instantiate()
	root.add_child(tt_race)
	await physics_frame
	await physics_frame
	var car = tt_race.anchor
	var dir = tt_race.director
	var hud = tt_race.display
	var submenu = tt_race.submenu
	check(dir.mode == GameSession.Mode.TIME_TRIAL and dir.tracker != null, "expected Time Trial tracker")
	check(dir.tracker.state == LapTracker.State.WAITING, "expected WAITING on grid")
	check(hud.status_text == "READY" and hud.elapsed < 0.0 and is_equal_approx(hud.best, 95.0),
		"expected READY waiting HUD with PB 95.0")

	# Launch car across finish line.
	Input.action_press("drive_throttle")
	for i in 120:
		await physics_frame
		if dir.tracker.state == LapTracker.State.RUNNING:
			break
	Input.action_release("drive_throttle")
	check(dir.tracker.state == LapTracker.State.RUNNING, "car did not cross finish to start Time Trial")
	var t_before_pause: float = dir.tracker.sim_time
	var elapsed_before_pause: float = hud.elapsed

	# Pause freezes physics clock.
	submenu.open_menu()
	check(paused, "submenu did not pause tree")
	for i in 15:
		await physics_frame
	check(is_equal_approx(dir.tracker.sim_time, t_before_pause), "sim_time advanced while paused")
	check(is_equal_approx(hud.elapsed, elapsed_before_pause), "HUD elapsed advanced while paused")

	# Resume keeps running.
	submenu.resume_btn.pressed.emit()
	await physics_frame
	await physics_frame
	check(not paused and dir.tracker.sim_time > t_before_pause, "clock did not resume")

	# Teleport far past finish (near gate 5) and trigger recovery -> must stay behind gate 1 and keep timing.
	var gate5: Dictionary = dir.tracker.gates[5]
	car.global_transform = Transform3D(Basis.looking_at(gate5["forward"], gate5["up"]), gate5["position"])
	var before_recovery: float = dir.tracker.get_current_elapsed()
	Input.action_press("drive_recover")
	await physics_frame
	Input.action_release("drive_recover")
	await physics_frame
	var g1: Dictionary = dir.tracker.gates[1]
	var behind_g1: float = (car.global_position - (g1["position"] as Vector3)).dot(g1["forward"] as Vector3)
	check(behind_g1 < -1.0, "live recovery jumped past next required gate (behind=%.2f)" % behind_g1)
	check(dir.tracker.state == LapTracker.State.RUNNING and dir.tracker.lap_valid, "live recovery invalidated attempt")
	check(hud.status_text.is_empty() and hud.notice.contains("+1.5") and hud.elapsed >= before_recovery + 1.5, "HUD missing recovery penalty")

	# Restart from pause menu resets car to Slot01, clock to 0, tracker to WAITING, preserves PB.
	submenu.open_menu()
	submenu.restart_btn.pressed.emit()
	await physics_frame
	await physics_frame
	check(not paused and not submenu.visible, "restart left game paused")
	check(car.global_position.distance_to(car.spawn.origin) < 0.15, "restart did not return car to Slot01")
	check(car.velocity.is_zero_approx() and car.gear == 0, "restart did not stop car")
	check(dir.tracker.state == LapTracker.State.WAITING and dir.tracker.lap_number == 0 and dir.tracker.get_current_elapsed() < 0.0 and dir.tracker.sim_time < 0.1,
		"restart did not reset tracker")
	check(is_equal_approx(dir.tracker.best_time, 95.0), "restart lost personal best")
	check(hud.status_text == "READY" and hud.elapsed < 0.0, "HUD not READY after restart")

	# Drive through real gates and verify the director dirties the profile on each finish.
	var store = root.get_node("ProfileStore")
	const PATH := "user://lap_tracker_test.json"
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(PATH + suffix):
			DirAccess.remove_absolute(PATH + suffix)
	store.open_profile(PATH)
	dir.tracker.set_personal_best(-1.0)
	dir.tracker.reset_attempt()
	_drive_synthetic_lap(dir.tracker, dir.route, 62.5, DT, true)
	store.flush()
	var best := GameSession.get_best_lap("fern_run", 69)
	check(best > 0 and FileAccess.file_exists(PATH), "first valid lap not saved")
	_drive_synthetic_lap(dir.tracker, dir.route, 50.0, DT, false)
	store.flush()
	dir.tracker._invalidate("Missed checkpoint")
	check(not store._dirty, "invalid lap requested a save")
	store.open_profile(PATH)
	var rec := GameSession.get_best_record("fern_run", 69)
	check(rec.get("count") == 2 and rec.recent.back() > best, "slower lap not saved")
	check(is_equal_approx(rec.time, best) and rec.sectors == dir.tracker.best_sectors,
		"best lap or sectors changed after reload")
	tt_race.free()
	await create_timer(0.35).timeout # Let the audio thread release race playback.
	await process_frame
