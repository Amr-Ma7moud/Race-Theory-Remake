# godot --headless --fixed-fps 60 --script tests/train_rl.gd -- /tmp/candidate.tres
extends SceneTree

const Worker = preload("res://scripts/racing/rl/environment.gd")
const Policy = preload("res://scripts/racing/rl/policy.gd")
const SEED := 719
const POPULATION := 6
const ELITES := 2
var env := Worker.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].ends_with(".tres") or FileAccess.file_exists(args[0]):
		push_error("Pass a new .tres output path after --")
		quit(1)
		return
	GameSession.steering_sensitivity = 1.0
	var world: Node3D = load("res://scenes/world/main_world.tscn").instantiate()
	root.add_child(world)
	if not env.setup(world, 69):
		quit(1)
		return
	await physics_frame
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var mean := PackedFloat64Array([1.5, 1.5, 0.25, 1.2, 110, 80, 0.35])
	var spread := PackedFloat64Array([0.3, 0.45, 0.16, 0.24, 15, 18, 0.1])
	var best: Policy
	for generation in 3:
		var population: Array[Policy] = []
		for k in POPULATION:
			var policy := Policy.new()
			policy.schema = Policy.VERSION
			policy.training_seed = SEED
			policy.weights = mean.duplicate()
			if k > 0:
				for i in mean.size():
					policy.weights[i] = clampf(rng.randfn(mean[i], spread[i]), Policy.LOW[i], Policy.HIGH[i])
			var result := env.reset(SEED)
			while not result.terminated and not result.truncated:
				if env.ticks % 60 == 0:
					await physics_frame
				result = env.step(policy.act(result.observation).slice(0, 4))
				policy.training_return += result.reward
			print("gen=%d k=%d return=%.5f ticks=%d reason=%s hits=%d" %
				[generation, k, policy.training_return, env.ticks, env.reason, env.impacts])
			population.append(policy)
			if env.reason == "finish" and not env.impacts and (not best or policy.training_return > best.training_return):
				best = policy
		# Cross-entropy method with a variance floor to retain exploration.
		population.sort_custom(func(a, b): return a.training_return > b.training_return)
		for i in mean.size():
			mean[i] = 0
			for k in ELITES:
				mean[i] += population[k].weights[i] / ELITES
			var variance := 0.0
			for k in ELITES:
				variance += pow(population[k].weights[i] - mean[i], 2) / ELITES
			spread[i] = maxf(sqrt(variance), 0.45 * spread[i])
	if not best or ResourceSaver.save(best, args[0]) != OK:
		quit(1)
		return
	print("Best ", best.training_return, " weights ", best.weights)
	quit()
