@tool
class_name TougeCircuitCard
extends Control
## Top-right Touge Dusk circuit record and glowing vector spline card.

const UI_FONT = preload("res://resources/ui/touge_ui_font.tres")

const TRACK_SPLINES := {
	"main_world": [
		Vector2(0.230, 0.705), Vector2(0.287, 0.708), Vector2(0.346, 0.705), Vector2(0.404, 0.707),
		Vector2(0.463, 0.709), Vector2(0.522, 0.704), Vector2(0.578, 0.690), Vector2(0.637, 0.685),
		Vector2(0.695, 0.697), Vector2(0.752, 0.701), Vector2(0.808, 0.683), Vector2(0.853, 0.646),
		Vector2(0.880, 0.595), Vector2(0.870, 0.539), Vector2(0.825, 0.503), Vector2(0.767, 0.499),
		Vector2(0.716, 0.475), Vector2(0.716, 0.424), Vector2(0.771, 0.403), Vector2(0.812, 0.367),
		Vector2(0.789, 0.315), Vector2(0.736, 0.291), Vector2(0.678, 0.296), Vector2(0.625, 0.319),
		Vector2(0.572, 0.345), Vector2(0.514, 0.343), Vector2(0.461, 0.319), Vector2(0.406, 0.298),
		Vector2(0.348, 0.291), Vector2(0.291, 0.300), Vector2(0.243, 0.331), Vector2(0.249, 0.385),
		Vector2(0.305, 0.398), Vector2(0.358, 0.419), Vector2(0.352, 0.469), Vector2(0.293, 0.474),
		Vector2(0.234, 0.473), Vector2(0.178, 0.486), Vector2(0.136, 0.527), Vector2(0.120, 0.583),
		Vector2(0.135, 0.638), Vector2(0.175, 0.681),
	],
	"saltwind": [
		Vector2(0.214, 0.642), Vector2(0.257, 0.648), Vector2(0.301, 0.646), Vector2(0.345, 0.642),
		Vector2(0.390, 0.641), Vector2(0.434, 0.642), Vector2(0.478, 0.642), Vector2(0.522, 0.642),
		Vector2(0.567, 0.642), Vector2(0.611, 0.642), Vector2(0.655, 0.645), Vector2(0.699, 0.645),
		Vector2(0.743, 0.642), Vector2(0.786, 0.631), Vector2(0.825, 0.611), Vector2(0.856, 0.579),
		Vector2(0.874, 0.539), Vector2(0.880, 0.495), Vector2(0.872, 0.452), Vector2(0.851, 0.413),
		Vector2(0.819, 0.384), Vector2(0.779, 0.366), Vector2(0.735, 0.356), Vector2(0.691, 0.352),
		Vector2(0.647, 0.353), Vector2(0.603, 0.355), Vector2(0.559, 0.357), Vector2(0.515, 0.358),
		Vector2(0.470, 0.358), Vector2(0.426, 0.357), Vector2(0.382, 0.355), Vector2(0.338, 0.354),
		Vector2(0.293, 0.355), Vector2(0.249, 0.359), Vector2(0.206, 0.370), Vector2(0.168, 0.391),
		Vector2(0.137, 0.423), Vector2(0.121, 0.463), Vector2(0.120, 0.508), Vector2(0.128, 0.551),
		Vector2(0.144, 0.592), Vector2(0.173, 0.625),
	],
	"red_gorge": [
		Vector2(0.204, 0.744), Vector2(0.283, 0.757), Vector2(0.364, 0.749), Vector2(0.446, 0.740),
		Vector2(0.528, 0.740), Vector2(0.610, 0.744), Vector2(0.691, 0.745), Vector2(0.773, 0.732),
		Vector2(0.848, 0.703), Vector2(0.880, 0.639), Vector2(0.810, 0.609), Vector2(0.730, 0.630),
		Vector2(0.654, 0.615), Vector2(0.666, 0.551), Vector2(0.745, 0.544), Vector2(0.827, 0.547),
		Vector2(0.875, 0.491), Vector2(0.805, 0.452), Vector2(0.725, 0.458), Vector2(0.644, 0.453),
		Vector2(0.605, 0.395), Vector2(0.680, 0.365), Vector2(0.761, 0.360), Vector2(0.811, 0.303),
		Vector2(0.765, 0.247), Vector2(0.684, 0.243), Vector2(0.602, 0.247), Vector2(0.521, 0.254),
		Vector2(0.439, 0.261), Vector2(0.359, 0.270), Vector2(0.278, 0.286), Vector2(0.202, 0.313),
		Vector2(0.189, 0.379), Vector2(0.261, 0.411), Vector2(0.343, 0.407), Vector2(0.416, 0.437),
		Vector2(0.408, 0.501), Vector2(0.329, 0.520), Vector2(0.247, 0.529), Vector2(0.173, 0.560),
		Vector2(0.120, 0.622), Vector2(0.135, 0.697),
	],
}

