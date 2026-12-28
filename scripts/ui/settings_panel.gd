extends Control
## Shared Touge Dusk settings overlay used by both Main Menu and Pause Sub-Menu.

enum Tab { GRAPHICS, AUDIO, GAMEPLAY, CONTROLS }

signal settings_changed
signal graphics_changed
signal closed

const TougeBadgeScript = preload("res://scripts/ui/touge_badge.gd")
const TougeButtonScript = preload("res://scripts/ui/touge_button.gd")
const UI_FONT = preload("res://resources/ui/touge_ui_font.tres")
const DISPLAY_FONT = preload("res://resources/ui/touge_display_font.tres")
const MONO_FONT = preload("res://resources/ui/hud_mono_font.tres")

const AMBER := Color("efae49")
const WHITE := Color("f5f7fa")
const MUTED := Color("9aa9b8")
const RED := Color("ff545c")
const GREEN := Color("51d88a")

const TAB_DEFS := [
	{"tab": Tab.GRAPHICS, "label": "GRAPHICS", "subtitle": "DISPLAY, SCALING & QUALITY"},
	{"tab": Tab.AUDIO, "label": "AUDIO", "subtitle": "MIXER LEVELS BY BUS"},
	{"tab": Tab.GAMEPLAY, "label": "GAMEPLAY", "subtitle": "STEERING, CAMERA & HUD"},
	{"tab": Tab.CONTROLS, "label": "CONTROLS", "subtitle": "KEY BINDINGS & SHORTCUTS"},
]

var active_tab: Tab = Tab.GRAPHICS
var use_backdrop := true:
	set(value):
		use_backdrop = value
		if _backdrop:
			_backdrop.visible = value
var _capturing_action: StringName = &""
var _status_message := ""
var _status_color := MUTED
var _default_hint := "Use Arrow Keys or Mouse to adjust. Esc returns."
var _tab_buttons: Array[Button] = []
var _row_actions: Dictionary = {} # Control -> {left: Callable, right: Callable, desc: String}

var _backdrop: ColorRect
var _scaler: Control
var _subtitle_lbl: Label
var _close_btn: Button
var _list: VBoxContainer
var _desc_lbl: Label
var _reset_btn: Button
var _done_btn: Button
var _scroll: ScrollContainer


func _ready() -> void:
	settings_changed.connect(get_node("/root/ProfileStore").changed)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_build_ui()
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	if not _scaler:
		return
	var vp := get_viewport().get_visible_rect().size
	var factor := minf(vp.x / 1920.0, vp.y / 1080.0)
	_scaler.scale = Vector2.ONE * factor
	_scaler.size = vp / maxf(factor, 0.001)


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.03, 0.05, 0.78)
	_backdrop.visible = use_backdrop
	_backdrop.gui_input.connect(_on_backdrop_input)
	add_child(_backdrop)

	_scaler = Control.new()
	_scaler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scaler)

	var panel := TougeBadgeScript.new()
	panel.cuts = Vector4(22.0, 6.0, 22.0, 6.0)
	panel.accent_border = true
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1060.0, 700.0)
	panel.offset_left = -530.0
	panel.offset_top = -350.0
	panel.offset_right = 530.0
	panel.offset_bottom = 350.0
	_scaler.add_child(panel)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 16)
	margin.add_child(root_box)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_box.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_override("font", DISPLAY_FONT)
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", AMBER)
	title_box.add_child(title)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.add_theme_font_override("font", MONO_FONT)
	_subtitle_lbl.add_theme_font_size_override("font_size", 13)
	_subtitle_lbl.add_theme_color_override("font_color", MUTED)
	title_box.add_child(_subtitle_lbl)

	_close_btn = _make_action_button("ESC", Vector2(96.0, 40.0), false)
	_close_btn.pressed.connect(close_panel)
	header.add_child(_close_btn)

	# Tabs
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 10)
	root_box.add_child(tab_bar)

	_tab_buttons.clear()
	for def in TAB_DEFS:
		var t_btn := _make_action_button(def["label"], Vector2(0.0, 44.0), false)
		t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_btn.pressed.connect(select_tab.bind(def["tab"]))
		tab_bar.add_child(t_btn)
		_tab_buttons.append(t_btn)

	root_box.add_child(_make_divider())

	# Scrollable settings list
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_box.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	_scroll.add_child(_list)

	root_box.add_child(_make_divider())

	# Footer: description / transient status + Reset / Done
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	root_box.add_child(footer)

	_desc_lbl = Label.new()
	_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.custom_minimum_size = Vector2(0.0, 46.0)
	_desc_lbl.add_theme_font_override("font", UI_FONT)
	_desc_lbl.add_theme_font_size_override("font_size", 15)
	_desc_lbl.add_theme_color_override("font_color", MUTED)
	_desc_lbl.text = _default_hint
	footer.add_child(_desc_lbl)

	_reset_btn = _make_action_button("RESET DEFAULTS", Vector2(190.0, 46.0), false)
	_reset_btn.pressed.connect(_on_reset_defaults)
	footer.add_child(_reset_btn)

	_done_btn = _make_action_button("DONE", Vector2(138.0, 46.0), true)
	_done_btn.pressed.connect(close_panel)
	footer.add_child(_done_btn)


