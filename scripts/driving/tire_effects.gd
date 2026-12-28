extends Node3D
## Stationary world-space pool. Each wheel follows its own suspension ray.

const Controller = preload("res://scripts/driving/car_controller.gd")
const LIMIT := 320

var smoke: Array[GPUParticles3D] = []
var dust: Array[GPUParticles3D] = []
var sparks: GPUParticles3D
var marks := MultiMesh.new()
var _next := 0
var _previous := [Vector3.INF, Vector3.INF]
var _scree := PackedVector3Array()
var _scree_bounds := Rect2()
var _has_scree_bounds := false
var _car: Controller
var _contact := PhysicsRayQueryParameters3D.new()


func bind(car: Controller, track: Node3D) -> void:
	_car = car
	_contact.exclude = [car.get_rid()]
	_scree.clear()
	_has_scree_bounds = false
	var gravel := track.get_node_or_null("Service/Scree") as MeshInstance3D
	if gravel:
		_scree = gravel.global_transform * gravel.mesh.get_faces()
		if not _scree.is_empty():
			var b := Rect2(Vector2(_scree[0].x, _scree[0].z), Vector2.ZERO)
			for v in _scree:
				b = b.expand(Vector2(v.x, v.z))
			_scree_bounds = b.grow(0.1)
			_has_scree_bounds = true
	for i in 2:
		var plume := _emitter(load("res://scenes/effects/TireSmoke.tscn"))
		# Concentrate the same 32 particles near the tire at driving speed.
		plume.lifetime = 0.68
		smoke.append(plume)
		dust.append(_emitter(load("res://scenes/effects/Dust.tscn")))
	sparks = _emitter(load("res://scenes/effects/Sparks.tscn"))
	sparks.one_shot = true
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.025, 0.022, 0.02, 0.64)
	rubber.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rubber.roughness = 1
	var patch := PlaneMesh.new()
	patch.size = Vector2.ONE
	patch.material = rubber
	marks.transform_format = MultiMesh.TRANSFORM_3D
	marks.mesh = patch
	marks.instance_count = LIMIT
	marks.visible_instance_count = 0
	var trails := MultiMeshInstance3D.new()
	trails.multimesh = marks
	trails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trails)


func _emitter(scene: PackedScene) -> GPUParticles3D:
	var emitter := scene.instantiate() as GPUParticles3D
	emitter.emitting = false
	emitter.local_coords = false
	emitter.visibility_aabb = AABB(Vector3.ONE * -50, Vector3.ONE * 100)
	add_child(emitter)
	return emitter


func clear() -> void:
	for emitter in smoke + dust + [sparks]:
		emitter.emitting = false
		emitter.hide()
	_previous.fill(Vector3.INF)
	marks.visible_instance_count = 0
	_next = 0


func strike(point: Vector3) -> void:
	sparks.global_transform = Transform3D(_car.global_basis, point)
	sparks.show()
	sparks.restart()


func _loose(point: Vector3) -> bool:
	if not _has_scree_bounds or not _scree_bounds.has_point(Vector2(point.x, point.z)):
		return false
	# The paved apron shares a collider with the scree turnout.
	for i in range(0, _scree.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(point + Vector3.UP * 0.05,
			point - Vector3.UP * 0.05, _scree[i], _scree[i + 1], _scree[i + 2])
		if hit != null:
			return true
	return false


func update_wheels(sliding: bool) -> bool:
	var squeal := false
	for i in 2:
		var hit := _car.rear_hits[i]
		if sliding and _car.contacts >= 2:
			# Suspension hits precede movement. Sample the posed wheel after
			# steering and collision resolution so the trail ends at the tire.
			var wheel := _car.model.wheels[i + 2]
			var foot := wheel.global_position - _car.global_basis.y * wheel.radius_m
			_contact.from = foot + Vector3.UP * 0.18
			_contact.to = foot - Vector3.UP * 0.18
			hit = _car.get_world_3d().direct_space_state.intersect_ray(_contact)
			if hit and hit.normal.y < 0.65:
				hit = {}
		var pavement := false
		var loose := false
		if hit and _car.contacts >= 2:
			var body: CollisionObject3D = hit.collider
			var owner_node := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as Node
			pavement = body.name == &"Deck"
			if owner_node and owner_node.name == &"Service":
				loose = _loose(hit.position)
			for emitter in [smoke[i], dust[i]]:
				emitter.global_transform = Transform3D(_car.global_basis, hit.position)
		var skid := sliding and pavement
		_emit(smoke[i], skid)
		_emit(dust[i], loose and absf(_car.speed_kmh) > 12)
		if skid:
			squeal = true
			_mark(i, hit.position + hit.normal * 0.018, hit.normal)
		else:
			_previous[i] = Vector3.INF
	return squeal


func _emit(emitter: GPUParticles3D, active: bool) -> void:
	if active and not emitter.visible:
		emitter.show()
		emitter.restart()
	emitter.emitting = active


func _mark(index: int, point: Vector3, normal: Vector3) -> void:
	var last: Vector3 = _previous[index]
	if last.is_finite():
		var travel := point - last
		var length := travel.length()
		if length < 0.01:
			return
		if length < 3:
			var across := normal.cross(travel).normalized()
			var basis := Basis(across * 0.22, normal, travel.normalized() * (length + 0.025))
			marks.set_instance_transform(_next, Transform3D(basis, (point + last) * 0.5))
			_next = (_next + 1) % LIMIT
			marks.visible_instance_count = mini(marks.visible_instance_count + 1, LIMIT)
	_previous[index] = point
