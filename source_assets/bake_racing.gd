# Offline authoring tool. No runtime scripts or race rules.
extends SceneTree

# Centreline stations at the selected bends. Red Gorge already has distance boards.
const TRACKS = {
	"main_world": ["PORTO ALTO", "00cbb7", [771,928,1054,1722,1878]],
	"Saltwind": ["SALTWIND", "ffb620", [690,931,1751,1952]],
	"RedGorge": ["RED GORGE", "ff5627", [519,742,947,1179,1875,2116]],
	"FernRun": ["FERN RUN", "8adc42", [367,763,1083,1254,1581,1786]]
}
const UP = Vector3.UP
const WHITE = Color("faf6e9")
const BLACK = Color("101920")
const STEEL = Color("4a5862")
var track: String
var road: PackedVector3Array
var apron: PackedVector3Array
var accent: Color
var scene: Node3D
var paint := StandardMaterial3D.new()
var meshes := {}
var solid := PackedVector3Array()
var rng := RandomNumberGenerator.new()
var fans := 0
var letters := {}

func _init():
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.78
	for key in TRACKS:
		track = key
		rng.seed = 406
		fans = 0
		accent = Color(TRACKS[track][1])
		var prefix := "" if track == "main_world" else track + "/"
		var circuit = load("res://scenes/sections/" + prefix + "Circuit.tscn").instantiate()
		road = circuit.get_node("Deck/Collision").shape.get_faces()
		circuit.free()
		scene = Node3D.new()
		scene.name = "Racing"
		grid()
		gantry()
		signs()
		match track:
			"main_world":
				pits()
				stand(113, 1, 12.2, 6.5)
			"RedGorge": stand(114, -1, 9.0, 9.0)
			"FernRun": stand(70, 1, 9.0, 6.0)
			"Saltwind": saltwind_fans()
		finish()
	quit()

func attach(node: Node, title: String, parent: Node = null):
	node.name = title
	(parent if parent else scene).add_child(node)
	node.owner = scene

func finish():
	for key in meshes:
		var tool: SurfaceTool = meshes[key]
		tool.generate_normals()
		tool.index()
		var node := MeshInstance3D.new()
		node.mesh = tool.commit()
		node.material_override = paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key == "Crowd":
			node.visibility_range_end = 230
			node.visibility_range_end_margin = 15
		attach(node, key)
	meshes.clear()
	var body := StaticBody3D.new()
	attach(body, "Structures")
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(solid)
	solid = PackedVector3Array()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	attach(collider, "Collision", body)
	scene.set_meta("spectators", fans)
	var packed := PackedScene.new()
	if packed.pack(scene) != OK or ResourceSaver.save(packed, "res://scenes/racing/%s.scn" % track, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Cannot save " + track)
		quit(1)
	print(track, " spectators=", fans, " collision triangles=", shape.get_faces().size()/3)
	scene.free()

func batch(key: String) -> SurfaceTool:
	if not meshes.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		meshes[key] = tool
	return meshes[key]

func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color, collision := false):
	var tool := batch(key)
	tool.set_color(colour)
	for point in [a,b,c,a,c,d]:
		tool.add_vertex(point)
		if collision:
			solid.append(point)

func panel(key: String, centre: Vector3, across: Vector3, up: Vector3, colour: Color, collision := false):
	var a := centre - (across + up)*0.5
	quad(key, a, a+up, a+up+across, a+across, colour, collision)

func box(key: String, centre: Vector3, x: Vector3, y: Vector3, z: Vector3, colour: Color, collision := false):
	for sign in [-1.0,1.0]:
		panel(key, centre+x*sign*0.5, z*sign, y, colour.darkened(0.10), collision)
		panel(key, centre+y*sign*0.5, x*sign, z, colour.lightened(0.05), collision)
		panel(key, centre+z*sign*0.5, x*sign, y, colour, collision)