func _make_divider() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = Color(0.40, 0.48, 0.60, 0.35)
	return line


func _make_action_button(label_text: String, min_size: Vector2, primary: bool) -> Button:
	var btn := TougeButtonScript.new()
	btn.flat = true
	btn.custom_minimum_size = min_size
	btn.cuts = Vector4(10.0, 2.0, 10.0, 2.0)
	btn.show_chevron = false
	btn.is_primary = primary
	btn.mouse_entered.connect(btn.grab_focus)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(m)

	var lbl := Label.new()
	lbl.name = "Text"
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", UI_FONT)
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", WHITE)
	m.add_child(lbl)
	return btn


func open_panel(initial_tab: Tab = Tab.GRAPHICS) -> void:
	GameSession.ensure_default_bindings()
	_capturing_action = &""
	_status_message = ""
	show()
	_fit()
	select_tab(initial_tab)
	if _list.get_child_count() > 0:
		var first := _list.get_child(0) as Control
		if first.focus_mode != Control.FOCUS_NONE:
			first.grab_focus()


func close_panel() -> void:
	_capturing_action = &""
	_status_message = ""
	hide()
	closed.emit()


func is_capturing_key() -> bool:
	return _capturing_action != &""


func select_tab(tab: Tab) -> void:
	_capturing_action = &""
	active_tab = tab
	for i in TAB_DEFS.size():
		var is_active: bool = TAB_DEFS[i]["tab"] == active_tab
		_tab_buttons[i].selected = is_active
		if is_active:
			_subtitle_lbl.text = TAB_DEFS[i]["subtitle"]
	_populate_tab()
	_scroll.scroll_vertical = 0


func get_row_count() -> int:
	return _list.get_child_count()


func get_row(index: int) -> Control:
	return _list.get_child(index) as Control


func _clear_list() -> void:
	_row_actions.clear()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()


