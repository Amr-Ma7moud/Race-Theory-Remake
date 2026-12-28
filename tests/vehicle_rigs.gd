extends SceneTree

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var checked := 0
	var vertices := 0
	var shadow_vertices := 0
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
		var avg_foot := 0.0
		for wheel in car.wheels:
			avg_foot += wheel.position.y - wheel.radius_m
		avg_foot *= 0.25
		assert(proxy.position.y - proxy.shape.size.y * 0.5 >= avg_foot + car.MIN_PROXY_CLEARANCE - 0.0001)
		assert(is_equal_approx(proxy.position.y + proxy.shape.size.y * 0.5, car.body_bounds.end.y))
		proxy.free()
		var hull = car.create_body_hull()
		assert(hull and hull.shape is ConvexPolygonShape3D and not hull.get_parent())
		var points: PackedVector3Array = hull.shape.points
		assert(points.size() >= 4 and points.size() <= 98)
		var bounds := AABB(points[0], Vector3.ZERO)
		for point in points:
			assert(point.is_finite())
			bounds = bounds.expand(point)
		assert(bounds.has_volume() and bounds.size.z > 3 and bounds.size.z < 6)
		assert(bounds.position.y > -0.01 and bounds.size.x > 1.0)
		hull.free()
		var total := 0
		var shadows := 0
		for instance in car.find_children("*", "MeshInstance3D", true, false):
			var mesh := instance.mesh as ArrayMesh
			assert(mesh.shadow_mesh != null)
			for i in mesh.get_surface_count():
				total += mesh.surface_get_array_len(i)
				shadows += mesh.shadow_mesh.surface_get_array_len(i)
		assert(shadows > 0 and shadows <= total)
		vertices += total
		shadow_vertices += shadows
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
	assert(checked == (selected.size() if selected else 72))
	print("Vertices ", vertices, " shadow vertices ", shadow_vertices)
	print("Verified ", checked, " cars")
	quit()
