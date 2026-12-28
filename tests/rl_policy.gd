# godot --headless --fixed-fps 60 --script tests/rl_policy.gd
extends SceneTree

const RL = preload("res://scripts/racing/rl/driver.gd")
const Worker = preload("res://scripts/racing/rl/environment.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _run() -> void:
	var world: Node3D = load("res://scenes/world/main_world.tscn").instantiate()
	root.add_child(world)
	var env := Worker.new()
	if not env.setup(world):
		quit(1)
		return
	await physics_frame
	await physics_frame
	var initial := env.reset(719)
	var driver := RL.new(env.route)
	if not driver.policy or driver.fallback:
		push_error("Missing trained resource")
		quit(1)
		return
	var invalid := driver.policy.duplicate(true) as RL.Policy
	invalid.schema = "unsupported"
	check(not invalid.valid(), "schema mismatch")
	invalid.schema = RL.Policy.VERSION
	invalid.weights[0] = NAN
	check(not invalid.valid(), "nonfinite weight")
	var obs: PackedFloat32Array = initial.observation
	check(driver.policy.act(obs).size() == 5, "valid prediction")
	obs[0] = NAN
	check(driver.policy.act(obs).is_empty(), "invalid observation")
	var missing := RL.new(env.route, "res://scripts/racing/rl/missing.tres")
	missing.step(env.car, Worker.DT)
	check(missing.fallback != null and env.car.throttle > 0, "missing fallback")
	env.reset(719)
	driver.policy = invalid
	driver.step(env.car, Worker.DT)
	check(driver.fallback != null and env.car.throttle > 0, "live invalid policy fallback")
	for i in 180:
		driver.step(env.car, Worker.DT)
	check(env.car.speed_kmh > 10 and env.impacts == 0, "fallback drives")
	var loaded := RL.read_policy()
	if not loaded:
		quit(1)
		return
	var times := PackedInt64Array()
	var result := env.reset(719)
	for i in 1000:
		var start := Time.get_ticks_usec()
		var action := loaded.act(result.observation)
		times.append(Time.get_ticks_usec() - start)
		result = env.step(action.slice(0, 4))
		check(env.reason.is_empty(), "early failure")
	times.sort()
	print("Policy inference only us p50=", times[500], " p95=", times[950], " max=", times[-1])
	print("Policy failures=", failures)
	quit(int(failures > 0))
