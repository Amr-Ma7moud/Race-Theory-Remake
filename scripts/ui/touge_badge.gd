@tool
class_name TougeBadge
extends PanelContainer
## Chamfered dark titanium panel background for nameplates and overlay drawers.

const TougeDraw = preload("res://scripts/ui/touge_draw.gd")

@export var cuts: Vector4 = Vector4(14.0, 4.0, 14.0, 4.0):
	set(value):
		cuts = value
		queue_redraw()
@export var accent_border: bool = false:
	set(value):
		accent_border = value
		queue_redraw()


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func _draw() -> void:
	var border := Color(0.98, 0.65, 0.12, 0.78) if accent_border else Color(0.40, 0.48, 0.60, 0.45)
	TougeDraw.draw_chamfer_box(
		self,
		size,
		cuts,
		Color(0.05, 0.08, 0.12, 0.84),
		Color(0.10, 0.14, 0.20, 0.74),
		border,
		1.25
	)
	draw_line(
		Vector2(maxf(cuts.x, 4.0), 1.5),
		Vector2(size.x - maxf(cuts.y, 4.0), 1.5),
		Color(0.75, 0.84, 0.96, 0.15),
		1.0,
		true
	)