func _populate_tab() -> void:
	_clear_list()
	match active_tab:
		Tab.GRAPHICS:
			var is_fs := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
			_add_stepper("DISPLAY MODE", "FULLSCREEN" if is_fs else "WINDOWED", is_fs,
				_toggle_fullscreen, _toggle_fullscreen,
				"Switch between borderless fullscreen and windowed display.")

			var vsync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
			_add_stepper("VERTICAL SYNC (VSYNC)", "ON" if vsync else "OFF", vsync,
				_toggle_vsync, _toggle_vsync,
				"Sync frames to monitor refresh to prevent screen tearing.")

			_add_stepper("GRAPHICS PRESET", GameSession.preset_label(GameSession.graphics_preset), true,
				_cycle_preset.bind(-1), _cycle_preset.bind(1),
				"Performance (75%, simplified shading), Balanced (native), or Quality (glow, high shadows).")

			_add_stepper("RENDER SCALE", GameSession.render_scale_label(), GameSession.render_scale_index > 0,
				_cycle_scale.bind(-1), _cycle_scale.bind(1),
				"Performance uses fast bilinear scaling. Custom scales use FSR on Forward+. HUD stays native.")

			_add_stepper("ANTI-ALIASING", "FXAA" if GameSession.fxaa_enabled else "OFF", GameSession.fxaa_enabled,
				_toggle_fxaa, _toggle_fxaa,
				"Smooth jagged edges on road rails and car contours. Disable for higher FPS on integrated GPUs.")

			_add_stepper("SHADOW QUALITY", GameSession.shadow_label(GameSession.shadow_quality),
				GameSession.shadow_quality != GameSession.ShadowQuality.OFF,
				_cycle_shadow.bind(-1), _cycle_shadow.bind(1),
				"Directional sunlight shadow resolution, distance, and filtering cost.")

		Tab.AUDIO:
			_add_slider("MASTER VOLUME", GameSession.master_volume,
				func(v: float):
					GameSession.master_volume = v
					_apply_audio_change(),
				"Overall volume scaling across Engine, Effects, and Ambience buses.")
			_add_slider("ENGINE VOLUME", GameSession.engine_volume,
				func(v: float):
					GameSession.engine_volume = v
					_apply_audio_change(),
				"Engine idle, low, high RPM layers and gear-shift cues.")
			_add_slider("EFFECTS VOLUME", GameSession.effects_volume,
				func(v: float):
					GameSession.effects_volume = v
					_apply_audio_change(),
				"Tire rolling, drift squeal, and guardrail collision impacts.")
			_add_slider("AMBIENCE VOLUME", GameSession.ambience_volume,
				func(v: float):
					GameSession.ambience_volume = v
					_apply_audio_change(),
				"High-speed coastal wind and environmental ambience.")

		Tab.GAMEPLAY:
			_add_stepper("STEERING SENSITIVITY", "%.1f×" % GameSession.steering_sensitivity,
				not is_equal_approx(GameSession.steering_sensitivity, 1.0),
				_step_steering.bind(-0.1), _step_steering.bind(0.1),
				"How quickly keyboard steering reaches full lock when turning in.")
			_add_stepper("CAMERA FOV", "%d°" % roundi(GameSession.camera_fov),
				not is_equal_approx(GameSession.camera_fov, 60.0),
				_step_fov.bind(-1.0), _step_fov.bind(1.0),
				"Base vertical field of view for the chase camera (55°–75°).")
			_add_stepper("DYNAMIC SPEED FOV", "ON" if GameSession.speed_fov_enabled else "OFF",
				GameSession.speed_fov_enabled,
				_toggle_speed_fov, _toggle_speed_fov,
				"Widen camera field of view smoothly at high speed for extra sensation.")
			_add_stepper("HUD MODE", GameSession.hud_mode_label(GameSession.default_hud_mode),
				GameSession.default_hud_mode == 0,
				_cycle_hud_mode.bind(-1), _cycle_hud_mode.bind(1),
				"Choose Full gauges and minimap, Minimal readout, or Cinematic clean screen.")

		Tab.CONTROLS:
			_list.add_theme_constant_override("separation", 6)
			for item in GameSession.DRIVE_ACTIONS:
				var act: StringName = item["action"]
				var waiting := _capturing_action == act
				var key_txt := "PRESS KEY..." if waiting else GameSession.format_action_keys(act)
				_add_keybind_row(item["label"], key_txt, act, waiting, item["hint"])
			var hint_row := Label.new()
			hint_row.text = "SHORTCUTS:   H · HUD MODE     ESC · PAUSE / BACK     Q / E · SWITCH TAB"
			hint_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint_row.custom_minimum_size = Vector2(0.0, 32.0)
			hint_row.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			hint_row.add_theme_font_override("font", MONO_FONT)
			hint_row.add_theme_font_size_override("font_size", 12)
			hint_row.add_theme_color_override("font_color", MUTED)
			_list.add_child(hint_row)

	if active_tab != Tab.CONTROLS:
		_list.add_theme_constant_override("separation", 10)

	if _status_message.is_empty():
		_desc_lbl.text = _default_hint
		_desc_lbl.add_theme_color_override("font_color", MUTED)
	else:
		_desc_lbl.text = _status_message
		_desc_lbl.add_theme_color_override("font_color", _status_color)


