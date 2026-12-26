extends Camera3D

var _yaw := 0.0
var _pitch := 0.0
var _zoom := 1.0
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
	_reset_orbit()


func _reset_orbit() -> void:
	_yaw = 0.0
	_pitch = 0.0
	_zoom = 1.0
	_frame()


func _frame() -> void:
	var size := get_viewport().get_visible_rect().size
	if not _bounds.has_surface() or size.x <= 0 or size.y <= 0:
		return
	var direction := Vector3(5, 1.25, -5.6)
	if _rear:
		direction = Vector3(-5, 1.25, 5.6)
	var target := _bounds.get_center()
	var axes := Basis.looking_at(-direction.normalized(), Vector3.UP)
	var half_height := tan(deg_to_rad(fov * 0.5))
	var half_width := half_height * size.aspect()
	var distance := 0.0
	# Fit all eight corners in camera space, accounting for each corner's depth.
	for i in 8:
		var point := axes.transposed() * (_bounds.get_endpoint(i) - target)
		var extent := maxf(absf(point.x) / half_width, absf(point.y) / half_height)
		distance = maxf(distance, point.z + maxf(near * 2.0, extent * 1.32))
	# Keep the orbit radius constant while dragging, even end-on.
	distance = maxf(distance * _zoom, _bounds.size.length() * 0.5 + near * 2.0)
	# Leave a little more room below the wheels for the specifications strip.
	v_offset = -distance * half_height * 0.075
	var elevation := asin(axes.z.y)
	var lowest := asin(clampf((0.12 - v_offset - target.y) / distance, -1.0, 1.0))
	_pitch = clampf(_pitch, lowest - elevation, deg_to_rad(89.9) - elevation)
	axes = axes.rotated(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch)
	global_transform = Transform3D(axes, target + axes.z * distance)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw = wrapf(_yaw - event.relative.x * 0.006, -PI, PI)
		_pitch += event.relative.y * 0.006
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if not event.double_click:
					return
				_reset_orbit()
				return
			MOUSE_BUTTON_WHEEL_UP:
				_zoom = maxf(0.3, _zoom / 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom = minf(2.0, _zoom * 1.12)
			_:
				return
	else:
		return
	_frame()
	get_viewport().set_input_as_handled()
