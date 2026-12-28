extends Control
## Drive overlay. All times are seconds. World coordinates use the track's XZ plane.

enum Mode { FULL, MINIMAL, CINEMATIC }

const Glass = preload("res://scripts/ui/touge_draw.gd")
const CircuitRoute = preload("res://scripts/racing/circuit_route.gd")
const UI = preload("res://resources/ui/touge_ui_font.tres")
const DISPLAY = preload("res://resources/ui/touge_display_font.tres")
const MONO = preload("res://resources/ui/hud_mono_font.tres")
const WHITE := Color("f5f7fa")
const MUTED := Color("bec9d1")
const AMBER := Color("efae49")
const RED := Color("ff545c")
const GREEN := Color("51d88a")
const DARK := Color("101820ee")
const MAP_SIZE := Vector2(258, 180)

var mode := Mode.FULL:
	set(value):
		if mode == value:
			return
		mode = value
		if is_node_ready():
			_layout_map()
		queue_redraw()
var speed := 0
var gear := "N"
var rpm := 0
var redline := 0
var throttle := 0.0
var brake := 0.0
var lap := 0
var laps := 0
var elapsed := -1.0
var best := -1.0
var delta_time: Variant = null
var sectors := PackedFloat32Array()
var place := 0
var field_size := 0
var status_text := ""
var status_color := AMBER
var notice := ""
var notice_color := AMBER
var reveal := 0.0
var route_data: RefCounted
var _animation: Tween
var _route := PackedVector2Array()
@onready var _map_layer := Node2D.new()
var _center := Vector2.ZERO
var _map_scale := 1.0
var _finish := Vector2.ZERO
var _player := Vector2.ZERO
var _heading := 0.0
var _has_player := false
var _rivals := PackedVector3Array()
var _gauge_face := PackedVector2Array()
var _gauge_outline := PackedVector2Array()
var _gauge_ticks := PackedVector2Array()
var _arc_angles := PackedFloat32Array()
var _rpm_bands := {}


func _ready() -> void:
	_init_gauge_geometry()
	var world := get_parent().get_parent()
	# Keep the static route in a separate CanvasItem so marker and timer
	# updates do not tessellate two long antialiased polylines every frame.
	_map_layer.show_behind_parent = true
	_map_layer.draw.connect(_draw_route)
	add_child(_map_layer)
	if world is Node3D and world.has_node("Circuit/Deck"):
		_build_map(world)
	resized.connect(_layout_map)
	_layout_map()


func _layout_map() -> void:
	var factor := minf(size.x / 1600.0, size.y / 900.0)
	_map_layer.visible = mode == Mode.FULL and factor > 0 and not _route.is_empty()
	if factor > 0:
		_map_layer.scale = Vector2.ONE * factor
		_map_layer.position = Vector2(184 * factor, size.y - 144 * factor)
	queue_redraw()


func _init_gauge_geometry() -> void:
	var center := Vector2(0, 18)
	var start := deg_to_rad(-201)
	var sweep := deg_to_rad(222)
	_gauge_face.clear()
	for i in 81:
		_gauge_face.append(center + Vector2.from_angle(start + sweep * i / 80) * 171)
	_gauge_face.append(Vector2(131, 112))
	_gauge_face.append(Vector2(-130, 112))
	_gauge_outline = _gauge_face.duplicate()
	_gauge_outline.append(_gauge_face[0])
	_gauge_ticks.clear()
	_arc_angles.resize(40)
	for i in 40:
		var a := start + sweep * i / 40
		_arc_angles[i] = a
		if i % 5 == 0:
			var direction := Vector2.from_angle(a)
			_gauge_ticks.append(center + direction * 132)
			_gauge_ticks.append(center + direction * 142)

func bind_track(track: Node3D, prebuilt_route: RefCounted = null) -> void:
	_route.clear()
	_build_map(track, prebuilt_route)
	_map_layer.queue_redraw()
	_layout_map()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		mode = (mode + 1) % Mode.size()
		GameSession.default_hud_mode = int(mode)
		get_node("/root/ProfileStore").changed()
		get_viewport().set_input_as_handled()


