extends SceneTree

var failures := 0

func _init():
	run.call_deferred()

func run():
	for track in ["main_world", "Saltwind", "RedGorge", "FernRun"]:
		var scene = load("res://scenes/world/%s.tscn" % track)
		if not scene:
			quit(1)
			return
		var world = scene.instantiate()
		if not world.has_node("WorldCollision/Rails") or not world.has_node("WorldCollision/Landscape"):
			push_error("Missing collision in " + track)
			quit(1)
			return
		root.add_child(world)
		await physics_frame
		await physics_frame
		check_track(world)
		if world.has_node("Crag/Rim"):
			for part in world.get_node("WorldCollision").get_children():
				part.disabled = part.name not in ["Landscape", "Gallery"]
			await physics_frame
			await physics_frame
			check_gallery(world)
		world.free()
	print("Failures: ", failures)
	quit(1 if failures else 0)

func check_track(world):
	var space = world.get_world_3d().direct_space_state
	var deck = world.get_node("Circuit/Deck")
	var scenery = world.get_node("WorldCollision")
	var points = deck.get_node("Collision").shape.get_faces()
	var road := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.UP, 1, [scenery.get_rid()])
	var obstacle := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.UP, 1, [deck.get_rid()])
	var hits := {}
	var barriers := 0
	var misses := 0
	var seam_retries := 0
	# Each station has two asphalt quads followed by two shoulder quads.
	for i in range(0, points.size(), 24):
		# Shoulder and centre joins within each station.
		for pair in [[0, 12], [1, 6], [7, 18], [5, 17], [8, 23]]:
			if points[i + pair[0]] != points[i + pair[1]]:
				failures += 1
		var next = (i + 24) % points.size()
		for pair in [[5,0], [2,1], [8,7], [14,13], [20,19]]:
			if points[i+pair[0]] != points[next+pair[1]]:
				failures += 1
		for edge in [0, 7]:
			var center: Vector3 = points[i+1]
			var side: Vector3 = points[i+edge]
			var middle: Vector3 = center.lerp(points[i+2], 0.5)
			var outside: Vector3 = side.lerp(points[i + (5 if edge == 0 else 8)], 0.5)
			for fraction in [0.0, 0.25, 0.5, 0.75, 0.98]:
				var p := middle.lerp(outside, fraction)
				road.from = p + Vector3.UP * 0.2
				road.to = p - Vector3.UP * 0.2
				if space.intersect_ray(road).is_empty():
					# Exact shared edges can round outside both triangles. Probe
					# both sides independently and require exact vertex joins above.
					if fraction == 0.0:
						seam_retries += 1
						var offset := (outside - middle).normalized() * 0.001
						road.from += offset
						road.to += offset
					if fraction != 0.0 or space.intersect_ray(road).is_empty():
						misses += 1
				obstacle.from = p + Vector3.UP * 0.06
				obstacle.to = p + Vector3.UP * 3.0
				var result = space.intersect_ray(obstacle)
				if result:
					var key = result.collider.get_child(result.shape).name
					if not hits.has(key):
						print(key, " first obstruction at ", i/24, " ", result.position)
					hits[key] = hits.get(key, 0) + 1
			obstacle.from = outside + Vector3.UP * 0.6
			obstacle.to = obstacle.from + (outside-middle).normalized() * 3.0
			var hit = space.intersect_ray(obstacle)
			if hit and hit.collider == scenery and scenery.get_child(hit.shape).name == "Rails":
				barriers += 1
	print(world.name, " stations=", points.size()/24, " seam retries=", seam_retries, " road misses=", misses, " barriers=", barriers, " obstructions=", hits)
	failures += misses + hits.size() + int(barriers < points.size() / 24)
	if world.has_node("Service"):
		for surface in ["Pass", "Scree"]:
			var faces = world.get_node("Service/" + surface).mesh.get_faces()
			var errors := 0
			for j in range(0, faces.size(), 3):
				var point: Vector3 = (faces[j] + faces[j+1] + faces[j+2]) / 3.0
				obstacle.from = point + Vector3.UP * 0.03
				obstacle.to = point - Vector3.UP * 0.05
				var contact = space.intersect_ray(obstacle)
				if not contact or contact.collider != scenery or scenery.get_child(contact.shape).name != "Service" or abs(contact.position.y - point.y) > 0.01:
					errors += 1
			print(surface, " surface checks=", faces.size()/3, " errors=", errors)
			failures += errors

func check_gallery(world):
	var space = world.get_world_3d().direct_space_state
	var rocks = world.get_node("Crag/Rim").multimesh
	var data = rocks.buffer
	var bottom := Vector3(0, INF, 0)
	for vertex in rocks.mesh.get_faces():
		if vertex.y < bottom.y:
			bottom = vertex
	var unsupported := 0
	for i in range(0, data.size(), 12):
		# The portal rock instances have axis-aligned scale and translation.
		var origin := Vector3(data[i+3], data[i+7], data[i+11])
		var base := origin + bottom * Vector3(data[i], data[i+5], data[i+10])
		var ray := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 500, base - Vector3.UP * 300)
		var hit = space.intersect_ray(ray)
		if not hit or hit.position.y < base.y:
			unsupported += 1
	print("Gallery rocks=", rocks.instance_count, " unsupported bases=", unsupported)
	failures += unsupported
