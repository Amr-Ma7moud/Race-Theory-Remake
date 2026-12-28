# godot --headless -s tests/barrier_contacts.gd
extends SceneTree

const DT := 1.0 / 60.0
const TRACKS = preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS
var failures := 0
var hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GameSession.selected_vehicle_id = 69
	for track in TRACKS:
		GameSession.selected_circuit_key = track.key
		var race = load("res://scenes/race.tscn").instantiate()
		root.add_child(race)
		race.set_physics_process(false)
		await physics_frame
		await physics_frame
		var car = race.anchor
		car.impacted.connect(func(_strength): hits += 1)
		_check_wall_drag(car)
		var route = race.director.route
		var tested := 0
		var times := PackedInt64Array()
		for station in range(0, route.size(), 100):
			for side in [-1, 1]:
				var up: Vector3 = route.ups[station]
				var right: Vector3 = route.rights[station] * side
				var origin: Vector3 = route.points[station] + up * 0.6
				var query := PhysicsRayQueryParameters3D.create(origin, origin + right * 13, 1, [car.get_rid()])
				var hit := root.world_3d.direct_space_state.intersect_ray(query)
				if not hit or hit.collider.get_child(hit.shape).name != &"Rails":
					continue
				tested += 1
				hits = 0
				car.reset_to_transform(Transform3D(Basis.looking_at(right, up), origin - up * 0.55))
				car.velocity = right * 45.0
				race.camera.snap()
				for i in 45:
					car.drive(DT, 0, 0, 0, false)
					race.camera.update_view(DT, false)
					if (car.position - hit.position).dot(right) > 0 or car.velocity.length() > 46:
						failures += 1
						push_error("%s station %d side %d crossed rail or gained speed" % [track.key, station, side])
						break
				if hits == 0 or car.impact_surface != &"Rails" or car.velocity.length() > 5.0:
					failures += 1
					push_error("%s station %d side %d hits %d surface %s speed %.2f" % [
						track.key, station, side, hits, car.impact_surface, car.velocity.length()])
				# Scrape the rail under power, then steer out. A blocked sweep
				# used to leave the speedometer racing while the car stood still.
				var heading: Vector3 = (route.forwards[station] + right * 0.32).normalized()
				var start: Vector3 = hit.position - up * 0.55 - right * 2.4
				car.reset_to_transform(Transform3D(Basis.looking_at(heading, up), start))
				car.velocity = heading * 35.0
				race.camera.snap()
				var stalled := 0
				for tick in 100:
					var previous: Vector3 = car.position
					var began := Time.get_ticks_usec()
					car.drive(DT, side if tick < 45 else -side, 1, 0, false)
					times.append(Time.get_ticks_usec() - began)
					race.feedback.update_feedback(DT)
					race.camera.update_view(DT, false)
					if car.velocity.length() > 3 and previous.distance_to(car.position) < 0.01:
						stalled += 1
					else:
						stalled = 0
					if stalled >= 3 or not car.position.is_finite():
						failures += 1
						push_error("%s stalled at %d side %d" % [track.key, station, side])
						break
		if not times.is_empty():
			times.sort()
			print(track.key, " scrape ticks ", times.size(), " p99 us ", times[floori(times.size() * 0.99)], " max us ", times[-1])
		if tested == 0:
			failures += 1
		print(track.key, " rail tests ", tested, " cumulative failures ", failures)
		race.free()
		await process_frame
	await create_timer(0.35).timeout
	quit(int(failures > 0))

func _check_wall_drag(car) -> void:
	car.reset_to_transform(car.spawn)
	car.velocity = Vector3.FORWARD * 60.0
	car._apply_wall_drag(1.5, DT)
	if not is_equal_approx(car.velocity.length(), 60.0):
		failures += 1
		push_error("Brief rail brush should not cause additional speed loss")
	for tick in 30:
		car._apply_wall_drag(1.5, DT)
	if car.velocity.length() >= 35.0:
		failures += 1
		push_error("Continuous rail contact must scrub speed")
	car.reset_to_transform(car.spawn)
	car.velocity = Vector3.FORWARD * 60.0
	car._apply_wall_drag(1.5, DT)
	if not is_equal_approx(car.velocity.length(), 60.0):
		failures += 1
		push_error("Reset must clear wall contact history")
	car._apply_wall_drag(14.0, DT)
	if car.velocity.length() < 22.0 or car.velocity.length() >= 24.0 or car.velocity.z >= 0:
		failures += 1
		push_error("An isolated hard hit must preserve 22–24 m/s from 60 m/s without reversing travel")
	for tick in 103:
		car._apply_wall_drag(-1.0, DT)
	if car._wall_recovery > 0.0:
		failures += 1
		push_error("Isolated hit must release acceleration within 1.7 seconds")
