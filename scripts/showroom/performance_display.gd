extends Control

signal action_requested(key: Key)

const Definition = preload("res://scripts/vehicles/vehicle_definition.gd")
const ButtonSkin = preload("res://scripts/ui/touge_button.gd")
const Glass = preload("res://scripts/ui/touge_draw.gd")
const TITLE = preload("res://resources/ui/touge_display_font.tres")
const UI = preload("res://resources/ui/touge_ui_font.tres")
const WHITE := Color("f5f7fa")
const MUTED := Color("b8c8d4")
const AMBER := Color("efae49")

var current: Definition
var _number := 0
var _count := 0
var _buttons := {}
var _area := Vector2.ZERO
var _factor := 1.0


func _ready() -> void:
	for key in [KEY_LEFT, KEY_RIGHT, KEY_ESCAPE, KEY_SPACE, KEY_P, KEY_W, KEY_ENTER]:
		var button := ButtonSkin.new()
		button.show_chevron = false
		button.focus_mode = FOCUS_NONE
		button.cuts = Vector4(12, 0, 12, 0)
		button.is_primary = key == KEY_ENTER
		var label := Label.new()
		label.name = "Caption"
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", UI)
		label.add_theme_font_size_override("font_size", 21 if key in [KEY_LEFT, KEY_RIGHT] else 16)
		label.add_theme_color_override("font_color", WHITE)
		button.add_child(label)
		label.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		button.pressed.connect(action_requested.emit.bind(key))
		add_child(button)
		_buttons[key] = button
	resized.connect(_layout)
	_layout()


func _place(key: Key, caption: String, x: float, y: float, width: float, height := 48.0) -> void:
	var button: Button = _buttons[key]
	button.get_node("Caption").text = caption
	button.accessibility_name = caption
	button.scale = Vector2.ONE * _factor
	button.size = Vector2(width, height)
	button.position = Vector2(x, y) * _factor


func _layout() -> void:
	_factor = maxf(0.01, minf(size.x / 1600, size.y / 900))
	_area = size / _factor
	var y := _area.y - 78
	_place(KEY_LEFT, "◀", 38, _area.y / 2 - 34, 56, 68)
	_place(KEY_RIGHT, "▶", _area.x - 94, _area.y / 2 - 34, 56, 68)
	_place(KEY_ESCAPE, "BACK   ESC", 44, y, 140)
	_place(KEY_SPACE, "FLIP VIEW   SPACE", 196, y, 204)
	_place(KEY_P, "PANELS   P", 412, y, 148)
	_place(KEY_W, "WHEELS   W", 572, y, 152)
	_place(KEY_ENTER, "SELECT CAR    ENTER", _area.x - 294, y, 250)
	queue_redraw()


func show_entry(entry: Definition, index: int, count: int) -> void:
	current = entry
	_number = index + 1
	_count = count
	queue_redraw()


func set_panels(active: bool) -> void:
	_buttons[KEY_P].selected = active


func set_wheels(active: bool) -> void:
	_buttons[KEY_W].selected = active


func _text(value: String, x: float, y: float, pixels: int, color := WHITE, font: Font = UI) -> void:
	draw_string(font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _panel(x: float, y: float, width: float, height: float) -> void:
	draw_set_transform(Vector2(x, y) * _factor, 0, Vector2.ONE * _factor)
	Glass.draw_chamfer_box(self, Vector2(width, height), Vector4(19, 0, 19, 0),
		Color("101922f5"), Color("182330dd"), Color("78879599"), 1.4)


func _draw() -> void:
	if not current:
		return
	var stats := current.stats
	var title := current.display_name.to_upper().replace("(1994)", "’94")
	var title_width := TITLE.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
	var width := clampf(title_width + 66, 530, _area.x - 425)
	_panel(44, 36, width, 145)
	draw_line(Vector2(0, 19), Vector2(0, 145), AMBER, 4)
	_text("SHOWROOM", 26, 35, 19, AMBER)
	_text("%02d  /  %02d" % [_number, _count], 170, 35, 18, MUTED)
	var font_size := mini(46, floori(46 * (width - 57) / maxf(1, title_width)))
	_text(title, 24, 89, font_size, WHITE, TITLE)
	if not stats:
		return
	_text("#%03d     /     %s     /     %d GEARS     /     %d Nm" % [
		current.catalog_id, stats.drive, stats.gears, stats.torque_nm], 27, 123, 18, MUTED)

	_panel(_area.x - 278, 36, 234, 110)
	var center := Vector2(58, 56)
	for i in 25:
		var a := deg_to_rad(136 + i * 10.8)
		var color := AMBER if i * 4 < stats.overall() else Color("485865")
		draw_arc(center, 37, a, a + 0.14, 4, color, 7, true)
	draw_string(TITLE, Vector2(16, 66), str(stats.overall()), HORIZONTAL_ALIGNMENT_CENTER, 84, 29)
	_text("OVERALL", 113, 49, 19, WHITE)
	_text("RATING", 113, 76, 19, AMBER)

	var data := [
		["TOP SPEED", "%d km/h" % stats.top_speed_kmh],
		["0–100 KM/H", "%.1f s" % stats.sprint_seconds],
		["100–0 KM/H", "%.1f m" % stats.stopping_metres],
		["HANDLING", "%d / 100" % stats.handling],
		["POWER", "%d hp" % stats.power_hp],
		["MASS", "%d kg" % stats.mass_kg],
	]
	_panel(44, _area.y - 196, _area.x - 88, 96)
	var column := (_area.x - 88) / data.size()
	for i in data.size():
		var x := column * i
		if i > 0:
			draw_line(Vector2(x, 20), Vector2(x, 76), Color("52616b"), 1.5)
		draw_string(UI, Vector2(x, 34), data[i][0], HORIZONTAL_ALIGNMENT_CENTER, column, 17, MUTED)
		draw_string(TITLE, Vector2(x, 73), data[i][1], HORIZONTAL_ALIGNMENT_CENTER, column, 30, WHITE)
	draw_line(Vector2(19, 0), Vector2(column, 0), AMBER, 3)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _factor)
	_text("DRAG TO ORBIT   /   SCROLL TO ZOOM   /   S  HIDE HUD", _area.x - 790, _area.y - 48, 15, WHITE)
