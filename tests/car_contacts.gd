# godot --headless --script tests/car_contacts.gd
extends SceneTree

const Controller = preload("res://scripts/driving/car_controller.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const DT := 1.0 / 60.0
var a := Controller.new()
var b := Controller.new()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	body.position = center
	root.add_child(body)


func _run() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(100, 1, 100))
	_box(Vector3(0, 2, -20.05), Vector3(100, 4, 0.1))
	root.add_child(a)
	root.add_child(b)
	for entry in Catalog.discover():
		if entry.catalog_id == 69:
			a.mount(Loader.create(entry))
			b.mount(Loader.create(entry))
			break
	if not a.model or not b.model:
		push_error("Cannot mount both Supra models")
		quit(1)
		return
	await physics_frame
	await physics_frame
	await _rear(0.0)
	await _rear(10.0)
	await _side()
	await _blocked_launch(0.0)
	await _blocked_launch(50.0)
	print("Car contact failures=", failures)
	quit(int(failures > 0))


func _rear(lead_speed: float) -> void:
	var length := a.model.body_bounds.size.z
	a.reset_to_transform(Transform3D(Basis.IDENTITY, Vector3.BACK * (length + 0.05)))
	b.reset_to_transform(Transform3D.IDENTITY)
	a.velocity = Vector3.FORWARD * 30.0
	b.velocity = Vector3.FORWARD * lead_speed
	await physics_frame
	a.drive(DT, 0, 0, 0, false)
	check(a.impact_surface == &"Vehicle" and b.impact_surface == &"Vehicle", "rear impact on both cars")
	check(a.velocity.is_equal_approx(b.velocity), "equal masses share normal speed")
	check(absf(-b.velocity.z - (30.0 + lead_speed) * 0.5) < 0.1, "rear momentum transfer")
	check(b.position == Vector3.ZERO, "other body must wait for its sweep")
	b.drive(DT, 0, 0, 0, false)
	check(b.position.z < 0 and a.position.z - b.position.z >= length - 0.01, "rear spacing")


func _side() -> void:
	var width := a.model.body_bounds.size.x
	a.reset_to_transform(Transform3D(Basis.IDENTITY, Vector3.LEFT * (width + 0.02)))
	b.reset_to_transform(Transform3D.IDENTITY)
	a.velocity = Vector3(6, 0, -20)
	b.velocity = Vector3.FORWARD * 20.0
	await physics_frame
	a.drive(DT, 0, 0, 0, false)
	b.drive(DT, 0, 0, 0, false)
	check(a.impact_surface == &"Vehicle" and b.velocity.x > 0, "side impulse")
	check(a.position.z < -0.30 and b.position.z < -0.30, "side contact preserves forward travel")
	check(b.position.x - a.position.x >= width - 0.01, "side spacing")


func _blocked_launch(speed: float) -> void:
	var bounds := a.model.body_bounds
	var lead := Vector3.FORWARD * (20.0 + bounds.position.z - 0.04)
	b.reset_to_transform(Transform3D(Basis.IDENTITY, lead))
	a.reset_to_transform(Transform3D(Basis.IDENTITY, lead + Vector3.BACK * (bounds.size.z + 2.0)))
	a.velocity = Vector3.FORWARD * speed
	for tick in 150:
		await physics_frame
		a.drive(DT, 0, 1, 0, false)
		b.drive(DT, 0, 0, 0, false)
		if (b.global_transform * bounds).position.z < -20.01 or a.position.z - b.position.z < bounds.size.z - 0.02:
			check(false, "blocked launch penetration on tick %d" % tick)
			break
	check(a.impact_surface == &"Vehicle", "launch reached obstruction")
	# A blocked car can retain one tick of throttle before the lead car sweeps the wall.
	var step_gain := Controller.HUNDRED / a.stats.sprint_seconds * DT
	check(a.velocity.length() <= step_gain + 0.01 and b.velocity.length() < 0.05, "no speed buildup at barrier")
