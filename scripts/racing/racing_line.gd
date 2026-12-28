extends RefCounted
## Geometry and braking profiles shared by racers on one immutable CircuitRoute.
const Pace = preload("res://scripts/racing/race_pace.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const CACHE_KEY := &"racing_line"
const MAX_OFFSET := 2.0

var points := PackedVector3Array()
var curvature := PackedFloat32Array()
var _speeds := {}


static func for_route(route: Route):
	if not route.has_meta(CACHE_KEY):
		route.set_meta(CACHE_KEY, new(route))
	return route.get_meta(CACHE_KEY)


func _init(route: Route) -> void:
	var count := route.size()
	var bends := PackedFloat32Array()
	bends.resize(count)
	for i in count:
		var d := route.distances[i]
		var before := route.forwards[route.station_at_distance(d - 12.0)]
		var after := route.forwards[route.station_at_distance(d + 12.0)]
		bends[i] = (after - before).dot(route.rights[i])

	# Turn inward at the apex and set up wide on entry and exit. Reserve
	# two metres on each edge for body half-width and tracking error.
	var offsets := PackedFloat32Array()
	offsets.resize(count)
	for i in count:
		var d := route.distances[i]
		var entry := bends[route.station_at_distance(d + 32.0)]
		var exit_bend := bends[route.station_at_distance(d - 32.0)]
		var bias := bends[i] - (entry + exit_bend) * 0.5
		offsets[i] = clampf(bias * 5.0, -MAX_OFFSET, MAX_OFFSET)
	points.resize(count)
	for i in count:
		var sum := 0.0
		for j in range(-8, 9):
			sum += offsets[posmod(i + j, count)] * (9 - absi(j))
		var limit := maxf(0.0, route.widths[i] * 0.5 - 2.0)
		points[i] = route.points[i] + route.rights[i] * clampf(sum / 81.0, -limit, limit)

	curvature.resize(count)
	for i in count:
		var d := route.distances[i]
		var before := points[route.station_at_distance(d - 8.0)]
		var after := points[route.station_at_distance(d + 8.0)]
		var a := (points[i] - before).slide(route.ups[i])
		var b := (after - points[i]).slide(route.ups[i])
		curvature[i] = 2.0 * a.angle_to(b) / maxf(a.length() + b.length(), 0.01)


func speeds_for(stats: VehicleStats, level := 1) -> PackedFloat32Array:
	var key := Vector4(stats.handling, stats.stopping_metres, stats.top_speed_kmh, level)
	if _speeds.has(key):
		return _speeds[key]
	var speeds := PackedFloat32Array()
	var count := points.size()
	speeds.resize(count)
	# Estimate lateral acceleration from handling. Also stay inside the
	# controller's speed-dependent yaw authority, leaving room for correction.
	var lateral_accel: float = (8.0 + 0.08 * stats.handling) * Pace.GRIP[level]
	var yaw: float = 0.55 * 3.6 * (0.72 + 0.003 * stats.handling) * Pace.YAW[level]
	for i in count:
		var k := maxf(curvature[i], 0.0001)
		var steering_limit := (sqrt(1.0 + 0.14 * yaw / k) - 1.0) / 0.07
		speeds[i] = minf(stats.top_speed_kmh * Pace.TOP[level] / 3.6, minf(sqrt(lateral_accel / k), steering_limit))

	# v_in^2 <= v_out^2 + 2*a*distance. Two passes include braking
	# across the start line. Keep a margin for smoothing and sampled inputs.
	var braking: float = pow(100.0 / 3.6, 2) / (2.0 * stats.stopping_metres) * Pace.BRAKING[level]
	for pass_index in 2:
		for i in range(count - 1, -1, -1):
			var j := (i + 1) % count
			var ds := points[i].distance_to(points[j])
			speeds[i] = minf(speeds[i], sqrt(speeds[j] * speeds[j] + 2.0 * braking * ds))
	_speeds[key] = speeds
	return speeds
