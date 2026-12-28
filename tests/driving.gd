# godot --headless --script tests/driving.gd [-- 58 69 71]
# ALPINE_LAPS=1 also drives the full circuit with the three reference cars.
extends SceneTree

const Controller = preload("res://scripts/driving/car_controller.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const DT := 1.0 / 60
var failed := {}
var checked := {}
var id: int
var car: Controller


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		failed[id] = true
		push_error("#%03d %s" % [id, reason])


func _run() -> void:
	var world = load("res://scenes/world/main_world.tscn").instantiate()
	root.add_child(world)
	var slot := world.get_node("Racing/Grid/Slot01") as Node3D
	var strip := StaticBody3D.new()
	var surface := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 8000)
	surface.shape = box
	strip.add_child(surface)
	strip.position = Vector3(0, 999.5, 0)
	root.add_child(strip)
	var wall := CollisionShape3D.new()
	var barrier := BoxShape3D.new()
	barrier.size = Vector3(140, 4, 0.15)
	wall.shape = barrier
	wall.position = Vector3(0, 2, -10)
	strip.add_child(wall)
	await physics_frame
	await physics_frame
	var selected := OS.get_cmdline_user_args()
	var entries := Catalog.discover()
	for entry in entries:
		id = entry.catalog_id
		if selected and not str(id) in selected:
			continue
		check(not checked.has(id), "duplicate")
		checked[id] = true
		car = Controller.new()
		root.add_child(car)
		car.global_transform = slot.global_transform
		var model = Loader.create(entry)
		if not car.mount(model):
			check(false, "mount")
			if model:
				model.free()
		else:
			await physics_frame
			_grid()
			_strip()
			if id in [58, 69, 71]:
				_top_speed()
			if id == 69:
				_wall()
			if OS.get_environment("ALPINE_LAPS") == "1" and id in [58, 69, 71]:
				await _lap(world.get_node("Circuit/Deck/Collision").shape.get_faces())
		var rid := car.get_instance_id()
		car.free()
		check(not is_instance_id_valid(rid), "cleanup")
		await process_frame
	check(checked.size() == (selected.size() if selected else 72), "catalog coverage")
	print("Driving checked ", checked.size(), " failed ", failed.keys())
	quit(0 if failed.is_empty() else 1)


func _grid() -> void:
	check(car.model.definition.catalog_id == id and car.get_node("BodyCollision").shape != null, "identity or collision")
	for i in 30:
		car.drive(DT, 0, 0, 0, false)
	check(car.contacts == 4 and car.global_position.distance_to(car.spawn.origin) < 0.15 and car.velocity.is_zero_approx(), "unstable spawn")
	for i in 55:
		car.drive(DT, 0, 1, 0, false)
	check((car.global_position - car.spawn.origin).dot(-car.spawn.basis.z) > 0.5 and car.gear > 0, "launch")
	for i in 10:
		car.drive(DT, 1, 1, 0, false)
	check(-car.global_basis.z.dot(car.spawn.basis.x) > 0.01, "right")
	for i in 32:
		car.drive(DT, -1, 0, 0, false)
	check(-car.global_basis.z.dot(car.spawn.basis.x) < 0, "left")
	for i in 120:
		car.drive(DT, 0, 0, 1, false)
	check(car.velocity.length() < 0.1 and car.gear == 0, "stop without reversing")
	car.drive(DT, 0, 0, 0, false)
	for i in 25:
		car.drive(DT, 0, 0, 1, false)
	check(car.gear == -1 and car.speed_kmh < -3, "reverse")
	car.recover()
	check(car.global_transform.is_equal_approx(car.spawn) and car.velocity.is_zero_approx() and car.gear == 0, "reset")


func _strip() -> void:
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1000, 3500))
	var ticks := 0
	while car.speed_kmh < 99.99 and ticks < 960:
		car.drive(DT, 0, 1, 0, false)
		ticks += 1
	var sprint := ticks * DT
	check(absf(sprint / car.stats.sprint_seconds - 1) <= 0.10, "0-100")
	car.velocity = Vector3.FORWARD * Controller.HUNDRED
	var start := car.global_position.z
	for i in 300:
		car.drive(DT, 0, 0, 1, false)
		if car.velocity.is_zero_approx():
			break
	var metres := start - car.global_position.z
	check(car.velocity.is_zero_approx() and absf(metres / car.stats.stopping_metres - 1) <= 0.1, "100-0")
	print("#%03d sprint %.3f s stop %.2f m" % [id, sprint, metres])
	# Full throttle used to overpower Space. A brief straight tap should
	# also work when the steering key arrives several frames later.
	for direction in [-1, 1]:
		car.reset_to_transform(Transform3D(Basis.IDENTITY, Vector3(0, 1000, 3500)))
		car.velocity = Vector3.FORWARD * 16
		car.throttle = 1.0
		for i in 12:
			car.drive(DT, 0, 1, 0, true)
		check(car.velocity.length() < 15 and absf(car.slip) < 0.1, "straight handbrake under throttle")
		car.drive(DT, 0, 1, 0, false)
		car.drive(DT, 0, 1, 0, false)
		for i in 18:
			car.drive(DT, direction, 1, 0, false)
		check(car.slip * direction < -3, "steer after Space")

		# A single physics tick of Space should carry a controlled arc for
		# two seconds on throttle, then unwind without another tap.
		car.reset_to_transform(Transform3D(Basis.IDENTITY, Vector3(0, 1000, 3500)))
		car.velocity = Vector3.FORWARD * 24
		for tick in 120:
			car.drive(DT, direction, 1, 0, tick == 0)
			if tick in [59, 89, 119]:
				var angle := rad_to_deg(atan2(-direction * car.slip, car.velocity.dot(-car.global_basis.z)))
				check(angle > 22 and angle < 39 and car.handbrake == 0, "sustained powerslide")
		check(car.velocity.length() > 20 and car.velocity.length() < 31, "controlled drift speed")
		for tick in 30:
			car.drive(DT, 0, 1, 0, false)
		check(absf(car.slip) < 1.5 and car._drift == 0, "straighten after powerslide")
	car.reset_to_transform(Transform3D(Basis.IDENTITY, Vector3(0, 1000, 3500)))
	if id in [58, 69, 71]:
		car.velocity = Vector3.FORWARD * 24
		for i in 24:
			car.drive(DT, 1, 0, 0, true)
		var peak := absf(car.slip)
		for i in 70:
			car.drive(DT, 0, 0, 0, false)
		print("Drift slip ", peak, " recovered ", car.slip, " exit ", car.speed_kmh)
		check(peak > 3 and absf(car.slip) < 0.5 and car.speed_kmh > 20, "drift")
		for direction in [-1, 1]:
			car.reset_to_transform(Transform3D(Basis.IDENTITY, Vector3(0, 1000, 3500)))
			car.velocity = Vector3.FORWARD * 24
			for i in 15:
				car.drive(DT, direction, 0, 0, true)
			for i in 12:
				car.drive(DT, direction, 0.5, 0, false)
			check(car.slip * direction < -5, "slide after handbrake tap")
			for i in 12:
				car.drive(DT, -direction, 0, 0, false)
			check(absf(car.slip) < 3, "countersteer catch")
			car.recover()
			check(car.slip == 0 and car._drift == 0, "clear drift on recovery")


