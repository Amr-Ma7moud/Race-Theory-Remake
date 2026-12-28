extends "res://scripts/ui/touge_button.gd"
## A compact vehicle spec, circuit map or session icon beside the menu choice.

const CircuitCard = preload("res://scripts/ui/touge_circuit_card.gd")
const UI_FONT = preload("res://resources/ui/touge_ui_font.tres")
const DISPLAY_FONT = preload("res://resources/ui/touge_display_font.tres")
const AMBER := Color("ffbd59")
const MUTED := Color("bcc9d7")

enum Kind { VEHICLE, CIRCUIT, FREE_DRIVE, TIME_TRIAL, QUICK_RACE }

var kind: Kind
var detail: String
var caption: String
var route := PackedVector2Array()
var title := Label.new()


func _init(type: Kind, heading: String, subtitle: String, value: String, active: bool) -> void:
	kind = type
	caption = subtitle
	detail = value
	selected = active
	cuts = Vector4(16, 0, 20, 0)
	custom_minimum_size.y = 96 if kind == Kind.VEHICLE else 148
	tooltip_text = heading
	accessibility_name = "%s, %s, %s" % [heading, caption, detail]

	title.text = heading
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_override("font", UI_FONT if kind == Kind.VEHICLE else DISPLAY_FONT)
	var heading_size := 26 if kind == Kind.CIRCUIT else 30
	title.add_theme_font_size_override("font_size", 24 if kind == Kind.VEHICLE else heading_size)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = _text_start()
	title.offset_right = -100 if kind == Kind.VEHICLE else -172
	title.offset_top = 15 if kind == Kind.VEHICLE else 36
	add_child(title)


func _text_start() -> float:
	match kind:
		Kind.VEHICLE: return 40
		Kind.CIRCUIT: return 186
		_: return 132


func _draw() -> void:
	super()
	var ink := AMBER if selected else MUTED
	var mid := size.y * 0.5
	# The solid tab marks the current choice even while another row has focus.
	if selected:
		draw_rect(Rect2(0, 20, 5, size.y - 40), AMBER)
	draw_string(MONO_FONT, Vector2(_text_start(), mid + 26), caption,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)
	if kind == Kind.VEHICLE:
		var badge := Rect2(size.x - 86, mid - 23, 62, 46)
		draw_rect(badge, Color(ink, 0.11))
		draw_rect(badge, Color(ink, 0.6), false, 1.5)
		draw_string(DISPLAY_FONT, badge.position + Vector2(0, 33), detail,
			HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 28, ink)
		return

	if kind == Kind.CIRCUIT:
		draw_set_transform(Vector2(29, mid - 80))
		draw_polyline(route, Color(ink, 0.12), 9, true)
		draw_polyline(route, ink, 3, true)
		draw_circle(route[0], 5, Color.WHITE)
		draw_set_transform(Vector2.ZERO)
	else:
		_draw_mode_icon(Vector2(77, mid), ink)

	var right := size.x - 166
	draw_line(Vector2(right, mid - 30), Vector2(right, mid + 30), Color(ink, 0.32), 2)
	draw_string(UI_FONT, Vector2(right, mid - 8), "SESSION" if kind in [Kind.FREE_DRIVE, Kind.QUICK_RACE] else "BEST LAP",
		HORIZONTAL_ALIGNMENT_CENTER, 152, 16, MUTED)
	draw_string(MONO_FONT, Vector2(right, mid + 24), detail, HORIZONTAL_ALIGNMENT_CENTER, 152, 22)


func _draw_mode_icon(center: Vector2, ink: Color) -> void:
	if kind == Kind.QUICK_RACE:
		draw_line(center + Vector2(-25, -26), center + Vector2(-25, 31), ink, 4)
		for i in 5:
			for j in 3:
				if (i + j) % 2 == 0:
					draw_rect(Rect2(center + Vector2(-24 + i * 10, -25 + j * 10), Vector2(10, 10)), ink)
		return
	if kind == Kind.TIME_TRIAL:
		draw_arc(center, 30, 0, TAU, 48, ink, 4, true)
		draw_line(center + Vector2(-9, -38), center + Vector2(9, -38), ink, 5, true)
		draw_line(center, center + Vector2(14, -16), ink, 4, true)
		draw_circle(center, 4, ink)
	else:
		for side in [-1, 1]:
			draw_line(center + Vector2(side * 10, -28), center + Vector2(side * 32, 28), ink, 4, true)
		draw_dashed_line(center + Vector2(0, -28), center + Vector2(0, 28), ink, 4, 10)
