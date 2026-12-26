@tool
class_name TougeHeader
extends Control

const DISPLAY_FONT = preload("res://resources/ui/touge_display_font.tres")
const UI_FONT = preload("res://resources/ui/touge_ui_font.tres")

@export var title := "RACE THEORY":
	set(value):
		title = value
		queue_redraw()
@export var subtitle := "FERNRUN PASS · DUSK":
	set(value):
		subtitle = value
		queue_redraw()


func _draw() -> void:
	# Coordinates follow the 1024 x 576 design.
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * 1.875)
	var amber := Color("efb34f")
	var panel := PackedVector2Array([
		Vector2(-2,54), Vector2(394,54), Vector2(387,94), Vector2(370,110),
		Vector2(295,110), Vector2(273,132), Vector2(-2,132)])
	draw_colored_polygon(panel, Color("131d25e6"))
	draw_polyline(panel, Color("74808a99"), 1, true)
	draw_polyline(PackedVector2Array([Vector2(135,43),Vector2(141,49),Vector2(194,49)]), amber, 1, true)
	var notch := PackedVector2Array([Vector2(291,122),Vector2(297,116),Vector2(326,116),Vector2(320,122)])
	draw_line(Vector2(295,119), Vector2(322,119), Color(amber,0.16), 14, true)
	draw_colored_polygon(notch, amber)

	var center := Vector2(91,87)
	var start := deg_to_rad(-220)
	var end := deg_to_rad(-44)
	draw_arc(center, 49, start, end, 64, Color("343535"), 9, true)
	for width in [20, 12, 6]:
		draw_arc(center, 44, start, end, 64, Color(amber,0.09), width, true)
	draw_arc(center, 44, start, end, 64, amber, 1.5, true)
	for i in 16:
		var dir := Vector2.from_angle(lerpf(start, end, i / 15.0))
		draw_line(center + dir * (37 if i % 3 == 0 else 40), center + dir * 44,
			amber if i < 13 else Color("ed7540"), 1, true)
	draw_line(Vector2(57,116), Vector2(84,92), amber, 1.8, true)

	draw_set_transform(Vector2(90,98) * 1.875, 0, Vector2(0.89,1.0))
	draw_string(DISPLAY_FONT, Vector2.ZERO, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 80)
	draw_set_transform(Vector2(90,119) * 1.875, 0, Vector2(0.88,0.94))
	draw_string(UI_FONT, Vector2.ZERO, subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color("bbc2c7"))
