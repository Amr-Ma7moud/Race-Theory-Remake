extends RefCounted
## Difficulty sets the maximum pace. Drivers still need room to accelerate and brake.
const LEVELS := ["Easy", "Medium", "Hard", "Impossible"]
const TOP := [0.68, 0.90, 1.0, 1.0]
const GRIP := [0.72, 1.60, 2.80, 3.6]
const YAW := [0.72, 0.95, 0.99, 1.0]
const BRAKING := [0.65, 0.90, 0.93, 0.95]
const THROTTLE := [0.70, 0.92, 1.0, 1.0]
const PREVIEW_SECONDS := [0.20, 0.13, 0.09, 0.08]
const THROTTLE_TAPER_KMH := [8.0, 6.0, 4.0, 1.0]

var level := 1
var corner_margin := 0.0
var target_kmh := 0.0


static func grid_position(difficulty: String, opponents: int) -> int:
	match difficulty:
		"Medium": return 2
		"Hard": return mini(3, opponents + 1)
		"Impossible": return opponents + 1
	return 1


func configure(difficulty: String) -> void:
	level = LEVELS.find(difficulty)
	if level < 0:
		level = 1


# Only the opponent's race controller owns the upgraded copy. Always tune
# from the catalog resource, so retries cannot compound the upgrades.
func rival_stats(stock: VehicleStats, player: VehicleStats = null) -> VehicleStats:
	if not player:
		player = stock
	var tuned := stock.duplicate() as VehicleStats
	# Keep outliers in the player's performance class even at the edges of the catalog.
	tuned.top_speed_kmh = clampi(stock.top_speed_kmh, roundi(player.top_speed_kmh * 0.92), player.top_speed_kmh)
	tuned.sprint_seconds = clampf(stock.sprint_seconds, player.sprint_seconds * 0.95, player.sprint_seconds * 1.12)
	tuned.stopping_metres = clampf(stock.stopping_metres, player.stopping_metres * 0.95, player.stopping_metres * 1.12)
	tuned.handling = clampi(stock.handling, player.handling - 8, player.handling + 4)
	if level >= 2:
		# A slower car can already take some circuits flat out. Leave a small
		# straight-line passing opportunity instead of making its race unwinnable.
		var fast := smoothstep(220.0, 420.0, player.top_speed_kmh)
		var ceiling := lerpf(0.96, 1.04, fast) if level == 2 else lerpf(0.985, 1.20, fast)
		tuned.top_speed_kmh = mini(500, roundi(player.top_speed_kmh * ceiling))
		tuned.sprint_seconds = maxf(1.0, tuned.sprint_seconds * (0.95 if level == 2 else lerpf(0.96, 0.55, fast)))
		tuned.stopping_metres = maxf(15.0, tuned.stopping_metres * (0.95 if level == 2 else 0.60))
		tuned.handling = mini(100, tuned.handling + (3 if level == 2 else 18))
	return tuned


func target(route, line, car, station: int, traffic, preference := 1.0) -> float:
	var speeds: PackedFloat32Array = line.speeds_for(car.stats, level)
	var preview := maxf(3.0, car.speed_kmh / 3.6 * PREVIEW_SECONDS[level])
	var ahead: int = route.station_at_distance(route.distances[station] + preview)
	target_kmh = minf(speeds[station], speeds[ahead]) * 3.6 * preference
	# A cautious rival leaves a little extra room in bends but can use
	# the full difficulty ceiling on a straight.
	var ceiling: float = car.stats.top_speed_kmh * TOP[level]
	target_kmh *= 1.0 - corner_margin * (1.0 - smoothstep(0.55, 0.95, target_kmh / ceiling))
	if traffic:
		traffic.desired_kmh = target_kmh
		target_kmh = minf(target_kmh, traffic.cap_kmh)
	return target_kmh


func drive(car, delta: float, turn: float) -> void:
	var gap: float = target_kmh - car.speed_kmh
	car.drive(delta, turn, clampf(gap / THROTTLE_TAPER_KMH[level], 0.0, THROTTLE[level]), clampf(-gap / 7.0, 0.0, 1.0), false)


func fast_lookahead(kmh: float) -> float:
	return clampf(7.0 + kmh * 0.08, 7.0, 55.0)


# Small-angle pure pursuit. Divide the requested yaw rate by the full-lock
# rate in CarController, with a little extra gain for steering lag.
func precision_turn(car, local: Vector3) -> float:
	var speed := maxf(0.0, car.speed_kmh / 3.6)
	var yaw: float = 0.55 * 3.6 * (0.72 + 0.003 * car.stats.handling) / (1.0 + speed * 0.035)
	var gain := 2.0 * speed / maxf(1.0, yaw * local.length())
	return clampf(atan2(local.x, -local.z) * clampf(gain * 1.12, 3.5, 14.0), -1.0, 1.0)