# Bake glyph outlines from Godot's default font into the same opaque surface.
func label(key: String, text: String, centre: Vector3, right: Vector3, up: Vector3, colour: Color):
	if not letters.has(text):
		var font := TextMesh.new()
		font.text = text
		font.depth = 0
		font.font_size = 48
		font.curve_step = 2.0
		var vertices := font.get_faces()
		var bounds := font.get_aabb()
		for i in vertices.size():
			var p := vertices[i] - bounds.get_center()
			vertices[i] = Vector3(p.x/bounds.size.x, p.y/bounds.size.y, 0)
		letters[text] = vertices
	var tool := batch(key)
	tool.set_color(colour)
	for v in letters[text]:
		tool.add_vertex(centre + right*v.x + up*v.y)

func obj(file: String) -> PackedVector3Array:
	var points := PackedVector3Array()
	var source := FileAccess.open("res://assets/models/"+file+".obj", FileAccess.READ)
	while not source.eof_reached():
		var line := source.get_line()
		if line.begins_with("v "):
			var p := line.split_floats(" ")
			points.append(Vector3(p[1],p[2],p[3]))
	return points

func centre(i: int) -> Vector3:
	return road[posmod(i,road.size()/24)*24+1]

func forward(i: int) -> Vector3:
	return (centre(i+1)-centre(i-1)).normalized()

func right(i: int) -> Vector3:
	return forward(i).cross(UP).normalized()

# Follow the crown on each side of the asphalt and the separate Alpine apron.
func surface(i: int, offset: float) -> Vector3:
	var a := centre(i)
	var b := road[i*24 + (0 if offset < 0 else 7)]
	var width := a.distance_to(b)
	if track == "main_world" and offset < -width and not apron.is_empty():
		var outer := road[i*24+13]
		if offset >= -10.8:
			return b.lerp(outer,(-offset-width)/(10.8-width))
		var far := apron[(i-42)*4+1]
		return outer.lerp(far,(-offset-10.8)/8.2)
	return a.lerp(b,absf(offset)/width)

