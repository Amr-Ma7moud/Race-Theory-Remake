# godot --headless --fixed-fps 60 --script tests/rl_environment.gd
extends SceneTree

const Worker = preload("res://scripts/racing/rl/environment.gd")
const TRACK := "res://scenes/world/main_world.tscn"
const ZERO := [0, 0, 0, 0]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func valid(result: Dictionary) -> bool:
	if not is_finite(result.reward) or result.observation.size() != Worker.OBS_SIZE:
		return false
	for x in result.observation:
		if not is_finite(x) or absf(x) > 1.0:
			return false
	return true


func _run() -> void:
	var world: Node3D = load(TRACK).instantiate()
	root.add_child(world)
	var env := Worker.new()
	if not env.setup(world):
		quit(1)
		return
	await physics_frame
	await physics_frame
	_replay(env)
	_exploits(env)
	await _lap(env)
	world.free()
	await process_frame
	world = load(TRACK).instantiate()
	root.add_child(world)
	env = Worker.new()
	if not env.setup(world, 69, true):
		quit(1)
		return
	await physics_frame
	await physics_frame
	var initial := env.reset(22)
	check(initial.observation[16] == 1 and initial.observation[18] > 0, "rival ahead")
	for i in 120:
		await physics_frame
		check(valid(env.step(ZERO)), "traffic observation")
	check(env.rival.speed_kmh > 0 and env.reason.is_empty(), "live traffic")
	check(env.reset(22).observation == initial.observation, "traffic reset")
	world.free()
	print("RL failures=", failures)
	quit(int(failures > 0))


func _replay(env: Worker) -> void:
	var poses := PackedVector3Array()
	var rewards := PackedFloat64Array()
	var drift := 0.0
	var reward_error := 0.0
	for run in 2:
		var start := env.reset(41, 180)
		check(valid(start) and start.reward == 0 and start.observation[16] == 0, "initial solo observation")
		for i in 180:
			var result := env.step([0.04 * sin(i * 0.06), 0.8, 0.0, 0.0])
			check(valid(result), "replay observation")
			if run == 0:
				poses.append(env.car.global_position)
				rewards.append(result.reward)
			else:
				drift = maxf(drift, poses[i].distance_to(env.car.global_position))
				reward_error = maxf(reward_error, absf(rewards[i] - result.reward))
			if i == 179:
				check(result.truncated and not result.terminated and result.reason == "timeout", "timeout")
	print("Replay max distance=", drift, " max reward error=", reward_error)
	check(drift <= 0.001 and reward_error <= 0.00001, "seed replay")
	env.reset(42)
	check(env.car.global_position.distance_to(poses[0]) > 0.001, "different seed")
	for action in [[NAN, 0, 0, 0], [0, INF, 0, 0], [0, "bad", 0, 0], [0]]:
		env.reset(42)
		var bad := env.step(action)
		check(valid(bad) and bad.reason == "invalid_action" and bad.terminated and bad.reward < 0, "invalid control")
	env.reset(42)
	var limited := env.step([42, 40, -3, -1])
	check(valid(limited) and absf(env.car.steering) <= 1 and env.car.throttle <= 1 and env.car.brake == 0, "limits")


func _exploits(env: Worker) -> void:
	for i in 50:
		check(env.reset(7).reward == 0 and env.ticks == 0 and env.step(ZERO).reward <= 0, "reset farming")
	env.reset(7)
	for i in 480:
		env.step(ZERO)
	check(env.reason == "stalled" and env.step(ZERO).reward == 0, "idle")
	env.reset(7)
	var reverse := 0.0
	for i in 240:
		reverse += env.step([0, 0, 1, 0]).reward
	check(reverse < 0 and env.reason == "wrong_way", "reverse")
	env.reset(7)
	env.car.global_position = env.tracker.gates[2].position
	check(env.step(ZERO).reason == "discontinuity", "shortcut")
	# Repeat a small circle after the timing line, preserving the gate tracker.
	env.reset(7)
	while env.tracker.lap_number == 0 and env.reason.is_empty():
		env.step([0, 1, 0, 0])
	var origin := env.car.global_position
	var repeat_reward := 0.0
	for i in 600:
		var angle := TAU * i / 60.0
		env.car.global_position = origin + env.car.global_basis * Vector3(sin(angle), 0, cos(angle) - 1.0)
		env.car.velocity = -env.car.global_basis.z * 1.0
		var result := env.step(ZERO)
		if i >= 60:
			repeat_reward += result.reward
		if result.terminated:
			break
	print("Circle repeated reward=", repeat_reward, " reason=", env.reason)
	check(repeat_reward <= 0 and env.reason == "stalled", "circling")


func _lap(env: Worker) -> void:
	env.reset(7)
	var begin := Time.get_ticks_usec()
	var total := 0.0
	while env.reason.is_empty():
		if env.ticks % 60 == 0:
			await physics_frame
		var point: Vector3 = env.route.sample_at_distance(env.route.distances[env.station] + 12.0).position
		var local := env.car.to_local(point)
		var result := env.step([atan2(local.x, -local.z) * 3.0, 0.5 if env.car.speed_kmh < 60 else 0.0, 0, 0])
		total += result.reward
		if not valid(result):
			check(false, "nonfinite lap")
			break
	var seconds := (Time.get_ticks_usec() - begin) / 1e6
	print("Solo reason=", env.reason, " impacts=", env.impacts, " ticks=", env.ticks, " reward=", total,
		" seconds=", seconds, " steps/s=", env.ticks / seconds)
	check(env.reason == "finish" and env.impacts == 0 and total > 0 and not env._dirty, "clean finish")
	check(env.step(ZERO).reward == 0, "finish farming")
