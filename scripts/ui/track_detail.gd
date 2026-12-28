extends RefCounted
## Reversible visual overrides. Never modify shared meshes, materials or collision.

const FAST_ROAD = preload("res://assets/shaders/fast_road.gdshader")


static func apply(track: Node3D, fast: bool) -> void:
	_trees(track, fast)
	var road := track.get_node_or_null("Circuit/Pass") as MeshInstance3D
	if road:
		_material(road, fast)
	var landscape := track.get_node_or_null("Landscape")
	if landscape:
		for part in landscape.get_children():
			if part is MeshInstance3D and part.material_override is StandardMaterial3D:
				_material(part, fast)


# Ridge uses three crossed planes per distant tree. Face one plane toward
# the camera instead, retaining the original instance transforms and ranges.
static func _trees(track: Node3D, fast: bool) -> void:
	# Only the independent forest batches. Spruce and Firs are visibility
	# parents for nearby geometry and must keep their original render IDs.
	var forest := track.get_node_or_null("Pine")
	if not forest:
		forest = track.get_node_or_null("Woods")
	if not forest or forest.get_meta(&"optimized", false) == fast:
		return
	var card := QuadMesh.new()
	card.size = Vector2(0.5, 1.0)
	card.center_offset = Vector3(0, 0.5, 0)
	var foliage: StandardMaterial3D
	for batch in forest.get_children():
		if not batch.has_meta(&"full_trees"):
			if not fast or not batch is MultiMeshInstance3D or not batch.multimesh:
				continue
			if batch.multimesh.mesh.resource_path != "res://assets/models/Ridge.obj":
				continue
			if not foliage:
				foliage = batch.material_override.duplicate()
				foliage.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
				foliage.billboard_keep_scale = true
			var trees := batch.multimesh.duplicate() as MultiMesh
			trees.mesh = card
			batch.set_meta(&"full_trees", batch.multimesh)
			batch.set_meta(&"full_foliage", batch.material_override)
			batch.set_meta(&"fast_trees", trees)
			batch.set_meta(&"fast_foliage", foliage)
		batch.multimesh = batch.get_meta(&"fast_trees" if fast else &"full_trees")
		batch.material_override = batch.get_meta(&"fast_foliage" if fast else &"full_foliage")
	forest.set_meta(&"optimized", fast)


static func _material(part: MeshInstance3D, fast: bool) -> void:
	if not part.has_meta(&"full_material"):
		if not fast:
			return
		var original := part.material_override
		var cheap: Material
		if original is ShaderMaterial:
			var road := ShaderMaterial.new()
			road.shader = FAST_ROAD
			for param in [&"asphalt", &"variation"]:
				road.set_shader_parameter(param, original.get_shader_parameter(param))
			cheap = road
		elif original is StandardMaterial3D:
			# Keep triplanar colour on cliffs but skip six extra texture samples.
			var slope := original.duplicate() as StandardMaterial3D
			slope.normal_enabled = false
			slope.roughness_texture = null
			slope.roughness = 0.9
			slope.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			cheap = slope
		else:
			return
		part.set_meta(&"full_material", original)
		part.set_meta(&"fast_material", cheap)
	part.material_override = part.get_meta(&"fast_material" if fast else &"full_material")


static func car_shadow(car: Node3D, fast: bool) -> void:
	if not car:
		return
	var proxy := car.get_node_or_null("ShadowProxy") as Node3D
	if not proxy:
		if not fast or not car.body_bounds.has_volume():
			return
		proxy = Node3D.new()
		proxy.name = "ShadowProxy"
		var bounds: AABB = car.body_bounds
		# Two shadow-only volumes replace the body, mirrors, wheels and
		# interior in the shadow pass. The visible model remains untouched.
		_shadow_box(proxy, bounds, Vector3(0.91, 0.60, 0.96), Vector3(0, -0.20, 0))
		_shadow_box(proxy, bounds, Vector3(0.76, 0.42, 0.48), Vector3(0, 0.24, 0.04))
		car.add_child(proxy)
	elif proxy.visible == fast:
		return
	for part in car.find_children("*", "MeshInstance3D", true, false):
		if part.get_parent() == proxy:
			continue
		if fast:
			part.set_meta(&"full_cast", part.cast_shadow)
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif part.has_meta(&"full_cast"):
			part.cast_shadow = part.get_meta(&"full_cast")
	proxy.visible = fast


static func _shadow_box(parent: Node3D, bounds: AABB, fraction: Vector3, offset: Vector3) -> void:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = bounds.size * fraction
	instance.mesh = box
	instance.position = bounds.get_center() + offset * bounds.size
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	parent.add_child(instance)