@export var track_key: String = "fern_run":
	set(value):
		track_key = value
		queue_redraw()
@export var best_lap: String = "--:--.--":
	set(value):
		best_lap = value
		queue_redraw()
@export var footer_text: String = "CLASS S · RWD":
	set(value):
		footer_text = value
		queue_redraw()


# Local waypoints for the illustrated FernRun route.
const FERN_RUN := [
	Vector2(23,116), Vector2(24,108), Vector2(34,103), Vector2(44,96),
	Vector2(62,89), Vector2(59,71), Vector2(64,69), Vector2(73,75),
	Vector2(76,70), Vector2(70,62), Vector2(74,57), Vector2(84,61),
	Vector2(91,54), Vector2(106,58), Vector2(132,43), Vector2(141,49),
	Vector2(138,57), Vector2(124,67), Vector2(124,76), Vector2(131,94),
	Vector2(123,99), Vector2(111,82), Vector2(101,81), Vector2(93,76),
	Vector2(88,82), Vector2(100,99), Vector2(94,103), Vector2(85,92),
	Vector2(81,95), Vector2(83,108), Vector2(76,113), Vector2(54,106),
	Vector2(32,119)]


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * 1.875)
	var edge := Color("444c55")
	var panel := PackedVector2Array([Vector2(0,13),Vector2(14,0),Vector2(164,0),
		Vector2(164,151),Vector2(154,161),Vector2(59,161),Vector2(42,144),
		Vector2(6,144),Vector2(0,137),Vector2(0,13)])
	draw_colored_polygon(panel, Color("171d22ee"))
	draw_polyline(panel, edge, 1, true)
	for y in [28,135]:
		draw_line(Vector2(0,y), Vector2(164,y), edge, 1)
	draw_polyline(PackedVector2Array([Vector2(13,149),Vector2(40,149),Vector2(47,156)]),
		Color("e6ab53"), 1, true)

	for y in [121, 126]:
		draw_line(Vector2(151,y), Vector2(134,y), Color("71777d"), 0.8, true)
		draw_circle(Vector2(151,y), 1, Color("71777d"))
	draw_polyline(PackedVector2Array([Vector2(117,130), Vector2(126,130), Vector2(135,121)]),
		Color("71777d"), 0.8, true)

	var points := route_points(track_key)
	for width in [10, 7, 4]:
		draw_polyline(points, Color("ffa6380a"), width, false)
	draw_polyline(points, Color("cfa86c"), 2.2, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2(0.88, 0.94))
	var muted := Color("aeb5ba")
	draw_string(UI_FONT, Vector2(36,39), "BEST LAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, muted)
	draw_string(UI_FONT, Vector2(140,40), best_lap, HORIZONTAL_ALIGNMENT_RIGHT, 185, 37)
	draw_string(UI_FONT, Vector2(98,304), footer_text, HORIZONTAL_ALIGNMENT_RIGHT, 227, 26, muted)


static func route_points(key: String) -> PackedVector2Array:
	var points := PackedVector2Array()
	if key == "fern_run":
		var n := FERN_RUN.size()
		for i in n:
			for step in 6:
				points.append(FERN_RUN[i].cubic_interpolate(FERN_RUN[(i+1)%n],
					FERN_RUN[i-1], FERN_RUN[(i+2)%n], step / 6.0))
	else:
		for pt in TRACK_SPLINES[key]:
			points.append(pt * Vector2(158,142) + Vector2(3,11))
	points.append(points[0])
	return points
