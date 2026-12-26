# godot --headless --script tests/vehicle_feedback.gd
extends SceneTree

const DT := 1.0 / 60
var failures := 0
var cues := []


func _initialize() -> void:
	_run.call_deferred()


func check(valid: bool, detail: String) -> void:
	if not valid:
		failures += 1
		push_error(detail)


func _run() -> void:
	GameSession.selected_vehicle_id = 69
	GameSession.selected_circuit_key = "main_world"
	var race = load("res://scenes/race.tscn").instantiate()
	root.add_child(race)
	race.set_physics_process(false)
	await physics_frame
	await physics_frame
	var car = race.anchor
	var fx = race.feedback
	var tires = fx.tires
	var panels = car.model.panels
	fx.cue_played.connect(func(clip): cues.append(clip))
	for name in ["Engine", "Effects", "Ambience"]:
		check(AudioServer.get_bus_index(name) > 0, "Missing bus " + name)
	for name in fx.sounds:
		var player = fx.sounds[name]
		check(player.stream.loop == (name in ["Idle", "Low", "High", "CoastalWind", "TireRoll"]), name)
	check(fx.sounds.Idle.playing and not fx.sounds.High.playing, "idle")
	check(panels._lamps.size() > 0 and panels._lamps[0].emission_enabled, "running lamps")
	var copy = race.load_car(69)
	var unlit = race.load_car(89)
	check(not unlit.panels or unlit.panels._lamp_rest.is_empty(), "missing profile")
	unlit.free()
	var lamp = panels._brake_lights[0]
	var other = copy.panels._brake_lights[0]
	var rest: float = other.emission_energy_multiplier
	car.brake = 1
	fx.update_feedback(DT)
	check(lamp != other and lamp.emission_energy_multiplier > rest and other.emission_energy_multiplier == rest, "brake isolation")
	car.brake = 0
	fx.update_feedback(DT)
	check(lamp.emission_energy_multiplier == rest and panels._lamps[0].emission_enabled, "brake release")
	copy.free()

	for i in 95:
		car.drive(DT, 0, 1, 0, false)
		fx.update_feedback(DT)
	check(cues == [&"Shift", &"Shift"], "expected N to 1 and 1 to 2 only")
	check(fx.sounds.TireRoll.playing and fx.sounds.CoastalWind.playing and fx.sounds.Low.playing, "launch")
	check(not tires.smoke[0].emitting and tires.marks.visible_instance_count == 0, "straight")
	for i in 22:
		car.drive(DT, 1, 0, 0, true)
		fx.update_feedback(DT)
		if i == 5:
			check(not tires.smoke[0].emitting, "slip delay")
	check(tires.smoke[0].emitting and fx.sounds.TireSkid.playing and tires.marks.visible_instance_count > 0, "drift")
	car.slip = 2
	fx.update_feedback(DT)
	check(tires.smoke[0].emitting, "hysteresis")
	car.contacts = 0
	fx.update_feedback(DT)
	check(not tires.smoke[0].emitting and not fx.sounds.TireSkid.playing, "airborne")
	for i in 400:
		tires._mark(0, Vector3(i, 0, 0), Vector3.UP)
	check(tires.marks.visible_instance_count == tires.LIMIT, "bounded marks")

	var track: Node = race.get_node("scene/MainWorld")
	for name in ["Pass", "Scree"]:
		var faces: PackedVector3Array = track.get_node("Service/" + name).mesh.get_faces()
		var point := (faces[0] + faces[1] + faces[2]) / 3.0
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.03, point - Vector3.UP * 0.05)
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		check(not hit.is_empty(), "surface ray " + name)
		car.contacts = 4
		car.rear_hits[0] = hit
		fx.update_feedback(DT)
		check(tires.dust[0].emitting == (name == "Scree"), "dust " + name)
	car.recover()
	for player in fx.sounds.values():
		check(not player.playing, "reset " + player.name)
	check(tires.marks.visible_instance_count == 0 and not tires.dust[0].emitting, "reset trails")

	cues.clear()
	car.impact_surface = &"Landscape"
	car.impacted.emit(4)
	var quiet: float = fx.sounds.Impact.volume_db
	car.impacted.emit(12)
	check(cues.size() == 1 and not tires.sparks.emitting, "impact cooldown")
	fx.update_feedback(0.25)
	car.impacted.emit(10)
	check(cues.size() == 1, "persistent scrape")
	fx.update_feedback(0.5)
	car.impact_surface = &"Rails"
	car.impacted.emit(20)
	check(cues.size() == 2 and fx.sounds.Impact.volume_db > quiet and tires.sparks.emitting, "hard rail")
	car.recover()
	check(not tires.sparks.visible, "reset sparks")
	fx.update_feedback(DT)
	check(fx.sounds.Idle.playing and tires.marks.visible_instance_count == 0, "fresh idle")
	var voice = weakref(fx.sounds.Idle)
	race.queue_free()
	await process_frame
	await process_frame
	check(voice.get_ref() == null, "scene audio cleanup")
	await create_timer(0.25).timeout
	print("Vehicle feedback failures ", failures)
	quit(int(failures > 0))
