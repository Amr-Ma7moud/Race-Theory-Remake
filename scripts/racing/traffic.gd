extends RefCounted
## One snapshot per entrant. Read all poses before issuing any AI commands.
const Route = preload("res://scripts/racing/circuit_route.gd")
const Controller = preload("res://scripts/driving/car_controller.gd")

var station := -1
var along := 0.0
var lateral := 0.0
var speed := 0.0
var half_width := 0.0
var half_length := 0.0
var braking := 6.0
var cap_kmh := INF
var desired_kmh := 0.0
var lane := 0.0
var holding_lane := false
var passing_slot := 0
var stalled := 0.0
var stuck_events := 0
var passes := 0
var attack := false
var _ahead := {}
var _defense_time := 0.0
var _defense_cooldown := 0.0
var _inside := 0.0


func reset_tracking() -> void:
	station = -1
	stalled = 0.0
	desired_kmh = 0.0
	passing_slot = 0
	_ahead.clear()
	_defense_time = 0.0
	_defense_cooldown = 0.0


func observe(route: Route, car: Controller) -> void:
	station = route.find_nearest_station(car.global_position, station, 12)
	var forward := route.forwards[station]
	along = route.distances[station] + (car.global_position - route.points[station]).dot(forward)
	lateral = route.signed_lateral_offset(station, car.global_position)
	speed = car.velocity.dot(forward)
	var size := car.model.body_bounds.size
	var side := absf(car.global_basis.x.dot(forward))
	half_width = (size.x + side * size.z) * 0.5
	half_length = size.z * 0.5
	braking = Controller.HUNDRED * Controller.HUNDRED / (2.0 * car.stats.stopping_metres) * 0.72


