extends RefCounted

const Definition = preload("res://scripts/vehicles/vehicle_definition.gd")
const BASE = preload("res://scenes/vehicles/vehicle_base.tscn")


static func create(entry: Definition) -> Node3D:
	var model := load(entry.model_path) as PackedScene
	if not model:
		return null
	var visual := model.instantiate()
	if not visual is Node3D:
		if visual:
			visual.free()
		return null
	var vehicle := BASE.instantiate() as Node3D
	vehicle.definition = entry
	vehicle.name = "Vehicle%03d" % entry.catalog_id
	visual.name = "Visual"
	visual.transform = entry.visual_transform * visual.transform
	vehicle.attach_visual(visual)
	return vehicle
