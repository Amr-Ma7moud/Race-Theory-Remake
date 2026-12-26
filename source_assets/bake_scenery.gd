# Offline art bake. Only the generated textures and static scenes ship with the game.
extends SceneTree

const TRACKS = ["main_world", "Saltwind", "RedGorge", "FernRun"]
const UP = Vector3.UP
var rng := RandomNumberGenerator.new()
var batches := {}
var material := StandardMaterial3D.new()

func _init():
	run.call_deferred()

func save_resource(resource: Resource, path: String):
	if ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error(path)
		quit(1)

func textures():
	var noise := FastNoiseLite.new()
	noise.seed = 178
	noise.frequency = 0.024
	noise.fractal_octaves = 5
	var field := noise.get_seamless_image(512, 512)
	field.generate_mipmaps()
	save_resource(ImageTexture.create_from_image(field), "res://assets/textures/Variation.res")
	# Project a bank of clouds onto the upper half of the sky panorama.
	var sky := Image.create(1024, 512, false, Image.FORMAT_RGBA8)
	for y in range(253):
		var angle := (256.0 - y) * PI / 512.0
		var radius := 125.0 / tan(angle)
		for x in 1024:
			var p := Vector2.from_angle(x * TAU / 1024.0) * radius
			var v := noise.get_noise_2d(p.x, p.y * 0.55)
			var density := smoothstep(-0.05, 0.44, v) * smoothstep(0.04, 0.25, angle)
			sky.set_pixel(x, y, Color(0.99, 0.965, 0.92, density * 0.64))
	sky.generate_mipmaps()
	save_resource(ImageTexture.create_from_image(sky), "res://assets/textures/Cirrus.res")

func run():
	textures()
	if OS.get_cmdline_user_args().has("textures"):
		quit()
		return
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.87
	for track in TRACKS:
		rng.seed = 830 + TRACKS.find(track)
		var prefix = "" if track == "main_world" else track + "/"
		var deck = load("res://scenes/sections/" + prefix + "Circuit.tscn").instantiate()
		var points = deck.get_node("Deck/Collision").shape.get_faces()
		deck.free()
		var environment = load("res://scenes/collision/" + track + ".scn").instantiate()
		for part in environment.get_children():
			part.disabled = part.name != "Landscape"
		root.add_child(environment)
		await physics_frame
		await physics_frame
		var scene := Node3D.new()
		scene.name = "Scenery"
		var space = environment.get_world_3d().direct_space_state
		roadside(track, points, space)
		environment.free()
		if track == "main_world":
			facades()
			tunnel(scene, points)
		var triangles := 0
		for key in batches:
			var tool: SurfaceTool = batches[key]
			tool.generate_normals()
			tool.index()
			var node := MeshInstance3D.new()
			node.name = "Detail" + str(scene.get_child_count())
			node.mesh = tool.commit()
			triangles += node.mesh.get_faces().size() / 3
			node.material_override = material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 255
			node.visibility_range_end_margin = 18
			scene.add_child(node)
			node.owner = scene
		batches.clear()
		var packed := PackedScene.new()
		if packed.pack(scene) != OK:
			quit(1)
			return
		save_resource(packed, "res://scenes/detail/" + track + ".scn")
		print(track, " detail triangles=", triangles, " nodes=", scene.get_child_count())
		scene.free()
	quit()

func batch(p: Vector3) -> SurfaceTool:
	var key := Vector2i(floori(p.x / 160.0), floori(p.z / 160.0))
	if not batches.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		batches[key] = tool
	return batches[key]

func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color):
	tool.set_color(colour)
	for p in [a,b,c,a,c,d]:
		tool.add_vertex(p)

func plant(tool: SurfaceTool, p: Vector3, track: String):
	var dry := track in ["RedGorge", "Saltwind"]
	var scale := rng.randf_range(0.26, 0.74)
	var green := Color("467544") if track == "FernRun" else Color("819545")
	if dry:
		green = Color("759184") if track == "RedGorge" else Color("c4a867")
		scale *= 1.36
	var accent := Color("f3bd41") if track == "main_world" else Color("d2b6ee")
	for i in 7:
		var angle := i * 2.4 + rng.randf_range(-0.2, 0.2)
		var direction := Vector3(cos(angle), 0, sin(angle))
		var side := direction.cross(UP) * scale * (0.085 if dry else 0.14)
		var tip := p + (direction * rng.randf_range(0.21, 0.81) + UP * rng.randf_range(0.4, 1.1)) * scale
		var mid := p.lerp(tip, 0.55) + UP * scale * (0.04 if dry else 0.25)
		tool.set_color(green.darkened(0.52))
		tool.add_vertex(p)
		tool.set_color(green.darkened(rng.randf_range(0, 0.28)))
		tool.add_vertex(mid - side)
		tool.set_color(green.lightened(0.14))
		tool.add_vertex(tip)
		tool.set_color(green.darkened(0.09))
		tool.add_vertex(p)
		tool.add_vertex(tip)
		tool.add_vertex(mid + side)
		if not dry and rng.randf() < 0.16:
			var r := direction * 0.046
			var t := side.normalized() * 0.045 + UP * 0.035
			quad(tool, tip-r, tip+t, tip+r, tip-t, accent)

