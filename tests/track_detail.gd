# godot --headless -s tests/track_detail.gd
extends SceneTree

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
const TRACKS = preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS
const Preset = GameSession.GraphicsPreset


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for track in TRACKS:
		var world = load(track.scene).instantiate()
		var road = world.get_node("Circuit/Pass")
		var original = road.material_override
		var deck = world.get_node("Circuit/Deck/Collision").shape
		var trees := {}
		for group in ["Pine", "Woods"]:
			if world.has_node(group):
				for batch in world.get_node(group).get_children():
					trees[batch] = [batch.multimesh, batch.material_override]
		var slopes := {}
		for part in world.get_node("Landscape").get_children():
			if part is MeshInstance3D and part.material_override is StandardMaterial3D:
				slopes[part] = part.material_override
		for preset in [Preset.PERFORMANCE, Preset.BALANCED, Preset.QUALITY]:
			GameSession.set_graphics_preset(preset)
			GameSession.apply_track_graphics(world)
			assert(deck == world.get_node("Circuit/Deck/Collision").shape)
			if preset != Preset.PERFORMANCE:
				assert(road.material_override == original)
			else:
				var mat: ShaderMaterial = road.material_override
				assert(mat.shader == GameSession.TrackDetail.FAST_ROAD)
				assert(mat.get_shader_parameter("asphalt") != null)
			for batch in trees:
				var original_batch: MultiMesh = trees[batch][0]
				if preset == Preset.PERFORMANCE:
					assert(batch.multimesh.mesh is QuadMesh)
					assert(batch.multimesh.instance_count == original_batch.instance_count)
					assert(batch.multimesh.buffer == original_batch.buffer)
					assert(batch.material_override.billboard_mode == BaseMaterial3D.BILLBOARD_FIXED_Y)
				else:
					assert(batch.multimesh == original_batch)
					assert(batch.material_override == trees[batch][1])
			for part in slopes:
				if preset == Preset.PERFORMANCE:
					assert(not part.material_override.normal_enabled)
					assert(part.material_override != slopes[part])
				else:
					assert(part.material_override == slopes[part])
			for group in ["Firs", "Spruce"]:
				if world.has_node(group):
					var far = world.get_node(group + "/Far0")
					var expected := 285 if group == "Spruce" and preset == Preset.BALANCED else 365
					assert(far.visibility_range_begin == (210 if preset == Preset.PERFORMANCE else expected))
		world.free()
		print("Verified ", track.key)

	var tested := 0
	for entry in Catalog.discover():
		var car := Loader.create(entry)
		var parts := car.find_children("*", "MeshInstance3D", true, false)
		var original := parts.map(func(part): return part.cast_shadow)
		for preset in [Preset.PERFORMANCE, Preset.BALANCED, Preset.QUALITY, Preset.PERFORMANCE]:
			GameSession.set_graphics_preset(preset)
			GameSession.apply_car_graphics(car)
			var proxy := car.get_node("ShadowProxy")
			assert(proxy.visible == (preset == Preset.PERFORMANCE) and proxy.get_child_count() == 2)
			for box in proxy.get_children():
				assert(box.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
			for i in parts.size():
				assert(parts[i].cast_shadow == (original[i] if preset != Preset.PERFORMANCE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
		car.free()
		tested += 1
	assert(tested == 72)
	print("Verified shadow switching on ", tested, " cars")
	quit()
