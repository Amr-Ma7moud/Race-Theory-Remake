extends CanvasLayer

signal restart_requested
signal settings_changed
signal graphics_changed

const SettingsPanelScene = preload("res://scenes/settings_panel.tscn")

@onready var resume_btn: Button = $Control/MarginContainer/VBoxContainer/resume
@onready var restart_btn: Button = $Control/MarginContainer/VBoxContainer/restart
@onready var settings_btn: Button = $Control/MarginContainer/VBoxContainer/settings
@onready var quit_race_btn: Button = $Control/MarginContainer/VBoxContainer/quit_race
@onready var _quit_confirm_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/HBoxContainer/confirm
@onready var _quit_deny_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/HBoxContainer/deny

@onready var confirm_quit_box: TougeBadge = $Control/confirm_quit
@onready var quit_back_drop: ColorRect = $Control/QuitBackdrop

@onready var _quit_close_btn: Button = $Control/confirm_quit/Margin/VBoxContainer/Header/Close
@onready var _menu_wrap: Control = $Control/MarginContainer

var _menu_buttons: Array[Button]
var _settings_panel: Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	hide()
	_menu_buttons = [resume_btn, restart_btn, settings_btn, quit_race_btn]
	for btn in _menu_buttons:
		btn.focus_entered.connect(_highlight_menu.bind(btn))
		btn.mouse_entered.connect(btn.grab_focus)
	for btn in [_quit_confirm_btn, _quit_deny_btn, _quit_close_btn]:
		btn.mouse_entered.connect(btn.grab_focus)

	_settings_panel = SettingsPanelScene.instantiate()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.use_backdrop = false
	add_child(_settings_panel)
	_settings_panel.graphics_changed.connect(graphics_changed.emit)
	_settings_panel.settings_changed.connect(func(): settings_changed.emit())
	_settings_panel.closed.connect(_on_settings_closed)

	resume_btn.pressed.connect(_resume)
	restart_btn.pressed.connect(_on_restart_pressed)
	settings_btn.pressed.connect(_open_settings)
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
	if _settings_panel and _settings_panel.visible:
		_settings_panel.hide()
	_menu_wrap.show()
	quit_back_drop.hide()
	confirm_quit_box.hide()
	for btn in _menu_buttons:
		btn.focus_mode = Control.FOCUS_ALL
	hide()
	get_tree().paused = false


func _open_settings() -> void:
	for btn in _menu_buttons:
		btn.focus_mode = Control.FOCUS_NONE
	_menu_wrap.hide()
	_settings_panel.open_panel()


func _on_settings_closed() -> void:
	_menu_wrap.show()
	for btn in _menu_buttons:
		btn.focus_mode = Control.FOCUS_ALL
	settings_btn.grab_focus()


func _on_restart_pressed() -> void:
	close_menu()
	restart_requested.emit()

func open_menu() -> void:
	show()
	_menu_wrap.show()
	if _settings_panel:
		_settings_panel.hide()
	for btn in _menu_buttons:
		btn.focus_mode = Control.FOCUS_ALL
	get_tree().paused = true
	resume_btn.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		if _settings_panel and _settings_panel.visible:
			return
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
