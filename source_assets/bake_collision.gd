# Offline only. Run after importing the OBJs with Godot 4.7.2.
extends SceneTree

const TRACKS = ["main_world", "Saltwind", "RedGorge", "FernRun"]

func _init():
	for track in TRACKS:
		var world = load("res://scenes/world/%s.tscn" % track).instantiate()
		var body := StaticBody3D.new()
		body.name = "WorldCollision"
		for section in world.get_children():
			if section.name in ["Circuit", "Striping", "WorldCollision", "Scenery", "Racing"]:
				continue
			var faces := PackedVector3Array()
			for child in section.get_children():
				var pose = section.transform * child.transform
				if child is MeshInstance3D:
					if child.name == "Sea" or (section.name == "Service" and child.name == "Paint"):
						continue
					faces.append_array(pose * child.mesh.get_faces())
				elif child is MultiMeshInstance3D:
					append_instances(faces, child.multimesh, pose)
			if faces.is_empty():
				continue
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			var part := CollisionShape3D.new()
			part.name = section.name
			part.shape = shape
			body.add_child(part)
			part.owner = body
		var packed := PackedScene.new()
		if packed.pack(body) != OK or ResourceSaver.save(packed, "res://scenes/collision/%s.scn" % track, ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		print(track, " baked ", body.get_child_count(), " sections")
		body.free()
		world.free()
	quit()

func append_instances(faces: PackedVector3Array, mesh: MultiMesh, pose: Transform3D):
	if mesh.mesh.resource_path.get_file() not in ["Spruce_Bark.obj", "Crag_Talus.obj"]:
		return
	# The headless renderer exposes the serialized rows via buffer.
	var data := mesh.buffer
	var model := mesh.mesh.get_faces()
	for i in range(0, data.size(), 12):
		var basis := Basis(Vector3(data[i], data[i+4], data[i+8]),
			Vector3(data[i+1], data[i+5], data[i+9]), Vector3(data[i+2], data[i+6], data[i+10]))
		var origin := Vector3(data[i+3], data[i+7], data[i+11])
		faces.append_array((pose * Transform3D(basis, origin)) * model)
