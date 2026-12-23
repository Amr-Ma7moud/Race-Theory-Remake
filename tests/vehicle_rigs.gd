extends SceneTree

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var checked := 0
	var selected := OS.get_cmdline_user_args()
	for entry in Catalog.discover():
		if selected and not str(entry.catalog_id) in selected:
			continue
		var car = Loader.create(entry)
		root.add_child(car)
		if car.wheels.size() != 4:
			push_error("Missing pivots %d" % entry.catalog_id)
			quit(1)
			return
		var proxy = car.create_body_proxy()
		assert(proxy != null and proxy.shape.size.z > 3.0)
		proxy.free()
		for wheel in car.wheels:
			var start: Transform3D = wheel.rotor.global_transform
			var fixed := wheel.find_child("Carrier*", false, false) as Node3D
			var stationary: Basis = fixed.basis if fixed else Basis.IDENTITY
			assert(wheel.radius_m > 0.2 and wheel.radius_m < 0.5)
			assert(absf(wheel.position.y - wheel.radius_m) < 0.04)
			assert((wheel.position.z < 0.0) == wheel.front)
			assert((wheel.position.x < 0.0) == wheel.name.ends_with("L"))
			wheel.pose(0.2, PI * wheel.radius_m / 2.0, 0.025)
			assert(is_equal_approx(wheel.rotation.y, 0.2 if wheel.front else 0.0))
			assert(wheel.rotor.global_position.is_equal_approx(start.origin + Vector3.UP * 0.025))
			assert(wheel.rotor.basis.is_equal_approx(Basis(Vector3.RIGHT, -PI / 2.0) * start.basis))
			if fixed:
				assert(fixed.basis.is_equal_approx(stationary))
			wheel.reset()
			assert(wheel.rotor.global_transform.is_equal_approx(start))
		print("PASS ", entry.catalog_id)
		car.free()
		checked += 1
	assert(checked == (selected.size() if selected else 70))
	print("Verified ", checked, " cars")
	quit()
