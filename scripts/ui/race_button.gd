extends "res://scripts/ui/touge_button.gd"
## Draw the caption above the custom glass surface.
const UI_FONT = preload("res://resources/ui/touge_ui_font.tres")


func _init(caption: String, font_size: int) -> void:
	show_chevron = false
	accessibility_name = caption
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UI_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_entered.connect(grab_focus)