func plan(route: Route, racers: Array, can_pass: bool, delta: float) -> void:
	cap_kmh = INF
	holding_lane = false
	_defense_time = maxf(0.0, _defense_time - delta)
	_defense_cooldown = maxf(0.0, _defense_cooldown - delta)
	var challenged := false
	var clear_to_move := true
	var nearest := INF
	var leader = null
	var left_clear := true
	var right_clear := true
	var alongside := false
	var passing_gap := INF
	var merge_unsafe := false
	# A fixed 100 m horizon is too short for fast approaches to a queue.
	var horizon := maxf(100.0, speed * speed / (2.0 * braking) + maxf(speed, 0.0) * 0.35 + 15.0)
	var pass_range := maxf(42.0, speed * 1.15)
	var room := 4.5 if attack else 3.6
	var straight := true
	for distance in [0.0, 12.0, 26.0, 45.0, 65.0]:
		var i := route.station_at_distance(along + distance)
		room = minf(room, route.widths[i] * 0.5 - half_width - 0.65)
		if route.forwards[station].dot(route.forwards[i]) < 0.945:
			straight = false
	for rival in racers:
		var other = rival.traffic
		if other == self or rival.finish >= 0:
			continue
		var gap := wrapf(other.along - along, -route.total_length * 0.5, route.total_length * 0.5)
		if attack:
			var approach: float = other.speed - speed
			if absf(gap) < half_length + other.half_length + 7.0:
				clear_to_move = false
			if rival.slot == 1 and approach > 1.0 and -gap > 12.0 + approach * 0.8 and -gap < speed * 0.9:
				challenged = true
		# Count a physical clearance even when the maneuver changes target
		# while passing a queue. Ignore wrap jumps and recovery teleports.
		if _ahead.has(rival.slot) and absf(gap - _ahead[rival.slot]) > 8.0:
			_ahead.erase(rival.slot)
		if gap >= 9.0 and gap < 100.0:
			_ahead[rival.slot] = gap
		elif _ahead.has(rival.slot):
			if gap < -9.0 and speed > 0.0:
				passes += 1
				_ahead.erase(rival.slot)
			else:
				_ahead[rival.slot] = gap
		var clearance: float = half_width + other.half_width + 0.6
		# Do not merge back across a bumper when there is too little room
		# to match speeds. This also covers a second car in the same queue.
		var closing := maxf(0.0, speed - other.speed)
		var merge_gap: float = half_length + other.half_length + 3.0 + closing * 0.45 + closing * closing / 16.0
		if gap > 0.0 and gap < merge_gap and absf(lateral) > absf(other.lateral) and absf(lateral - other.lateral) > clearance:
			merge_unsafe = true
		if rival.slot == passing_slot:
			passing_gap = gap
		if gap > -10.0 and gap < pass_range + 8.0:
			left_clear = left_clear and absf(other.lateral + room) > clearance
			right_clear = right_clear and absf(other.lateral - room) > clearance
		if absf(gap) < half_length + other.half_length + 2.0:
			alongside = true
		var buffer := 0.0 if attack and passing_slot == rival.slot else 0.5
		if gap > 0 and gap < nearest and gap < horizon and absf(other.lateral - lateral) < clearance + buffer:
			nearest = gap
			leader = rival

	if passing_slot:
		if passing_gap < -9.0 or passing_gap > pass_range + 13.0:
			passing_slot = 0
		elif passing_gap > 0.0 and not alongside and not merge_unsafe:
			var clear := left_clear if lane < 0 else right_clear
			if not straight or not clear:
				passing_slot = 0
	# A high target speed during launch does not mean we are gaining on another car.
	var gaining: bool = leader != null and (leader.slot == 1 or speed > leader.traffic.speed + 2.0 or leader.traffic.speed < 1.0)
	if not passing_slot and can_pass and straight and gaining and not alongside and nearest < pass_range \
			and maxf(speed, desired_kmh / 3.6) > leader.traffic.speed + 1.0 \
			and room > 2.5 and (left_clear or right_clear):
		passing_slot = leader.slot
		lane = -room if left_clear and (not right_clear or lateral <= 0) else room

	if passing_slot:
		holding_lane = true
		lane = signf(lane) * maxf(0.0, room)
	elif merge_unsafe and can_pass:
		holding_lane = true
		lane = signf(lateral) * maxf(room, 0.0)
	elif alongside:
		# Hold position until the overlap clears, including a two-wide grid start.
		holding_lane = true
		lane = clampf(lateral, -maxf(room, 0), maxf(room, 0))

	# Commit once to the inside of the next bend. Stop changing lanes when
	# challenged at close quarters and always prioritize an existing pass.
	if holding_lane or not clear_to_move:
		_defense_time = 0.0
	elif attack and room > 2.0:
		if challenged and _defense_cooldown <= 0.0 and nearest > 40.0:
			var entry := route.station_at_distance(along + 65.0)
			var bend := route.forwards[entry].dot(route.rights[station])
			if absf(bend) > 0.18:
				_inside = signf(bend) * 1.8
				_defense_time = 0.65
				_defense_cooldown = 3.0
		if _defense_time > 0.0:
			holding_lane = true
			lane = move_toward(lateral, _inside, 0.8)

	if leader:
		var front = leader.traffic
		var free := maxf(0.0, nearest - half_length - front.half_length - 2.0)
		var pace := maxf(0.0, front.speed)
		# Close the gap only after selecting a passing lane. Keep the stopping-distance guard.
		var headway := 0.45 if attack else 0.75
		if passing_slot == leader.slot:
			headway = 0.28 if attack else 0.55
		var follow := maxf(0.0, pace + (free - pace * headway) * 0.95)
		cap_kmh = 3.6 * minf(follow, sqrt(pace * pace + 2.0 * braking * free))
	if speed < 0.8 and cap_kmh > 6.0:
		stalled += delta
	else:
		stalled = 0.0


func target(point: Vector3, route: Route, aim: int) -> Vector3:
	if not holding_lane:
		return point
	return point + route.rights[aim] * (lane - route.signed_lateral_offset(aim, point))