func _make_row_panel(height: float, highlight: bool) -> PanelContainer:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0.0, height)
	row.focus_mode = Control.FOCUS_ALL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.24, 0.16, 0.08, 0.55) if highlight else Color(0.09, 0.13, 0.18, 0.72)
	style.border_color = Color(AMBER, 0.85) if highlight else Color(0.38, 0.46, 0.56, 0.35)
	style.set_border_width_all(1)
	style.border_width_left = 3 if highlight else 1
	style.set_corner_radius_all(4)
	row.add_theme_stylebox_override("panel", style)
	return row


func _attach_row_hover(row: PanelContainer, desc: String, left_cb: Callable, right_cb: Callable) -> void:
	_row_actions[row] = {"left": left_cb, "right": right_cb, "desc": desc}
	row.mouse_entered.connect(func():
		row.grab_focus()
		_show_hint(desc)
	)
	row.focus_entered.connect(func():
		var st := row.get_theme_stylebox("panel") as StyleBoxFlat
		if st:
			st.border_color = Color(AMBER, 0.92)
			st.border_width_left = 3
		_show_hint(desc)
	)
	row.focus_exited.connect(func():
		var st := row.get_theme_stylebox("panel") as StyleBoxFlat
		if st:
			st.border_color = Color(0.38, 0.46, 0.56, 0.35)
			st.border_width_left = 1
	)


func _add_stepper(label_txt: String, value_txt: String, lit: bool,
		prev_cb: Callable, next_cb: Callable, desc: String) -> void:
	var row := _make_row_panel(56.0, false)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_right", 16)
	row.add_child(m)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	m.add_child(h)

	var left := Label.new()
	left.text = label_txt
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.add_theme_font_override("font", UI_FONT)
	left.add_theme_font_size_override("font_size", 17)
	left.add_theme_color_override("font_color", WHITE)
	h.add_child(left)

	var prev_btn := _make_arrow_btn("◀", prev_cb)
	h.add_child(prev_btn)

	var val_btn := Button.new()
	val_btn.flat = true
	val_btn.focus_mode = Control.FOCUS_NONE
	val_btn.custom_minimum_size = Vector2(180.0, 36.0)
	val_btn.text = value_txt
	val_btn.add_theme_font_override("font", MONO_FONT)
	val_btn.add_theme_font_size_override("font_size", 14)
	val_btn.add_theme_color_override("font_color", AMBER if lit else MUTED)
	val_btn.add_theme_color_override("font_hover_color", WHITE)
	val_btn.pressed.connect(next_cb)
	h.add_child(val_btn)

	var next_btn := _make_arrow_btn("▶", next_cb)
	h.add_child(next_btn)

	_attach_row_hover(row, desc, prev_cb, next_cb)
	_list.add_child(row)