func roadside(track: String, points: PackedVector3Array, space: PhysicsDirectSpaceState3D):
	for i in range(0, points.size(), 24):
		var station := i / 24
		if track == "main_world" and (station in range(40,190) or station in range(280,382) or station in range(495,550) or station in range(1170,1340)):
			continue
		for side in [12,18]:
			var edge := points[i+side]
			var outer := points[i+side+1]
			var forward := (points[i+side+5] - edge).normalized()
			var out := (outer - edge).normalized()
			if (station + side) % 17 == 0:
				# Recessed storm drain covers along the shoulder.
				var start := edge + out * 0.16 + UP * 0.015
				var tool := batch(start)
				var width := out * 0.42
				quad(tool, start, start+width, start+width+forward*0.82, start+forward*0.82, Color("22252a"))
				for j in 9:
					var a := start + forward * (0.08*j + 0.05) + UP * 0.009
					quad(tool, a, a+width, a+width+forward*0.026, a+forward*0.026, Color("71797b"))
			if rng.randf() > (0.10 if track == "Saltwind" else 0.22):
				continue
			var centre := outer + out * rng.randf_range(0.6, 7.5)
			for k in rng.randi_range(2, 4):
				var p := centre + forward * rng.randf_range(-1.7, 1.7) + out * rng.randf_range(-0.4, 0.8)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + UP*9, p - UP*7))
				if hit and absf(hit.normal.y) > 0.48:
					plant(batch(hit.position), hit.position - UP*0.055, track)

func facades():
	# Each original glass quad describes a single bay, in groups of two facades.
	var file := FileAccess.open("res://assets/models/Village_Glass.obj", FileAccess.READ)
	var window := PackedVector3Array()
	var windows := []
	while not file.eof_reached():
		var line := file.get_line()
		if not line.begins_with("v "):
			continue
		var xyz := line.split_floats(" ")
		window.append(Vector3(xyz[1], xyz[2], xyz[3]))
		if window.size() < 4:
			continue
		windows.append(window)
		window = PackedVector3Array()
	# Each pane has a matching pane across the 10 m building, including
	# houses where two storeys on one side precede the opposite facade.
	for index in windows.size():
		window = windows[index]
		var x := window[1] - window[0]
		var garage := x.length() > 3.0
		var outward := x.cross(UP).normalized()
		var group := 8 if garage else 3
		var matched := false
		for other in windows:
			var delta: Vector3 = window[0] - other[0]
			if absf(delta.length() - 10.07) < 0.03 and absf(delta.dot(outward)) > 10.0:
				outward = delta.normalized()
				matched = true
				break
		assert(matched, "Missing opposite facade")
		var base := window[0] + outward * 0.05
		var tool := batch(base)
		var trim := Color("1c6268") if (index / (group*2)) % 2 == 0 else Color("ad4b32")
		var lintel := base + UP * 2.25
		quad(tool, lintel, lintel+x, lintel+x+UP*0.27, lintel+UP*0.27, trim)
		quad(tool, lintel, lintel+x, lintel+x+outward*0.37, lintel+outward*0.37, Color("434a4a"))
		var mullion := base + x*0.5
		quad(tool, mullion, mullion+x*0.032, mullion+x*0.032+UP*2.15, mullion+UP*2.15, Color("dbd6be"))
		if garage:
			for j in 7:
				var bar := base + UP * (0.04 + 0.21*j) + outward*0.01
				quad(tool, bar, bar+x, bar+x+UP*0.19, bar+UP*0.19, Color("767f81"))
			var fascia := lintel + UP*0.45
			for j in 4:
				var vent := fascia + UP*(0.11*j) + x*0.29
				quad(tool, vent, vent+x*0.42, vent+x*0.42+UP*0.065, vent+UP*0.065, Color("494d49"))
			var stripe := base + UP*1.5 + outward*0.02
			quad(tool, stripe, stripe+x, stripe+x+UP*0.12, stripe+UP*0.12, trim)
		else:
			for side in [-0.21,1.02]:
				var shutter: Vector3 = base + x*side
				quad(tool, shutter, shutter+x*0.19, shutter+x*0.19+UP*2.15, shutter+UP*2.15, trim)


func tunnel(scene: Node3D, points: PackedVector3Array):
	for station in range(1180, 1334, 9):
		var lamp := OmniLight3D.new()
		lamp.name = "GalleryPool" + str(station)
		lamp.position = points[station*24+1] + UP*5.7
		lamp.light_color = Color("ffcf94")
		lamp.light_energy = 8.5
		lamp.omni_range = 12.5
		lamp.omni_attenuation = 0.95
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 95
		lamp.distance_fade_length = 38
		scene.add_child(lamp)
		lamp.owner = scene
