extends Control

const Definition = preload("res://scripts/vehicles/vehicle_definition.gd")
const INK := Color("101922f5")
const MUTED := Color("b7c7d4")
const ACCENT := Color("a5f6ce")

var current: Definition


func show_entry(entry: Definition) -> void:
	current = entry
	queue_redraw()


func _draw() -> void:
	if not current or not current.stats or size.x < 310 or size.y < 225:
		return
	var stats := current.stats
	var font := ThemeDB.fallback_font
	var compact := size.x < 710
	var scale_factor := clampf(minf(size.x / 1200.0, size.y / 680.0), 0.72, 1.55)
	var small := roundi(13 * scale_factor)
	var large := roundi(22 * scale_factor)
	var pad := roundi(20 * scale_factor)
	var header := roundi(68 * scale_factor)
	var score_width := roundi(112 * scale_factor)
	draw_rect(Rect2(0, 0, size.x, header), INK)
	var line := "#%03d   /   %s   ·   %d GEARS   ·   %d Nm" % [current.catalog_id, stats.drive, stats.gears, stats.torque_nm]
	var hint := "   ·   DRAG TO ORBIT   /   SCROLL TO ZOOM"
	if font.get_string_size(line + hint, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x <= size.x - score_width - pad * 2:
		line += hint
	draw_string(font, Vector2(pad, header * 0.35), line, HORIZONTAL_ALIGNMENT_LEFT, -1, small, ACCENT)
	var available := size.x - score_width - pad * 2
	var title := current.display_name
	while title.length() > 1 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, large).x > available:
		title = title.left(-2) + "…"
	draw_string(font, Vector2(pad, header * 0.81), title, HORIZONTAL_ALIGNMENT_LEFT, -1, large)
	var right := size.x - score_width
	draw_string(font, Vector2(right, header * 0.35), "RATING", HORIZONTAL_ALIGNMENT_CENTER, score_width, small, MUTED)
	draw_string(font, Vector2(right, header * 0.81), "%d / 100" % stats.overall(), HORIZONTAL_ALIGNMENT_CENTER, score_width, large, ACCENT)
	var data := [
		["TOP SPEED", "%d km/h" % stats.top_speed_kmh],
		["0–100 km/h", "%.1f s" % stats.sprint_seconds],
		["100–0 km/h", "%.1f m" % stats.stopping_metres],
		["HANDLING", "%d / 100" % stats.handling],
		["POWER", "%d hp" % stats.power_hp],
		["MASS", "%d kg" % stats.mass_kg],
	]
	var columns := 3 if compact and size.y > 480 else 6
	var width := size.x / columns
	var height := roundi(72 * scale_factor)
	var top := size.y - (2 if columns == 3 else 1) * height
	draw_rect(Rect2(0, top, size.x, size.y - top), INK)
	for i in data.size():
		var x := (i % columns) * width
		var y := top + (height if i >= columns else 0)
		if i % columns:
			draw_line(Vector2(x, y + height * 0.22), Vector2(x, y + height * 0.78), Color("344658"))
		draw_string(font, Vector2(x, y + height * 0.36), data[i][0], HORIZONTAL_ALIGNMENT_CENTER, width, mini(small, int(width / 7)), MUTED)
		draw_string(font, Vector2(x, y + height * 0.79), data[i][1], HORIZONTAL_ALIGNMENT_CENTER, width, mini(large, int(width / 5)), Color.WHITE)