func _make_arrow_btn(glyph: String, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(36.0, 36.0)
	b.text = glyph
	b.add_theme_font_override("font", UI_FONT)
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", AMBER)
	b.pressed.connect(cb)
	return b


func _add_slider(label_txt: String, initial_val: float, on_change: Callable, desc: String) -> void:
	var row := _make_row_panel(60.0, false)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_right", 20)
	row.add_child(m)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	m.add_child(h)

	var left := Label.new()
	left.text = label_txt
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.add_theme_font_override("font", UI_FONT)
	left.add_theme_font_size_override("font_size", 17)
	left.add_theme_color_override("font_color", WHITE)
	h.add_child(left)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = clampf(initial_val, 0.0, 1.0)
	slider.custom_minimum_size = Vector2(280.0, 28.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	_style_slider(slider)
	h.add_child(slider)

	var readout := Label.new()
	readout.custom_minimum_size = Vector2(78.0, 0.0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.add_theme_font_override("font", MONO_FONT)
	readout.add_theme_font_size_override("font_size", 14)
	_update_volume_label(readout, slider.value)
	h.add_child(readout)

	slider.value_changed.connect(func(v: float):
		_update_volume_label(readout, v)
		on_change.call(v)
	)
	var step_down := func(): slider.value = maxf(0.0, snappedf(slider.value - 0.05, 0.05))
	var step_up := func(): slider.value = minf(1.0, snappedf(slider.value + 0.05, 0.05))
	_attach_row_hover(row, desc, step_down, step_up)
	_list.add_child(row)


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.20, 0.25, 0.31, 0.95)
	track.set_corner_radius_all(3)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMBER
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in 16:
		for x in 16:
			var dist := Vector2(x - 7.5, y - 7.5).length()
			if dist <= 6.5:
				img.set_pixel(x, y, WHITE if dist <= 4.0 else AMBER)
	var tex := ImageTexture.create_from_image(img)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.add_theme_icon_override("grabber", tex)
	slider.add_theme_icon_override("grabber_highlight", tex)


func _update_volume_label(lbl: Label, val: float) -> void:
	if val <= 0.001:
		lbl.text = "MUTED"
		lbl.add_theme_color_override("font_color", RED)
	else:
		lbl.text = "%d%%" % roundi(val * 100.0)
		lbl.add_theme_color_override("font_color", AMBER)


func _add_keybind_row(label_txt: String, key_txt: String, action: StringName,
		waiting: bool, desc: String) -> void:
	var row := _make_row_panel(46.0, waiting)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_top", 5)
	m.add_theme_constant_override("margin_bottom", 5)
	row.add_child(m)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	m.add_child(h)

	var left := Label.new()
	left.text = label_txt
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.add_theme_font_override("font", UI_FONT)
	left.add_theme_font_size_override("font_size", 16)
	left.add_theme_color_override("font_color", WHITE)
	h.add_child(left)

	var key_btn := Button.new()
	key_btn.focus_mode = Control.FOCUS_NONE
	key_btn.custom_minimum_size = Vector2(190.0, 32.0)
	key_btn.text = key_txt
	key_btn.add_theme_font_override("font", MONO_FONT)
	key_btn.add_theme_font_size_override("font_size", 13)
	key_btn.add_theme_color_override("font_color", WHITE if waiting else AMBER)
	key_btn.add_theme_color_override("font_hover_color", WHITE)
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color(0.55, 0.34, 0.08, 0.88) if waiting else Color(0.14, 0.19, 0.25, 0.96)
	badge.border_color = Color(AMBER, 0.92 if waiting else 0.72)
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(4)
	var hover_badge := badge.duplicate() as StyleBoxFlat
	hover_badge.bg_color = Color(0.32, 0.22, 0.10, 0.92)
	hover_badge.border_color = AMBER
	key_btn.add_theme_stylebox_override("normal", badge)
	key_btn.add_theme_stylebox_override("hover", hover_badge)
	key_btn.add_theme_stylebox_override("pressed", hover_badge)
	var begin_capture := func():
		_capturing_action = action
		_set_status("Press a new key for %s (Esc to cancel)" % label_txt, AMBER)
		_populate_tab()
	key_btn.pressed.connect(begin_capture)
	h.add_child(key_btn)

	_attach_row_hover(row, desc, Callable(), Callable())
	row.set_meta("bind_action", action)
	row.set_meta("begin_capture", begin_capture)
	_list.add_child(row)


func _show_hint(text: String) -> void:
	if _status_message.is_empty():
		_desc_lbl.text = text
		_desc_lbl.add_theme_color_override("font_color", MUTED)


func _set_status(text: String, color: Color) -> void:
	_status_message = text
	_status_color = color
	if _desc_lbl:
		_desc_lbl.text = text
		_desc_lbl.add_theme_color_override("font_color", color)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	if _capturing_action != &"":
		get_viewport().set_input_as_handled()
		if key_event.keycode == KEY_ESCAPE:
			_capturing_action = &""
			_set_status("Rebind cancelled.", MUTED)
			_populate_tab()
			return
		var result := GameSession.rebind_action_key(_capturing_action, key_event)
		_capturing_action = &""
		_set_status(String(result["reason"]), GREEN if result["ok"] else RED)
		if result["ok"]:
			settings_changed.emit()
		_populate_tab()
		return

	if key_event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_panel()
		return
	if key_event.keycode == KEY_Q:
		get_viewport().set_input_as_handled()
		select_tab(posmod(int(active_tab) - 1, TAB_DEFS.size()) as Tab)
		return
	if key_event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		select_tab(posmod(int(active_tab) + 1, TAB_DEFS.size()) as Tab)
		return

	var focused := get_viewport().gui_get_focus_owner()
	if focused and _row_actions.has(focused):
		var info: Dictionary = _row_actions[focused]
		if key_event.is_action_pressed("ui_left") and (info["left"] as Callable).is_valid():
			get_viewport().set_input_as_handled()
			(info["left"] as Callable).call()
		elif key_event.is_action_pressed("ui_right") and (info["right"] as Callable).is_valid():
			get_viewport().set_input_as_handled()
			(info["right"] as Callable).call()
		elif key_event.is_action_pressed("ui_accept"):
			if focused.has_meta("begin_capture"):
				get_viewport().set_input_as_handled()
				(focused.get_meta("begin_capture") as Callable).call()
			elif (info["right"] as Callable).is_valid():
				get_viewport().set_input_as_handled()
				(info["right"] as Callable).call()


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _capturing_action == &"":
			close_panel()


# --- Setting handlers ---

func _toggle_fullscreen() -> void:
	var is_fs := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	get_node("/root/ProfileStore").set_display("fullscreen", not is_fs)
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _toggle_vsync() -> void:
	var enabled := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	get_node("/root/ProfileStore").set_display("vsync", not enabled)
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _cycle_preset(step: int) -> void:
	var order := [
		GameSession.GraphicsPreset.PERFORMANCE,
		GameSession.GraphicsPreset.BALANCED,
		GameSession.GraphicsPreset.QUALITY,
	]
	var idx := order.find(GameSession.graphics_preset)
	if idx < 0:
		idx = 1
	GameSession.set_graphics_preset(order[posmod(idx + step, order.size())])
	GameSession.apply_graphics(get_viewport())
	graphics_changed.emit()
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _cycle_scale(step: int) -> void:
	GameSession.render_scale_index = posmod(GameSession.render_scale_index + step, GameSession.RENDER_SCALES.size())
	GameSession.sync_graphics_preset()
	GameSession.apply_graphics(get_viewport())
	graphics_changed.emit()
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _toggle_fxaa() -> void:
	GameSession.fxaa_enabled = not GameSession.fxaa_enabled
	GameSession.sync_graphics_preset()
	GameSession.apply_graphics(get_viewport())
	graphics_changed.emit()
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _cycle_shadow(step: int) -> void:
	GameSession.shadow_quality = posmod(int(GameSession.shadow_quality) + step, 4) as GameSession.ShadowQuality
	GameSession.sync_graphics_preset()
	GameSession.apply_graphics(get_viewport())
	graphics_changed.emit()
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _apply_audio_change() -> void:
	GameSession.apply_audio()
	_status_message = ""
	settings_changed.emit()


func _step_steering(delta: float) -> void:
	GameSession.steering_sensitivity = clampf(snappedf(GameSession.steering_sensitivity + delta, 0.1), 0.6, 1.5)
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _step_fov(delta: float) -> void:
	GameSession.camera_fov = clampf(GameSession.camera_fov + delta, 55.0, 75.0)
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _toggle_speed_fov() -> void:
	GameSession.speed_fov_enabled = not GameSession.speed_fov_enabled
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _cycle_hud_mode(step: int) -> void:
	GameSession.default_hud_mode = posmod(GameSession.default_hud_mode + step, 3)
	_status_message = ""
	settings_changed.emit()
	_refresh_preserving_focus()


func _on_reset_defaults() -> void:
	_capturing_action = &""
	get_node("/root/ProfileStore").reset_display()
	GameSession.reset_settings_to_defaults(get_viewport())
	graphics_changed.emit()
	_set_status("Settings restored to defaults.", GREEN)
	settings_changed.emit()
	_populate_tab()


func _refresh_preserving_focus() -> void:
	var focus_idx := -1
	var focused := get_viewport().gui_get_focus_owner()
	if focused and focused.get_parent() == _list:
		focus_idx = focused.get_index()
	_populate_tab()
	if focus_idx >= 0 and focus_idx < _list.get_child_count():
		(_list.get_child(focus_idx) as Control).grab_focus()
