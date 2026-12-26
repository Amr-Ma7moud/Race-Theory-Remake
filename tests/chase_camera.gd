# godot --headless --script tests/chase_camera.gd [-- main_world saltwind ...]
extends SceneTree

const TRACKS = preload("res://scripts/ui/main_screen_hud.gd").CIRCUITS
const DT := 1.0 / 60

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var selected := OS.get_cmdline_user_args()
	var tested := 0
	GameSession.selected_vehicle_id = 69
	for track in TRACKS:
		if selected and track.key not in selected:
			continue
		GameSession.selected_circuit_key = track.key
		var race = load("res://scenes/race.tscn").instantiate()
		root.add_child(race)
		race.set_physics_process(false)
		await physics_frame
		await physics_frame
		await _lap(race)
		race.free()
		tested += 1
		await process_frame
	print("Camera laps ", tested, " failures ", failures)
	quit(0 if failures == 0 and tested == (selected.size() if selected else TRACKS.size()) else 1)


func _lap(race: Node) -> void:
	var car = race.anchor
	var camera: Camera3D = race.camera
	var hud = race.display
	var track := race.get_node("scene").get_child(0)
	var deck := track.get_node("Circuit/Deck/Collision") as CollisionShape3D
	var faces: PackedVector3Array = deck.shape.get_faces()
	var count := faces.size() / 24
	# The first grid slot and finish sit at stations 149 and 156 on all four decks.
	var station := 149
	var last_pos: Vector3 = camera.global_position
	var last_marker: Vector2 = hud._player
	var peak_step := 0.0
	var blocked := 0
	var query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.UP, 1, [car.get_rid()])
	for tick in 24000:
		if tick % 60 == 0:
			await physics_frame
		var here := deck.to_global(faces[station % count * 24 + 1])
		var ahead := deck.to_global(faces[(station + 1) % count * 24 + 1])
		if car.global_position.distance_squared_to(ahead) < car.global_position.distance_squared_to(here):
			station += 1
		if station >= count + 157:
			print(track.name, " lap ticks=", tick, " peak camera step=", peak_step, " blocked=", blocked)
			if blocked > 0:
				failures += 1
			return
		var target: Vector3 = car.to_local(deck.to_global(faces[(station + 5) % count * 24 + 1]))
		var steer := clampf(atan2(target.x, -target.z) * 3, -1, 1)
		car.drive(DT, steer, 0.5 if car.speed_kmh < 60 else 0.0, 0, false)
		race.camera.update_view(DT, false)
		race._update_hud()
		query.from = camera.global_position
		query.to = car.global_position + Vector3.UP
		if not camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			blocked += 1
		peak_step = maxf(peak_step, camera.global_position.distance_to(last_pos))
		if (car.global_position.distance_to(here) > 9 or peak_step > 0.9
				or hud._player.distance_to(last_marker) > 1.0
				or hud.speed != roundi(absf(car.speed_kmh))
				or camera.is_position_behind(car.global_position)):
			break
		last_pos = camera.global_position
		last_marker = hud._player
	failures += 1
	push_error("%s stopped at %d, peak camera step %.3f" % [track.name, station, peak_step])
