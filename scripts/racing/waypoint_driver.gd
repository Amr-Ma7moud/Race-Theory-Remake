extends RefCounted
## Centerline waypoint driver. One instance per racer. Call reset after moving the car to a new grid or recovery pose.

const Traffic = preload("res://scripts/racing/traffic.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Line = preload("res://scripts/racing/racing_line.gd")
var _line: Line
var pace := preload("res://scripts/racing/race_pace.gd").new()
var station := -1
var target_kmh := 0.0
var _route: Route


func _init(route: Route) -> void:
	_route = route
	if route and route.is_valid:
		_line = Line.for_route(route)


func reset() -> void:
	station = -1
	target_kmh = 0.0


func step(car: Controller, delta: float, traffic: Traffic = null) -> void:
	if not _route or not _route.is_valid:
		car.clear_inputs()
		return
	# Only search globally on spawn. Stay on this branch of nearby switchbacks.
	station = _route.find_nearest_station(car.global_position, station, 8)
	var distance := _route.distance_at_station(station)
	var lookahead := clampf(7.0 + car.speed_kmh * 0.09, 7.0, 32.0)
	if pace.level >= 2:
		lookahead = pace.fast_lookahead(car.speed_kmh)
	var waypoint: Vector3 = _route.sample_at_distance(distance + lookahead).position
	if traffic:
		waypoint = traffic.target(waypoint, _route, _route.station_at_distance(distance + lookahead))
	var local := car.to_local(waypoint)
	var turn := clampf(atan2(local.x, -local.z) * (3.0 + smoothstep(140, 280, car.speed_kmh) * 1.8), -1.0, 1.0)

	target_kmh = pace.target(_route, _line, car, station, traffic)
	pace.drive(car, delta, pace.precision_turn(car, local) if pace.level >= 2 else turn)
