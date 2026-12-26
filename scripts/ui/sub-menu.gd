extends CanvasLayer

signal restart_requested

@onready var resume_btn: Button = $Control/MarginContainer/VBoxContainer/resume
@onready var restart_btn: Button = $Control/MarginContainer/VBoxContainer/restart
@onready var settings_btn: Button = $Control/MarginContainer/VBoxContainer/settings
@onready var quit_race_btn: Button = $Control/MarginContainer/VBoxContainer/quit_race
@onready var _quit_confirm_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/HBoxContainer/confirm
@onready var _quit_deny_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/HBoxContainer/deny

@onready var confirm_quit_box: TougeBadge = $Control/confirm_quit
@onready var quit_back_drop: ColorRect = $Control/QuitBackdrop

@onready var _quit_close_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/Header/Close

var _menu_buttons: Array[Button]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	hide()
	for btn in [settings_btn]:
		btn.disabled = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.modulate.a = 0.45
	_menu_buttons = [resume_btn, restart_btn, quit_race_btn]
	for btn in _menu_buttons:
		btn.focus_entered.connect(_highlight_menu.bind(btn))
		btn.mouse_entered.connect(btn.grab_focus)
	for btn in [_quit_confirm_btn, _quit_deny_btn, _quit_close_btn]:
		btn.mouse_entered.connect(btn.grab_focus)

	resume_btn.pressed.connect(_resume)
	restart_btn.pressed.connect(_on_restart_pressed)
	quit_race_btn.pressed.connect(show_confirm_quit)
	_quit_confirm_btn.pressed.connect(confirm_quit)
	_quit_deny_btn.pressed.connect(hide_confirm_quit)
	_quit_close_btn.pressed.connect(hide_confirm_quit)


func _highlight_menu(target: Button) -> void:
	for btn in _menu_buttons:
		btn.selected = btn == target

func _resume() -> void:
	close_menu()


func close_menu() -> void:
	quit_back_drop.hide()
	confirm_quit_box.hide()
	for btn in _menu_buttons:
		btn.focus_mode = Control.FOCUS_ALL
	hide()
	get_tree().paused = false


func _on_restart_pressed() -> void:
	close_menu()
	restart_requested.emit()

func open_menu() -> void:
	show()
	get_tree().paused = true
	resume_btn.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if confirm_quit_box.visible:
			hide_confirm_quit()
		else:
			_resume()

func show_confirm_quit() -> void:
	for btn in _menu_buttons:
		btn.focus_mode = Control.FOCUS_NONE
	quit_back_drop.show()
	confirm_quit_box.show()
	_quit_deny_btn.grab_focus()

func hide_confirm_quit() -> void:
	quit_back_drop.hide()
	confirm_quit_box.hide()
	for btn in _menu_buttons:
		btn.focus_mode = Control.FOCUS_ALL
	quit_race_btn.grab_focus()

func confirm_quit() -> void:
	_resume()
	LoadingScreen.load_main_menu()
