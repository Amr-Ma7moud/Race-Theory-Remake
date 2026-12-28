extends RefCounted
## Racing line follower. Reset the station hint on recovery or restart.
const Traffic = preload("res://scripts/racing/traffic.gd")
const Route = preload("res://scripts/racing/circuit_route.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")
const Line = preload("res://scripts/racing/racing_line.gd")

var pace := preload("res://scripts/racing/race_pace.gd").new()
var station := -1
var target_kmh := 0.0
var _route: Route
var _line: Line


func _init(route: Route) -> void:
	_route = route
	if route and route.is_valid:
		_line = Line.for_route(route)


func reset() -> void:
	station = -1
	target_kmh = 0.0


func step(car: Controller, delta: float, traffic: Traffic = null) -> void:
	if not _line or not _route.is_valid:
		car.clear_inputs()
		return
	station = _route.find_nearest_station(car.global_position, station, 8)
	var d := _route.distances[station]
	var lookahead := clampf(6.0 + car.speed_kmh * 0.08, 7.0, 32.0)
	if pace.level >= 2:
		lookahead = pace.fast_lookahead(car.speed_kmh)
	var aim := _route.station_at_distance(d + lookahead)
	var point := _line.points[aim]
	if traffic:
		point = traffic.target(point, _route, aim)
	var local := car.to_local(point)
	var turn := clampf(atan2(local.x, -local.z) * (3.4 + smoothstep(140, 280, car.speed_kmh) * 1.4), -1.0, 1.0)

	target_kmh = pace.target(_route, _line, car, station, traffic)
	pace.drive(car, delta, pace.precision_turn(car, local) if pace.level >= 2 else turn)
