extends Node3D

const Definition = preload("res://scripts/vehicles/vehicle_definition.gd")
const Panels = preload("res://scripts/vehicles/components/panel_motion.gd")
const Wheel = preload("res://scripts/vehicles/components/wheel_assembly.gd")
const STEER_PROFILES_PATH := "res://resources/vehicles/steering_profiles.json"

static var _steer_profiles_cache: Dictionary = {}
static var _steer_profiles_loaded := false
const CORNERS := ["FL", "FR", "RL", "RR"]
const MIN_PROXY_CLEARANCE := 0.08

var definition: Definition
var panels: Panels
var wheels: Array[Wheel] = []
var body_bounds: AABB
var steering_wheel: MeshInstance3D
var _steer_rest_basis: Basis


func attach_visual(visual: Node3D) -> void:
	add_child(visual)
	var player := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var vid: int = definition.catalog_id if definition else 0
	var has_clip := player != null and player.has_animation("Showcase")
	if has_clip or Panels.has_light_profile(vid):
		panels = Panels.new()
		add_child(panels)
		panels.bind(player if has_clip else null, visual, vid)
	steering_wheel = visual.find_child("SteerWheel", true, false) as MeshInstance3D
	if steering_wheel:
		_steer_rest_basis = steering_wheel.basis
	var rotors: Array[MeshInstance3D] = []
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		if child.name.begins_with("Body") or child.name.begins_with("Panel"):
			var box: AABB = visual.transform * child.transform * child.get_aabb()
			body_bounds = body_bounds.merge(box) if body_bounds.has_surface() else box
	for corner in CORNERS:
		var rotor := visual.find_child("Spin" + corner, true, false) as MeshInstance3D
		if not rotor or rotor.get_aabb().size.y <= 0:
			return
		rotors.append(rotor)
	for i in CORNERS.size():
		var corner: String = CORNERS[i]
		var carrier := visual.find_child("Carrier" + corner, true, false) as MeshInstance3D
		var rotor := rotors[i]
		# Move from source coordinates to metres before creating each pivot.
		for part in [rotor, carrier]:
			if part:
				var local: Transform3D = visual.transform * part.transform
				part.owner = null
				part.reparent(self, false)
				part.transform = local
		var wheel := Wheel.new()
		add_child(wheel)
		wheel.bind(corner, rotor, carrier)
		wheels.append(wheel)


func _get_steer_tilt(vehicle_id: int) -> float:
	if not _steer_profiles_loaded:
		_steer_profiles_loaded = true
		if FileAccess.file_exists(STEER_PROFILES_PATH):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(STEER_PROFILES_PATH))
			if parsed is Dictionary:
				_steer_profiles_cache = parsed
	return float(_steer_profiles_cache.get(str(vehicle_id), 0.0))


func pose_steering(angle_rad: float) -> void:
	if steering_wheel:
		var tilt := _get_steer_tilt(definition.catalog_id)
		var axis := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(tilt))
		steering_wheel.basis = _steer_rest_basis * Basis(axis, -angle_rad * 4.5)


func create_body_proxy() -> CollisionShape3D:
	# Caller owns the proxy. The showroom never adds physics bodies.
	if not body_bounds.has_volume():
		return null
	# Keep the lower face clear of road-level decals and shallow dips while
	# leaving body_bounds unchanged for camera framing and traffic spacing.
	var bottom_y := body_bounds.position.y
	if wheels.size() == 4:
		var avg_foot := 0.0
		for wheel in wheels:
			avg_foot += wheel.position.y - wheel.radius_m
		avg_foot *= 0.25
		bottom_y = maxf(bottom_y, minf(avg_foot + MIN_PROXY_CLEARANCE, body_bounds.end.y - 0.1))
	var size := body_bounds.size
	size.y = body_bounds.end.y - bottom_y
	var shape := BoxShape3D.new()
	shape.size = size
	var proxy := CollisionShape3D.new()
	proxy.shape = shape
	proxy.position = Vector3(body_bounds.get_center().x, (bottom_y + body_bounds.end.y) * 0.5, body_bounds.get_center().z)
	return proxy


func create_body_hull() -> CollisionShape3D:
	var path := "res://resources/vehicles/hulls/v%03d.tres" % definition.catalog_id
	if not ResourceLoader.exists(path):
		return null
	var hull := load(path) as ConvexPolygonShape3D
	if not hull:
		return null
	var points := definition.visual_transform * hull.points
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	shape.margin = hull.margin
	var proxy := CollisionShape3D.new()
	proxy.shape = shape
	return proxy
