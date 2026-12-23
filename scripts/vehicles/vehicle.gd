extends Node3D

const Definition = preload("res://scripts/vehicles/vehicle_definition.gd")
const Panels = preload("res://scripts/vehicles/components/panel_motion.gd")
const Wheel = preload("res://scripts/vehicles/components/wheel_assembly.gd")
const CORNERS := ["FL", "FR", "RL", "RR"]

var definition: Definition
var panels: Panels
var wheels: Array[Wheel] = []
var body_bounds: AABB


func attach_visual(visual: Node3D) -> void:
	add_child(visual)
	var player := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player and player.has_animation("Showcase"):
		panels = Panels.new()
		add_child(panels)
		panels.bind(player)
	var rotors: Array[MeshInstance3D] = []
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		if child.name.begins_with("Body"):
			var box: AABB = visual.transform * child.transform * child.get_aabb()
			body_bounds = body_bounds.merge(box) if body_bounds.has_surface() else box
	for corner in CORNERS:
		var rotor := visual.find_child("Spin" + corner, true, false) as MeshInstance3D
		if not rotor or rotor.get_aabb().size.y <= 0:
			return
		rotors.append(rotor)
	for i in CORNERS.size():
		var corner: String = CORNERS[i]
		var carrier := visual.find_child("Carrier" + corner, true, false) as MeshInstance3D
		var rotor := rotors[i]
		# Move from source coordinates to metres before creating each pivot.
		for part in [rotor, carrier]:
			if part:
				var local: Transform3D = visual.transform * part.transform
				part.owner = null
				part.reparent(self, false)
				part.transform = local
		var wheel := Wheel.new()
		add_child(wheel)
		wheel.bind(corner, rotor, carrier)
		wheels.append(wheel)


func create_body_proxy() -> CollisionShape3D:
	# Caller owns the proxy. The showroom never adds physics bodies.
	if not body_bounds.has_volume():
		return null
	var shape := BoxShape3D.new()
	shape.size = body_bounds.size
	var proxy := CollisionShape3D.new()
	proxy.shape = shape
	proxy.position = body_bounds.get_center()
	return proxy