func _lap(faces: PackedVector3Array) -> void:
	# Test-only steering fixture. Walk consecutive deck stations without teleporting.
	car.recover()
	var count := faces.size() / 24
	var station := 149
	var peak := 0.0
	var airborne := 0
	for tick in 24000:
		if tick % 60 == 0:
			await physics_frame
		var here := faces[station % count * 24 + 1]
		var ahead := faces[(station + 1) % count * 24 + 1]
		if car.global_position.distance_squared_to(ahead) < car.global_position.distance_squared_to(here):
			station += 1
		if station >= count + 157:
			print("Alpine lap #", id, " ticks ", tick, " peak offset ", peak, " airborne ticks ", airborne)
			return
		var offset := car.global_position.distance_to(here)
		peak = maxf(peak, offset)
		if offset > 9:
			break
		var target := car.to_local(faces[(station + 5) % count * 24 + 1])
		var turn := clampf(atan2(target.x, -target.z) * 3.0, -1, 1)
		car.drive(DT, turn, 0.5 if car.speed_kmh < 60 else 0.0, 0, false)
		if car.contacts < 2:
			airborne += 1
	check(false, "lap stopped at station %d, offset %.2f, speed %.2f" % [station, peak, car.speed_kmh])


func _wall() -> void:
	# Square, oblique and grazing impacts from both sides at full speed.
	for angle in [0.0, 0.65, -0.65, 1.26, -1.26]:
		car.global_transform = Transform3D(Basis(Vector3.UP, angle), Vector3(0, 1000, 0))
		car.velocity = -car.global_basis.z * 500 / 3.6
		var hits := []
		var record := func(strength): hits.append(strength)
		car.impacted.connect(record)
		var approach := car.velocity
		var outgoing := Vector3.ZERO
		for i in (22 if absf(angle) > 1.0 else 12):
			car.drive(DT, 0, 0, 0, false)
			if not hits.is_empty() and outgoing.is_zero_approx():
				outgoing = car.velocity
		car.impacted.disconnect(record)
		check(hits.size() == 1 and car.position.z > -10, "wall penetration or repeated impact")
		check(outgoing.z > 0.0 and outgoing.z <= 2.61, "bounded rebound")
		check(outgoing.length() < approach.length(), "energy loss")
		if absf(angle) > 1.0:
			check(absf(outgoing.x) > absf(approach.x) * 0.85, "grazing momentum")
		if angle != 0:
			check(absf(car.rotation.y) > absf(angle), "deflect away from wall")
		else:
			check(car.gear != -1, "rebound is not reverse")
		check(car.velocity.length() < 1 if angle == 0 else absf(car.position.x) > 9, "wall response")
		car.recover()

	# Hold throttle against the wall, then deliberately back out.
	car.reset_to_transform(Transform3D(Basis.IDENTITY, Vector3(0, 1000, 0)))
	for i in 100:
		car.drive(DT, 0, 1, 0, false)
	check(car.position.z > -10 and car.velocity.length() < 0.5, "pushing into wall")
	var stopped := car.position.z
	for i in 40:
		car.drive(DT, 0, 0, 1, false)
	check(car.position.z > stopped + 0.7 and car.gear == -1, "reverse away")
	car.recover()


func _top_speed() -> void:
	car.recover()
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1000, 3500))
	for tick in 2400:
		car.drive(DT, 0, 1, 0, false)
		if car.speed_kmh >= car.stats.top_speed_kmh - 0.01:
			break
	check(absf(car.speed_kmh - car.stats.top_speed_kmh) < 0.1, "top speed")
	check(car.gear == car.stats.gears and car.rpm <= car.redline, "transmission")
	print("Top speed ", car.speed_kmh, " gear ", car.gear)
