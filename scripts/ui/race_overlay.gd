extends CanvasLayer
## A single countdown and results surface per race. Only results take focus.

signal retry_requested
signal garage_requested
signal tracks_requested
signal menu_requested

const Field = preload("res://scripts/racing/race_field.gd")
const Glass = preload("res://scripts/ui/touge_draw.gd")
const Action = preload("res://scripts/ui/race_button.gd")
const UI = preload("res://resources/ui/touge_ui_font.tres")
const DISPLAY = preload("res://resources/ui/touge_display_font.tres")
const MONO = preload("res://resources/ui/hud_mono_font.tres")
const AMBER := Color("efae49")
const MUTED := Color("afbfce")
const WHITE := Color("f5f7fa")
const WIDTH := 1024.0

var retry_button: Button
var garage_button: Button
var tracks_button: Button
var menu_button: Button
var results_visible := false

var _countdown := Label.new()
var _shade := ColorRect.new()
var _board := Control.new()
var _actions := HBoxContainer.new()
var _circuit := ""
var _rows := []
var _rank := 0


func _ready() -> void:
	layer = 12
	add_child(_countdown)
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown.add_theme_font_override("font", DISPLAY)
	_countdown.add_theme_color_override("font_outline_color", Color("101820dc"))
	_countdown.add_theme_constant_override("outline_size", 12)
	_countdown.hide()

	_shade.color = Color("050b13cc")
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.hide()
	_shade.add_child(_board)
	_board.draw.connect(_draw_board)
	_board.add_child(_actions)
	_actions.add_theme_constant_override("separation", 20)
	retry_button = _button("RETRY", retry_requested)
	garage_button = _button("CHANGE CAR", garage_requested)
	tracks_button = _button("CHANGE TRACK", tracks_requested)
	menu_button = _button("MAIN MENU", menu_requested)
	_shade.resized.connect(_layout)
	_layout()


func _button(caption: String, action: Signal) -> Button:
	var button := Action.new(caption, 21)
	button.custom_minimum_size.y = 60
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action.emit)
	_actions.add_child(button)
	return button


func _layout() -> void:
	var viewport := _shade.size
	_countdown.size = viewport
	_countdown.position = Vector2(0, -viewport.y * 0.17)
	_countdown.add_theme_font_size_override("font_size", maxi(24, roundi(viewport.y * 0.16)))
	var height := 306.0 + 58.0 * _rows.size()
	var factor := minf(1.2, minf(viewport.x / WIDTH, viewport.y / height) * 0.9)
	_board.size = Vector2(WIDTH, height)
	_board.scale = Vector2.ONE * factor
	_board.position = (viewport - _board.size * factor) * 0.5
	_actions.position = Vector2(40, height - 96)
	_actions.size = Vector2(WIDTH - 80, 60)


func show_countdown(text: String) -> void:
	if not results_visible and _countdown.text == text:
		return
	if results_visible:
		results_visible = false
		_shade.hide()
	_countdown.visible = not text.is_empty()
	_countdown.text = text
	_countdown.add_theme_color_override("font_color", Color("51d88a") if text.begins_with("GO") else AMBER)


func show_results(field: Field, circuit_name: String) -> void:
	if results_visible:
		return
	results_visible = true
	_countdown.hide()
	_circuit = circuit_name.to_upper()
	_rows.clear()
	for racer in field.standings:
		var driver := "YOU"
		if racer.slot == 1:
			_rank = _rows.size() + 1
		else:
			var method := "RACING LINE" if racer.driver is Field.RacingLine else "WAYPOINT"
			if racer.driver is Field.RL and not racer.driver.fallback:
				method = "RL"
			driver = "AI %02d     %s" % [racer.slot - 1, method]
		var total := ("~" if racer.projected else "") + _time(racer.finish)
		_rows.append([driver, _time(racer.tracker.best_time), total, racer.car.model.definition.display_name])
	_layout()
	_board.queue_redraw()
	_shade.show()
	retry_button.grab_focus()


static func _time(seconds: float) -> String:
	if seconds < 0:
		return "--:--.---"
	var ms := roundi(seconds * 1000)
	return "%02d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]


func _draw_board() -> void:
	Glass.draw_chamfer_box(_board, _board.size, Vector4(30, 4, 30, 4),
		Color("101820fa"), Color("1b2836f5"), Color("58616b"), 1.5)
	_board.draw_string(UI, Vector2(42, 46), "QUICK RACE    /    " + _circuit, HORIZONTAL_ALIGNMENT_LEFT, 700, 21, AMBER)
	_board.draw_string(DISPLAY, Vector2(40, 110), "RACE RESULTS", HORIZONTAL_ALIGNMENT_LEFT, 690, 58, WHITE)
	_board.draw_string(DISPLAY, Vector2(740, 110), "P%d / %d" % [_rank, _rows.size()], HORIZONTAL_ALIGNMENT_RIGHT, 240, 54, AMBER)
	if _rows.any(func(row): return row[2].begins_with("~")):
		_board.draw_string(UI, Vector2(740, 46), "~ ESTIMATED", HORIZONTAL_ALIGNMENT_RIGHT, 240, 19, MUTED)
	_draw_row(160, "POS", ["DRIVER / CAR", "BEST LAP", "TOTAL TIME"], MUTED, 19)
	for i in _rows.size():
		var y := 178.0 + i * 58.0
		var player := i + 1 == _rank
		_board.draw_rect(Rect2(40, y, WIDTH - 80, 54), Color("efae4925") if player else Color("ffffff08"))
		if player:
			_board.draw_rect(Rect2(40, y, 5, 54), AMBER)
		_draw_row(y + 36, "%02d" % (i + 1), _rows[i], AMBER if player else WHITE, 25)


func _draw_row(y: float, place: String, row: Array, color: Color, font_size: int) -> void:
	_board.draw_string(MONO, Vector2(60, y), place, HORIZONTAL_ALIGNMENT_LEFT, 72, font_size, color)
	if row.size() > 3:
		_board.draw_string(UI, Vector2(150, y - 11), row[0], HORIZONTAL_ALIGNMENT_LEFT, 390, 18, color)
		var car_name: String = row[3]
		var size := 20
		while size > 14 and UI.get_string_size(car_name, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 390:
			size -= 1
		_board.draw_string(UI, Vector2(150, y + 11), car_name, HORIZONTAL_ALIGNMENT_LEFT, 390, size, color)
	else:
		_board.draw_string(UI, Vector2(150, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, 390, font_size, color)
	_board.draw_string(MONO, Vector2(550, y), row[1], HORIZONTAL_ALIGNMENT_RIGHT, 180, font_size, color)
	_board.draw_string(MONO, Vector2(780, y), row[2], HORIZONTAL_ALIGNMENT_RIGHT, 180, font_size, color)
