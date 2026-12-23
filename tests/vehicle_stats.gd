extends SceneTree

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")


func _initialize() -> void:
	var entries := Catalog.discover()
	assert(entries.size() == 72)
	var best = null
	for entry in entries:
		var s = entry.stats
		assert(s and s.drive in ["FWD", "RWD", "AWD"])
		assert(s.gears > 0 and s.power_hp > 0 and s.torque_nm > 0 and s.mass_kg > 0)
		assert(s.top_speed_kmh > 100 and s.sprint_seconds > 0 and s.stopping_metres > 0)
		assert(s.handling > 0 and s.handling <= 100 and s.overall() > 0)
		if entry.catalog_id == 69:
			best = s
	assert(best and best.overall() == 100)
	for entry in entries:
		if entry.catalog_id == 69:
			continue
		var s = entry.stats
		assert(s.overall() < best.overall() and s.handling < best.handling)
		assert(s.top_speed_kmh < best.top_speed_kmh and s.sprint_seconds > best.sprint_seconds)
		assert(s.stopping_metres > best.stopping_metres)
	entries.sort_custom(func(a,b): return a.stats.overall() > b.stats.overall() if a.stats.overall() != b.stats.overall() else a.catalog_id < b.catalog_id)
	assert(entries[1].catalog_id == 189, "M3 GTR should rank second behind the Supra")
	for e in entries:
		var s = e.stats
		print("| %03d | %s | %d | %s | %d | %d | %d | %d | %d | %.1f | %.1f | %d |" % [e.catalog_id, e.display_name.replace("|", "\\|"), s.overall(), s.drive, s.gears, s.power_hp, s.torque_nm, s.mass_kg, s.top_speed_kmh, s.sprint_seconds, s.stopping_metres, s.handling])
	print("Verified 72 profiles")
	quit()
