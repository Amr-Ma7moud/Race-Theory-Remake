# godot --headless -s tests/racing_infrastructure.gd
extends SceneTree

var failures := 0
var space: PhysicsDirectSpaceState3D
var deck: StaticBody3D

func _init():
	run.call_deferred()

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		if failures <= 12:
			push_error(message)

func ray(a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))

func clearance(p: Vector3, height: float, note: String):
	var ground := ray(p+Vector3.UP*0.18,p-Vector3.UP*0.18)
	check(not ground.is_empty(), note+" missing surface "+str(p))
	var obstacle := ray(p+Vector3.UP*0.2,p+Vector3.UP*height)
	check(obstacle.is_empty(), note+" blocked "+str(p)+" "+str(obstacle))

func run():
	for track in ["main_world","Saltwind","RedGorge","FernRun"]:
		var world = load("res://scenes/world/"+track+".tscn").instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		space = world.get_world_3d().direct_space_state
		deck = world.get_node("Circuit/Deck")
		var f: PackedVector3Array = deck.get_node("Collision").shape.get_faces()
		var racing = world.get_node("Racing")
		check(racing.has_node("Structures/Collision") and racing.has_node("Crowd"),track+" missing infrastructure")
		check(racing.get_node("Grid").get_child_count()==15,track+" grid count")
		for slot in racing.get_node("Grid").get_children():
			var i: int = 149-6*slot.get_index()
			var tangent := (f[i*24+2]-f[i*24+1]).normalized()
			check(-slot.basis.z.dot(tangent)>0.99,track+" grid alignment")
			for x in [-1.0,0.0,1.0]:
				for z in [-2.15,0.0,2.15]:
					clearance(slot.transform*Vector3(x,0,z),3.0,track+" "+slot.name)
		var finish = racing.get_node("StartFinish")
		check(finish.position.distance_to(f[156*24+1])<0.001,track+" finish")
		for i in range(154,158):
			for edge in [0,7]:
				for ratio in [0.01,0.5,0.97]:
					var p := f[i*24+1].lerp(f[i*24+edge],ratio)
					clearance(p-finish.basis.z*0.05,4.6,track+" finish")
		var signs = racing.get_node("Boards")
		check(signs.get_child_count()=={"main_world":20,"Saltwind":16,"RedGorge":6,"FernRun":24}[track],track+" missing signs")
		for sign in signs.get_children():
			var i: int = sign.get_meta("station")
			var at := f[i*24+1]
			var ahead := f[i*24+2]
			var distance := 0.0
			for k in range(i,sign.get_meta("apex")):
				distance += f[k*24+1].distance_to(f[k*24+2])
			check(absf(distance-sign.get_meta("distance_m"))<1.1,track+" distance "+sign.name)
			check(sign.basis.z.dot((ahead-at).normalized())>0.98,track+" orientation "+sign.name)
			var view := f[(i-9)*24+1]+Vector3.UP*1.4
			var hit := ray(view,sign.position)
			check(hit.get("collider")==racing.get_node("Structures") and hit.position.distance_to(sign.position)<0.25,track+" sign sightline "+sign.name+" "+str(hit))
		if track == "main_world":
			var path = racing.get_node("PitLane").get_children()
			check(path.size()>=32,"Incomplete pit route")
			for i in range(1,path.size()):
				var a: Marker3D = path[i-1]
				var b: Marker3D = path[i]
				for j in 12:
					var pose := a.transform.interpolate_with(b.transform,j/12.0)
					for x in [-1.1,0.0,1.1]:
						clearance(pose*Vector3(x,0,0),3.0,"Pit "+a.name)
		print(track," slots=15 boards=",signs.get_child_count()," fans=",racing.get_meta("spectators")," cumulative failures=",failures)
		world.free()
	quit(1 if failures else 0)
