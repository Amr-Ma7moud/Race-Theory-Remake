extends RefCounted

const Definition = preload("res://scripts/vehicles/vehicle_definition.gd")
const DIRECTORY := "res://resources/vehicles/"

static var _cache: Array[Definition] = []
static var _loaded := false


static func discover() -> Array[Definition]:
	if _loaded:
		return _cache.duplicate()
	var entries: Array[Definition] = []
	var seen := {}
	var files := ResourceLoader.list_directory(DIRECTORY)
	files.sort()
	for file in files:
		if not file.ends_with(".tres"):
			continue
		var entry := load(DIRECTORY + file) as Definition
		if not entry or entry.catalog_id <= 0 or entry.display_name.strip_edges().is_empty():
			push_warning("Invalid vehicle definition: " + file)
			continue
		if seen.has(entry.catalog_id):
			push_warning("Duplicate vehicle ID in " + file)
			continue
		if not entry.model_path.begins_with("res://assets/vehicles/") or not ResourceLoader.exists(entry.model_path, "PackedScene"):
			push_warning("Missing vehicle model: " + file)
			continue
		seen[entry.catalog_id] = true
		entries.append(entry)
	entries.sort_custom(func(a, b): return a.catalog_id < b.catalog_id)
	_cache = entries
	_loaded = true
	return _cache.duplicate()


static func clear_cache() -> void:
	_cache.clear()
	_loaded = false
