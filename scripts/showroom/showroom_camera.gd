extends Camera3D

var _bounds := AABB()
var _rear := false


func _ready() -> void:
	get_viewport().size_changed.connect(_frame)


func _visible_bounds(vehicle: Node3D) -> AABB:
	var combined := AABB()
	for mesh in vehicle.find_children("*", "MeshInstance3D", true, false):
		if not mesh.mesh or not mesh.is_visible_in_tree():
			continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		combined = combined.merge(box) if combined.has_surface() else box
	return combined


func focus(vehicle: Node3D) -> bool:
	var combined := _visible_bounds(vehicle)
	# Frame the full travel once so the camera stays still as the panels move.
	if vehicle.panels:
		for fraction in [0.25, 0.5, 0.75, 1.0]:
			vehicle.panels.sample(fraction)
			combined = combined.merge(_visible_bounds(vehicle))
		vehicle.panels.sample(0.0)
	if not combined.has_surface():
		return false
	_bounds = combined
	_frame()
	return true


func reverse_view() -> void:
	_rear = not _rear
	_frame()


func _frame() -> void:
	var size := get_viewport().get_visible_rect().size
	if not _bounds.has_surface() or size.x <= 0 or size.y <= 0:
		return
	var direction := Vector3(5, 1.6, -5.6)
	if _rear:
		direction = Vector3(-5, 1.6, 5.6)
	var target := _bounds.get_center()
	var axes := Basis.looking_at(-direction.normalized(), Vector3.UP)
	var half_height := tan(deg_to_rad(fov * 0.5))
	var half_width := half_height * size.aspect()
	var distance := 0.0
	# Fit all eight corners in camera space, accounting for each corner's depth.
	for i in 8:
		var point := axes.transposed() * (_bounds.get_endpoint(i) - target)
		var extent := maxf(absf(point.x) / half_width, absf(point.y) / half_height)
		distance = maxf(distance, point.z + maxf(near * 2.0, extent * 1.12))
	global_transform = Transform3D(axes, target + axes.z * distance)
