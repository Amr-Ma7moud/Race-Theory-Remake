extends RefCounted
## Local policy with the same traffic supervisor as the other drivers.
const Policy = preload("res://scripts/racing/rl/policy.gd")
const Worker = preload("res://scripts/racing/rl/environment.gd")
const Waypoint = preload("res://scripts/racing/waypoint_driver.gd")
const Traffic = preload("res://scripts/racing/traffic.gd")
const Line = preload("res://scripts/racing/racing_line.gd")
const MODEL := "res://scripts/racing/rl/highland_v1.tres"

var policy: Policy
var fallback: Waypoint
var _line: Line
var pace := preload("res://scripts/racing/race_pace.gd").new()
var station := -1
var target_kmh := 0.0
var _route: Worker.Route


static func read_policy(path := MODEL) -> Policy:
	if not ResourceLoader.exists(path):
		return null
	var model := load(path) as Policy
	return model if model and model.valid() else null


func _init(route: Worker.Route, path := MODEL) -> void:
	_route = route
	if route and route.is_valid:
		_line = Line.for_route(route)
	policy = read_policy(path)
	reset()


func reset() -> void:
	station = -1
	target_kmh = 0.0
	fallback = null if policy and policy.valid() else Waypoint.new(_route)


func step(car: Worker.Controller, delta: float, traffic: Traffic = null) -> void:
	if not fallback:
		station = _route.find_nearest_station(car.global_position, station, 12)
		var obs := Worker.observe(_route, car, station)
		if traffic and traffic.holding_lane:
			obs[2] -= 2.0 * traffic.lane / _route.widths[station]
		for i in obs.size():
			obs[i] = clampf(obs[i], -1.0, 1.0)
		var action := policy.act(obs) if policy else []
		if action.size() == 5:
			# Retain the learned bend preference relative to its training cruise.
			# The shared braking profile supplies the absolute vehicle speed.
			var preference := lerpf(0.90, 1.0, action[4] / policy.weights[4])
			target_kmh = pace.target(_route, _line, car, station, traffic, preference)
			var turn: float = action[0]
			if pace.level >= 2:
				var aim := _route.station_at_distance(_route.distances[station] + pace.fast_lookahead(car.speed_kmh))
				var point := _line.points[aim]
				if traffic:
					point = traffic.target(point, _route, aim)
				# Constrain the policy to a safe steering range above training speeds.
				var reference := pace.precision_turn(car, car.to_local(point))
				turn = clampf(turn, reference - 0.06, reference + 0.06)
			pace.drive(car, delta, turn)
			return
		fallback = Waypoint.new(_route)
	fallback.pace = pace
	fallback.step(car, delta, traffic)
	station = fallback.station
	target_kmh = fallback.target_kmh