func set_vehicle(kmh: float, current_gear: int, engine_rpm: int, limit: int,
		gas: float, braking: float) -> void:
	var new_speed := roundi(absf(kmh))
	var new_gear := "R" if current_gear < 0 else ("N" if current_gear == 0 else str(current_gear))
	var new_rpm := maxi(engine_rpm, 0)
	var new_redline := maxi(limit, 0)
	var new_throttle := clampf(gas, 0, 1)
	var new_brake := clampf(braking, 0, 1)
	if (new_speed == speed and new_gear == gear and new_rpm == rpm and new_redline == redline
			and is_equal_approx(new_throttle, throttle) and is_equal_approx(new_brake, brake)):
		return
	speed = new_speed
	gear = new_gear
	rpm = new_rpm
	redline = new_redline
	throttle = new_throttle
	brake = new_brake
	queue_redraw()


func set_lap(current: int, total: int, seconds: float, personal_best: float = -1,
		difference: Variant = null, sector_deltas := PackedFloat32Array()) -> void:
	if (current == lap and total == laps and is_equal_approx(seconds, elapsed)
			and is_equal_approx(personal_best, best) and difference == delta_time
			and sector_deltas == sectors):
		return
	lap = current
	laps = total
	elapsed = seconds
	best = personal_best
	delta_time = difference
	sectors = sector_deltas
	queue_redraw()


func set_lap_status(text: String, color := AMBER) -> void:
	if status_text == text and status_color == color:
		return
	status_text = text
	status_color = color
	queue_redraw()


func set_standings(rank: int, racers: int) -> void:
	if rank == place and racers == field_size:
		return
	place = rank
	field_size = racers
	queue_redraw()


func set_positions(player: Transform3D, rivals := PackedVector3Array()) -> void:
	var new_player := _project(player.origin)
	var new_heading := Vector2(-player.basis.z.x, -player.basis.z.z).angle() + PI / 2
	if (_has_player and new_player.is_equal_approx(_player)
			and is_equal_approx(new_heading, _heading) and rivals == _rivals):
		return
	_player = new_player
	_heading = new_heading
	_has_player = true
	_rivals = rivals
	queue_redraw()


func notify_racer(message: String, color := AMBER, seconds := 2.0) -> void:
	if _animation:
		_animation.kill()
	notice = message.to_upper()
	notice_color = color
	_animation = create_tween()
	_animation.tween_method(_set_reveal, 0.0, 1.0, 0.16)
	_animation.tween_interval(maxf(seconds, 0))
	_animation.tween_method(_set_reveal, 1.0, 0.0, 0.24)


func clear_notice(matching := "") -> void:
	if not matching.is_empty() and notice != matching.to_upper():
		return
	if _animation:
		_animation.kill()
		_animation = null
	notice = ""
	reveal = 0.0
	queue_redraw()


func _set_reveal(value: float) -> void:
	reveal = value
	queue_redraw()


func _project(point: Vector3) -> Vector2:
	return (Vector2(point.x, point.z) - _center) * _map_scale


func _build_map(world: Node3D, prebuilt_route: RefCounted = null) -> void:
	route_data = prebuilt_route if prebuilt_route != null else CircuitRoute.from_world(world)
	if not route_data or not route_data.is_valid:
		return
	var pts: PackedVector3Array = route_data.points
	var fin: Vector3 = route_data.finish_position
	var bounds := Rect2(Vector2(fin.x, fin.z), Vector2.ZERO)
	for p in pts:
		bounds = bounds.expand(Vector2(p.x, p.z))
	_center = bounds.get_center()
	_map_scale = minf(MAP_SIZE.x / maxf(bounds.size.x, 1), MAP_SIZE.y / maxf(bounds.size.y, 1))
	_finish = _project(fin)
	for p in pts:
		var projected := _project(p)
		if _route.is_empty() or projected.distance_squared_to(_route[-1]) > 4:
			_route.append(projected)
	if not _route.is_empty():
		_route.append(_route[0])


