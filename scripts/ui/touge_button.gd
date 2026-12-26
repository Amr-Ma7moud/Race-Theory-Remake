@tool
class_name TougeButton
extends Button
## Touge Dusk machined smoked-glass button with 45-degree chamfered bevels and amber glow.

const TougeDraw = preload("res://scripts/ui/touge_draw.gd")
const MONO_FONT = preload("res://resources/ui/hud_mono_font.tres")

@export var cuts: Vector4 = Vector4(0.0, 6.0, 22.0, 0.0):
	set(value):
		cuts = value
		queue_redraw()
@export var is_primary: bool = false:
	set(value):
		is_primary = value
		queue_redraw()
@export var show_chevron: bool = true:
	set(value):
		show_chevron = value
		queue_redraw()
@export var selected: bool = false:
	set(value):
		if selected == value:
			return
		selected = value
		_sync_label_style()
		queue_redraw()
@export var keycap: String = "":
	set(value):
		keycap = value
		queue_redraw()

var _hovered := false


func _ready() -> void:
	flat = true
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, empty)
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	focus_entered.connect(_on_focus_or_press_changed)
	focus_exited.connect(_on_focus_or_press_changed)
	button_down.connect(_on_focus_or_press_changed)
	button_up.connect(_on_focus_or_press_changed)
	_sync_label_style()


func _on_hover_changed(state: bool) -> void:
	_hovered = state
	_sync_label_style()
	queue_redraw()


func _on_focus_or_press_changed() -> void:
	_sync_label_style()
	queue_redraw()


func _is_lit() -> bool:
	if show_chevron and has_node("MarginContainer/Label"):
		return selected
	return selected or _hovered or has_focus()


func _sync_label_style() -> void:
	if is_primary:
		return
	var margin := get_node_or_null("MarginContainer") as MarginContainer
	var lbl := get_node_or_null("MarginContainer/Label") as Label
	var lit := _is_lit()
	if margin and lbl and show_chevron:
		margin.add_theme_constant_override("margin_left", 68 if lit else 40)
	if lbl:
		lbl.add_theme_color_override(
			"font_color",
			Color("efac44") if lit else Color(0.95, 0.97, 1.0, 0.94)
		)


func _draw() -> void:
	var lit := _is_lit()
	var main_row := show_chevron and has_node("MarginContainer/Label")
	var bounds := size
	if main_row and not lit:
		bounds.x -= 40
	var bevel := Vector4(25, 0, 28, 0) if main_row else cuts
	var warm := lit or is_primary
	var amber := Color("efae49")
	var left := Color("422c14ef") if warm else Color("151c23fa")
	var right := Color("45341dce") if warm else Color("232c36ed")
	if button_pressed or (is_primary and lit):
		left = Color("86521a")
	if warm:
		var outline := TougeDraw.chamfer_rect(bounds, bevel)
		outline.append(outline[0])
		for width in [38, 29, 22, 16, 12, 8, 5]:
			draw_polyline(outline, Color(amber, 0.066), width, true)
	TougeDraw.draw_chamfer_box(self, bounds, bevel, left, right,
		amber if warm else Color("58616bb0"), 2.4 if warm else 1.7)

	if main_row:
		var corner := bounds - Vector2(15, 11)
		var line_color := Color("ffffff55")
		draw_line(corner - Vector2(86,0), corner - Vector2(74,0), line_color, 1.6, true)
		draw_polyline(PackedVector2Array([corner - Vector2(68,0), corner - Vector2(19,0),
			corner - Vector2(0,19)]), line_color, 1.6, true)
	if show_chevron and not is_primary and lit:
		var tip := Vector2(48 if main_row else 24, bounds.y * 0.5)
		var arm := Vector2(13,13) if main_row else Vector2(7,7)
		draw_polyline(PackedVector2Array([tip - arm, tip, tip + Vector2(-arm.x, arm.y)]), amber, 4, true)
	if keycap != "":
		var cap := Rect2(bounds.x - 113, (bounds.y - 30) / 2, 77, 30)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("36250dab")
		style.border_color = amber
		style.set_border_width_all(2)
		style.set_corner_radius_all(4)
		draw_style_box(style, cap)
		draw_string(MONO_FONT, cap.position + Vector2(0,22), keycap,
			HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 20, amber)
