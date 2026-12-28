extends VBoxContainer

signal race_requested
signal back_requested

const ButtonStyle = preload("res://scripts/ui/race_button.gd")
const FONT = preload("res://resources/ui/touge_ui_font.tres")
const Pace = preload("res://scripts/racing/race_pace.gd")
const RL = preload("res://scripts/racing/rl/driver.gd")
var start_button: Button
var _note := Label.new()


static func options_for(path := RL.MODEL) -> Array:
	var choices := ["Waypoint", "Mixed", "Racing Line"]
	if RL.read_policy(path):
		choices.append("RL")
	return choices


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_choice("LAPS", [1, 2, 3, 4, 5], GameSession.race_laps, func(value): GameSession.race_laps = value)
	_choice("OPPONENTS", [1, 2, 3, 4], GameSession.race_opponents, _set_opponents)
	_choice("DIFFICULTY", Pace.LEVELS, GameSession.race_difficulty, _set_difficulty)
	_choice("AI DRIVER", options_for(), GameSession.race_driver, func(value): GameSession.race_driver = value)
	_note.add_theme_font_override("font", FONT)
	_note.add_theme_font_size_override("font_size", 21)
	_note.add_theme_color_override("font_color", Color("bec9d1"))
	add_child(_note)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	add_child(actions)
	var back := _button("BACK", 170)
	actions.add_child(back)
	back.pressed.connect(back_requested.emit)
	start_button = _button("START RACE", 300)
	start_button.size_flags_horizontal = SIZE_EXPAND_FILL
	start_button.selected = true
	actions.add_child(start_button)
	start_button.pressed.connect(race_requested.emit)
	start_button.grab_focus()


func _set_opponents(value: int) -> void:
	GameSession.race_opponents = value
	_set_difficulty(GameSession.race_difficulty)


func _set_difficulty(value: String) -> void:
	GameSession.race_difficulty = value
	var position := Pace.grid_position(value, GameSession.race_opponents)
	var tips := {
		"Easy": "Relaxed pace · Room for mistakes",
		"Medium": "Steady rivals · Mistakes cost places",
		"Hard": "Close racing · Late braking",
		"Impossible": "Elite rivals · Race-tuned cars",
	}
	_note.text = "P%d / %d   ·   %s" % [position, GameSession.race_opponents + 1, tips[value]]


func _button(caption: String, width: float) -> ButtonStyle:
	var button := ButtonStyle.new(caption, 24)
	button.custom_minimum_size = Vector2(width, 68)
	return button


func _choice(title: String, values: Array, current: Variant, changed: Callable) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = title
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 24)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	var previous := _button("−", 74)
	var next := _button("+", 74)
	var value := Label.new()
	value.custom_minimum_size.x = 185
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.add_theme_font_override("font", FONT)
	value.add_theme_font_size_override("font_size", 24)
	value.add_theme_color_override("font_color", Color("ffbd59"))
	row.add_child(previous)
	row.add_child(value)
	row.add_child(next)
	var cycle := func(step: int):
		var index := posmod(int(value.get_meta("index")) + step, values.size())
		value.set_meta("index", index)
		value.text = str(values[index]).to_upper()
		changed.call(values[index])
	value.set_meta("index", maxi(0, values.find(current)))
	cycle.call(0)
	previous.pressed.connect(cycle.bind(-1))
	next.pressed.connect(cycle.bind(1))