func _draw() -> void:
	if mode == Mode.CINEMATIC or size.x <= 0 or size.y <= 0:
		return
	var scale_factor := minf(size.x / 1600.0, size.y / 900.0)
	var area := size / scale_factor
	draw_set_transform(Vector2(44, 38) * scale_factor, 0, Vector2.ONE * scale_factor)
	if elapsed >= 0 or lap > 0 or best >= 0 or not status_text.is_empty():
		_draw_timer()
	draw_set_transform((area - Vector2(225, 180)) * scale_factor, 0, Vector2.ONE * scale_factor)
	_draw_gauge()
	if mode == Mode.MINIMAL:
		return
	if not _route.is_empty():
		draw_set_transform(_map_layer.position, 0, _map_layer.scale)
		_draw_map()
	if place > 0 and field_size >= place:
		draw_set_transform(Vector2(area.x - 244, 38) * scale_factor, 0, Vector2.ONE * scale_factor)
		_panel(Vector2.ZERO, Vector2(200, 62))
		_text("POS", 22, 39, 19, MUTED)
		_text("%d / %d" % [place, field_size], 77, 42, 31, WHITE, DISPLAY)
	if reveal > 0:
		var width := UI.get_string_size(notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 70
		var origin := Vector2((area.x - width) / 2, 38 - 20 * (1 - reveal))
		draw_set_transform(origin * scale_factor, 0, Vector2.ONE * scale_factor)
		_panel(Vector2.ZERO, Vector2(width, 58), reveal)
		draw_line(Vector2(0, 16), Vector2(0, 58), Color(notice_color, reveal), 4)
		_text(notice, 35, 38, 24, Color(notice_color, reveal))


func _panel(at: Vector2, extent: Vector2, opacity := 1.0) -> void:
	var points := Glass.chamfer_rect(extent, Vector4(16, 0, 16, 0))
	for i in points.size():
		points[i] += at
	draw_colored_polygon(points, Color(DARK, 0.89 * opacity))
	points.append(points[0])
	draw_polyline(points, Color(WHITE, 0.26 * opacity), 1.4, true)


func _text(value: String, x: float, y: float, pixels: int, color := WHITE, font: Font = UI) -> void:
	draw_string(font, Vector2(x,y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


static func format_time(seconds: float) -> String:
	if seconds < 0:
		return "--:--.--"
	var ticks := roundi(seconds * 100)
	return "%02d:%02d.%02d" % [floori(ticks / 6000.0), floori(ticks / 100.0) % 60, ticks % 100]


func _draw_timer() -> void:
	if mode == Mode.MINIMAL:
		_panel(Vector2.ZERO, Vector2(226, 64))
		if not status_text.is_empty():
			draw_line(Vector2(0, 16), Vector2(0, 64), status_color, 4)
		_text(format_time(elapsed), 20, 44, 38, WHITE, MONO)
		return
	_panel(Vector2.ZERO, Vector2(288, 166))
	draw_line(Vector2(0,16), Vector2(0,94), status_color if not status_text.is_empty() else AMBER, 4)
	_text("LAP", 21, 33, 19, AMBER)
	_text(("%02d" % lap if lap > 0 else "--") + (" / %02d" % laps if laps > 0 else ""), 73, 34, 23)
	if not status_text.is_empty():
		draw_string(UI, Vector2(150, 33), status_text, HORIZONTAL_ALIGNMENT_RIGHT, 118, 16, status_color)
	_text(format_time(elapsed), 19, 83, 48, WHITE, MONO)
	for i in 3:
		var color := Color("52616b")
		if i < sectors.size():
			color = GREEN if sectors[i] <= 0 else RED
		draw_rect(Rect2(22 + 83 * i, 98, 76, 4), color)
	_text("BEST", 22, 130, 17, MUTED)
	_text(format_time(best), 86, 130, 22, AMBER, MONO)
	if delta_time != null:
		_text("%+.3f" % delta_time, 86, 155, 20, GREEN if delta_time <= 0 else RED, MONO)
		_text("GAP", 22, 155, 16, MUTED)


func _draw_route() -> void:
	if _route.is_empty():
		return
	_map_layer.draw_polyline(_route, Color("08111be0"), 10, true)
	_map_layer.draw_polyline(_route, WHITE, 4, true)
	_map_layer.draw_rect(Rect2(_finish - Vector2(7,7), Vector2(14,14)), DARK)
	for offset in [Vector2(-6,-6), Vector2.ZERO]:
		_map_layer.draw_rect(Rect2(_finish + offset, Vector2(6,6)), WHITE)


func _draw_map() -> void:
	for rival in _rivals:
		draw_circle(_project(rival), 6, DARK)
		draw_circle(_project(rival), 4, WHITE)
	if _has_player:
		var arrow := PackedVector2Array([Vector2(0,-15), Vector2(11,11), Vector2(0,6), Vector2(-11,11)])
		for i in arrow.size():
			arrow[i] = _player + arrow[i].rotated(_heading)
		draw_colored_polygon(arrow, AMBER)
		arrow.append(arrow[0])
		draw_polyline(arrow, DARK, 2, true)


func _draw_gauge() -> void:
	var ratio := clampf(float(rpm) / maxi(redline, 1), 0, 1) if redline > 0 else 0.0
	var shifting := ratio >= 0.92
	if mode == Mode.MINIMAL:
		_panel(Vector2(-129, -65), Vector2(290, 148))
	else:
		if _gauge_face.is_empty():
			_init_gauge_geometry()
		var center := Vector2(0, 18)
		var seg_sweep := deg_to_rad(222) / 40.0 * 0.78
		var lit := roundi(ratio * 40)
		draw_colored_polygon(_gauge_face, Color("0b121be0"))
		draw_polyline(_gauge_outline, Color("a6bcc56b"), 1.6, true)
		_draw_rpm_segments(center, seg_sweep, lit)
		draw_multiline(_gauge_ticks, MUTED, 2.0, true)
		if shifting:
			_text("SHIFT", -34, -74, 22, RED, DISPLAY)
		else:
			draw_string(MONO, Vector2(-90, -73), "%d RPM" % rpm, HORIZONTAL_ALIGNMENT_CENTER, 180, 20, MUTED)
		draw_line(Vector2(-121,71), Vector2(121,71), Color("53616b"), 1)
		_input_bar(-117, "BRK", brake, RED)
		_input_bar(8, "THR", throttle, GREEN)

	draw_string(DISPLAY, Vector2(-125, 24), str(speed), HORIZONTAL_ALIGNMENT_CENTER, 162, 91, WHITE)
	_text("KM/H", -70, 54, 20, MUTED)
	var badge := Glass.chamfer_rect(Vector2(64, 74), Vector4(13, 0, 13, 0))
	for i in badge.size():
		badge[i] += Vector2(54, -45)
	var accent := RED if shifting else AMBER
	draw_colored_polygon(badge, Color(accent, 0.13))
	badge.append(badge[0])
	draw_polyline(badge, accent, 2, true)
	draw_string(DISPLAY, Vector2(54,10), gear, HORIZONTAL_ALIGNMENT_CENTER, 64, 48, accent)


func _draw_rpm_segments(center: Vector2, seg_sweep: float, lit: int) -> void:
	# Only 41 distinct meshes exist. Reuse them when the timer or speed changes.
	if not _rpm_bands.has(lit):
		_rpm_bands[lit] = _build_rpm_segments(center, seg_sweep, lit)
	var band: Dictionary = _rpm_bands[lit]
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), band.indices, band.points, band.colors)


func _build_rpm_segments(center: Vector2, seg_sweep: float, lit: int) -> Dictionary:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idxs := PackedInt32Array()
	var steps := 3
	for i in 40:
		var a := _arc_angles[i]
		var hot := i >= 36
		var active := i < lit
		var color := (RED if hot else AMBER) if active else (Color("73353e") if hot else Color("394650"))
		if active:
			_append_arc_band(pts, cols, idxs, center, 153.0 - 14.5, 153.0 + 14.5, a, seg_sweep, steps, Color(color, 0.13))
		_append_arc_band(pts, cols, idxs, center, 153.0 - 7.5, 153.0 + 7.5, a, seg_sweep, steps, color)
	return {"indices": idxs, "points": pts, "colors": cols}


static func _append_arc_band(pts: PackedVector2Array, cols: PackedColorArray, idxs: PackedInt32Array,
		center: Vector2, r_in: float, r_out: float, start_a: float, sweep_a: float,
		steps: int, color: Color) -> void:
	var base := pts.size()
	for s in steps + 1:
		var d := Vector2.from_angle(start_a + sweep_a * s / steps)
		pts.append(center + d * r_in)
		pts.append(center + d * r_out)
		cols.append(color)
		cols.append(color)
	for s in steps:
		var o := base + s * 2
		idxs.append(o)
		idxs.append(o + 1)
		idxs.append(o + 2)
		idxs.append(o + 1)
		idxs.append(o + 3)
		idxs.append(o + 2)


func _input_bar(x: float, label: String, fraction: float, color: Color) -> void:
	_text(label, x, 97, 14, MUTED)
	draw_rect(Rect2(x + 39, 87, 68, 7), Color("3b4751"))
	draw_rect(Rect2(x + 39, 87, 68 * fraction, 7), color)
