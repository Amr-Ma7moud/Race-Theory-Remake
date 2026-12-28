extends Resource
## Versioned, bounded continuous policy. Training and inference share the same mapping.
const VERSION := "rt1-obs21-steer-gas-brake-hand-60hz"
const LOW := [0.8, 0.7, 0.1, 0.5, 85.0, 35.0, 0.15]
const HIGH := [2.5, 2.7, 1.0, 1.9, 145.0, 120.0, 0.6]
@export var schema := ""
@export var weights := PackedFloat64Array()
@export var training_seed := 0
@export var training_return := 0.0


func valid() -> bool:
	if schema != VERSION or weights.size() != LOW.size():
		return false
	for i in weights.size():
		if not is_finite(weights[i]) or weights[i] < LOW[i] or weights[i] > HIGH[i]:
			return false
	return true


func act(obs: PackedFloat32Array, cap_kmh := INF) -> Array:
	if obs.size() != 21 or not valid():
		return []
	for x in obs:
		if not is_finite(x):
			return []
	var w := weights
	var steer := w[0] * obs[4] + w[1] * obs[7] + w[2] * (obs[10] - obs[7]) - w[3] * obs[2]
	var bend := maxf(absf(obs[10] - obs[4]), w[6] * absf(obs[13] - obs[4]))
	var speed := maxf(55.0, w[4] - w[5] * bend)
	var gap := minf(speed, cap_kmh) - obs[0] * 360.0
	return [clampf(steer, -1, 1), clampf(gap / 9, 0, 1), clampf(-gap / 9, 0, 1), 0.0, speed]
