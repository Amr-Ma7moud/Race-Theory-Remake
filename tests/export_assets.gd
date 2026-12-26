# Run with godot --main-pack <pack> --script res://tests/export_assets.gd.
extends SceneTree

const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		push_error(detail)


func _run() -> void:
	print("Exported ", OS.has_feature("template"), " debug ", OS.is_debug_build())
	for key in ["light", "steering"]:
		var path := "res://resources/vehicles/%s_profiles.json" % key
		var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		check(data is Dictionary and data.size() == (69 if key == "light" else 58), path)
	for name in ["main_world", "Saltwind", "RedGorge", "FernRun"]:
		var world = load("res://scenes/world/%s.tscn" % name).instantiate()
		root.add_child(world)
		await process_frame
		check(world.has_node("Circuit/Deck/Collision") and root.get_camera_3d() != null, name)
		world.free()
		print("Loaded ", name)
	for name in ["Day", "Night", "Rain", "Water"]:
		var scene = load("res://scenes/effects/%sPreview.tscn" % name).instantiate()
		root.add_child(scene)
		await process_frame
		check(root.get_camera_3d() != null, name)
		scene.free()
	for clip in ["TireRoll", "TireSkid", "CoastalWind", "EngineRev", "BrakeSqueal"]:
		var stream = load("res://assets/effects/audio/%s.ogg" % clip)
		check(stream is AudioStreamOggVorbis and stream.get_length() > 2, clip)
	var entries := Catalog.discover()
	check(entries.size() == 72, "Catalog count %d" % entries.size())
	var counts := [0, 0, 0, 0]
	for entry in entries:
		var car = Loader.create(entry)
		if not car:
			check(false, entry.model_path)
			continue
		root.add_child(car)
		check(car.wheels.size() == 4 and car.panels != null, entry.model_path)
		var hull = car.create_body_hull()
		check(hull != null, entry.model_path + " hull")
		if hull:
			hull.free()
		if car.panels:
			car.panels.sample(1.0)
			counts[0] += int(car.panels._player != null)
			counts[1] += int(car.steering_wheel != null)
			counts[2] += int(not car.panels._lamp_rest.is_empty())
			car.pose_steering(0.15)
			car.panels.sample(0.0)
		counts[3] += 1
		car.free()
	print("Panels, steering, lighting, total ", counts)
	check(counts == [71, 58, 69, 72], "Vehicle counts")
	print("Asset smoke test ", "FAILED" if failed else "passed")
	quit(int(failed))