func marker(parent: Node, title: String, p: Vector3, direction: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.transform = Transform3D(Basis.looking_at(direction, UP),p)
	attach(m,title,parent)
	return m

func grid():
	var slots := Node3D.new()
	attach(slots, "Grid")
	for n in 15:
		var i := 150 - 6*n
		var x := -3.0 if n%2 == 0 else 3.0
		var r := (surface(i,x+1)-surface(i,x-1)).normalized()
		var f := (surface(i,x)-surface(i-2,x)).normalized()
		var p := surface(i,x) + UP*0.034
		marker(slots,"Slot%02d" % (n+1),surface(i-1,x)-f*0.52,f)
		for side in [-1,1]:
			panel("GridPaint",p+r*side*1.34-f*0.91,r*0.12,f*1.82,WHITE)
			panel("GridPaint",surface(i-2,x)+UP*0.034+r*side*1.34-f*0.78,r*0.12,f*1.56,WHITE)
		panel("GridPaint",surface(i-3,x)+UP*0.034,r*2.8,f*0.13,WHITE)
		label("GridPaint","%02d" % (n+1),surface(i-2,x)+UP*0.037,r*1.18,f*1.65,WHITE)
		panel("GridPaint",p-f*0.35,r*2.49,f*0.32,accent)
	marker(scene,"StartFinish",centre(156),forward(156))
	var half := 8.0 if track == "main_world" else centre(156).distance_to(road[156*24])
	var count := roundi(half/0.5)
	for col in range(-count,count):
		var x := half*col/count
		var w := half/count
		for row in range(-2,2):
			var i := 155 if row < 0 else 156
			var t := (row + (4 if row < 0 else 0))*0.25
			var a := surface(i,x)
			var b := surface(i,x+w)
			var da := surface(i+1,x)-a
			var db := surface(i+1,x+w)-b
			var lift := UP*0.043
			quad("GridPaint",a+da*t+lift,b+db*t+lift,b+db*(t+0.25)+lift,a+da*(t+0.25)+lift,BLACK if (row+col)%2 else WHITE)

func gantry():
	var vertices := obj("Service_Corsa" if track == "main_world" else track+"/Landmarks_Corsa")
	var f := forward(156)
	var r := (vertices[1]-vertices[0]).normalized()
	var width := vertices[0].distance_to(vertices[1])
	var h := vertices[3].distance_to(vertices[0])
	var p := (vertices[0]+vertices[2])*0.5 - f*0.18
	panel("Gantry",p,r*width,UP*h,BLACK)
	panel("Gantry",p+UP*(0.1-h*0.5)-f*0.012,r*width,UP*0.18,accent)
	label("Gantry",TRACKS[track][0],p+UP*0.06-f*0.025,r*width*0.64,UP*h*0.48,WHITE)
	for side in [-1,1]:
		for j in 3:
			var pos: Vector3 = p+r*side*(width*0.385+j*0.40)-f*0.018
			panel("Gantry",pos,r*0.23,UP*0.88+r*0.32,accent)
	# Five static, unlit start signal modules on the existing overhead beam.
	var bar := p-UP*(h*0.5+0.37)
	box("Gantry",bar,r*3.55,UP*0.76,f*0.28,BLACK,true)
	for col in range(-2,3):
		for row in [-1,1]:
			var bulb: Vector3 = bar+r*col*0.66+UP*row*0.17-f*0.15
			for i in 6:
				var a := i*TAU/12.0
				var b := a+TAU/12.0
				var c := b+TAU/12.0
				quad("Gantry",bulb,bulb+(r*cos(a)+UP*sin(a))*0.14,bulb+(r*cos(b)+UP*sin(b))*0.14,bulb+(r*cos(c)+UP*sin(c))*0.14,Color("be2428"))

func signs():
	var boards := Node3D.new()
	attach(boards,"Boards")
	for apex in TRACKS[track][2]:
		var turn := 1 if forward(apex+6).dot(right(apex-6)) > 0 else -1
		var distance := 0.0
		var i: int = apex
		for target in [32,50,100,150]:
			if track == "RedGorge" and target != 32:
				continue
			while distance < target:
				distance += centre(i).distance_to(centre(i-1))
				i -= 1
			var j := i
			if distance-target > centre(i).distance_to(centre(i+1))*0.5:
				j += 1
			var edge := road[j*24 + (0 if turn == 1 else 7)]
			var r := right(j)
			var back := -forward(j)
			var foot := edge-r*turn*1.05
			var p := foot+UP*2.07
			var mark := marker(boards,"B%d_%d" % [apex,target],p,back)
			mark.set_meta("station",j)
			mark.set_meta("apex",apex)
			mark.set_meta("distance_m",target)
			box("BoardsMesh",foot+UP*0.69,r*0.10,UP*2.2,back*0.10,STEEL,true)
			box("BoardsMesh",p,r*1.66,UP*0.94,back*0.10,BLACK,true)
			if target == 32:
				for col in [-1,0,1]:
					var tip: Vector3 = p+back*0.066+r*(col*0.45+turn*0.19)
					for sign in [-1,1]:
						var q: Vector3 = tip-r*turn*0.31+UP*sign*0.35
						quad("BoardsMesh",tip,q,q-r*turn*0.18,tip-r*turn*0.18,Color("ffcb25"))
			else:
				panel("BoardsMesh",p+back*0.061,r*1.56,UP*0.85,WHITE)
				label("BoardsMesh",str(target),p+back*0.078,r*(1.22 if target>=100 else 0.87),UP*0.63,BLACK)

func lane(i: int) -> float:
	return -6.0 - 7.2*minf(smoothstep(47,59,i),1.0-smoothstep(164,176,i))

func pits():
	apron = obj("Service_Pass")
	var route := Node3D.new()
	attach(route,"PitLane")
	for i in range(47,176):
		for side in [-1,1]:
			var x: float = lane(i)+side*1.68
			var y: float = lane(i+1)+side*1.68
			var lift := UP*0.046
			quad("PitPaint",surface(i,x)+lift,surface(i,x+0.14)+lift,surface(i+1,y+0.14)+lift,surface(i+1,y)+lift,accent if side==1 else WHITE)
		if i%4 == 3 or i==47:
			var a := surface(i,lane(i))
			var b := surface(i+1,lane(i+1))
			marker(route,"Route%03d" % i,a,b-a)
	for i in range(64,165,8):
		var f := forward(i)
		panel("PitPaint",surface(i,-16.8)+UP*0.05,right(i)*3.45,f*0.13,WHITE)
		label("PitPaint","%02d" % (1+(i-64)/8),surface(i+2,-16.45)+UP*0.049,right(i)*1.45,f*1.8,WHITE)
	for i in [62,110,158]:
		var r := right(i)
		var f := forward(i)
		var p := surface(i,lane(i))+UP*0.05
		label("PitPaint","PIT",p,r*2.25,f*2.25,WHITE)
		var tip: Vector3 = surface(i+2,lane(i))+UP*0.05
		for sign in [-1,1]:
			var q: Vector3 = tip-f*1.5+r*sign*0.93
			quad("PitPaint",tip,q,q-f*0.52,tip-f*0.52,WHITE)

func stand(station: int, side: int, offset: float, depth: float):
	var f := forward(station)
	var out := right(station)*side
	var x := -f*side
	var p := centre(station)+out*offset+UP*1.95
	for section in range(-1,2):
		var front := p+f*section*10.0
		for row in 5:
			var seat := front+out*(row+0.5)+UP*row*0.62
			box("Stand",seat-UP*(depth*0.5),f*10.0,UP*depth,out,STEEL if row%2 else BLACK,true)
			for n in 12:
				if n==6 or rng.randf()<0.18:
					continue
				spectator(seat+f*(n-5.5)*0.78,f,out)
		var fascia := front-out*0.04-UP*0.57
		panel("Stand",fascia,x*9.94,UP*1.04,BLACK)
		panel("Stand",fascia-UP*0.43-out*0.02,x*9.92,UP*0.12,accent)
		label("Stand","RACE THEORY",fascia+UP*0.08-out*0.033,x*6.7,UP*0.58,WHITE)
		for end in [-1,1]:
			var post: Vector3 = front+f*end*4.89+out*4.8
			box("Stand",post+UP*4.43,f*0.16,UP*4.18,out*0.16,STEEL,true)
		var roof := front + UP*6.4 + out*2.4
		box("Stand",roof,f*10.0,UP*0.23,out*5.8,STEEL,true)
		panel("Stand",roof-out*2.92,x*9.99,UP*0.41,accent)

func saltwind_fans():
	# Each bank of twelve seating terraces follows the changing speedway grade.
	var steps := obj("Saltwind/Landmarks_Slate")
	for i in range(0,steps.size(),4):
		var along := steps[i+1]-steps[i]
		var out := steps[i+3]-steps[i]
		var row := (i/4)%12
		if row%2==0:
			for n in 9:
				if rng.randf() < 0.22:
					continue
				spectator(steps[i]+along*(n+0.5)/9.0+out*0.55,along.normalized(),out.normalized())
		if row==0:
			var p := (steps[i]+steps[i+1])*0.5-UP*0.33-out*0.06
			panel("Stand",p,along*0.99,UP*0.72,BLACK)
			label("Stand","SALTWIND" if i%96==0 else "RACE THEORY",p-out*0.03,-along*0.58,UP*0.47,accent if i%96==0 else WHITE)

func spectator(base: Vector3, f: Vector3, out: Vector3):
	fans += 1
	var palette := [accent,WHITE,Color("ae3436"),Color("346488"),Color("efa839"),Color("273341")]
	var shirt: Color = palette[rng.randi_range(0,palette.size()-1)]
	var h := rng.randf_range(0.52,0.68)
	var torso := base+UP*(0.42+h*0.5)
	box("Crowd",base+UP*0.37-out*0.12,f*0.35,UP*0.16,out*0.46,BLACK)
	for side in [-1,1]:
		box("Crowd",base+UP*0.19-out*0.29+f*side*0.105,f*0.13,UP*0.38,out*0.14,STEEL)
		box("Crowd",torso+f*side*0.22-out*0.10,f*0.105,UP*0.40,out*0.20,shirt.darkened(0.15))
	box("Crowd",torso,f*0.38,UP*h,out*0.24,shirt)
	var head := base+UP*(0.54+h)
	box("Crowd",head,f*0.205,UP*0.265,out*0.21,Color("edb787").darkened(rng.randf_range(0.0,0.55)))
	box("Crowd",head+UP*0.10,f*0.223,UP*0.09,out*0.235,BLACK if fans%3 else shirt)
