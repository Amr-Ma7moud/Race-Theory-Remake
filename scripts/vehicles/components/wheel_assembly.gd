extends Node3D

# The suspension/steering pivot carries both rotating parts and any fixed caliper.
var radius_m: float
var front: bool
var rotor: MeshInstance3D
var _rest: Vector3
var _rest_basis: Basis
var _spin := 0.0


func bind(corner: String, wheel: MeshInstance3D, carrier: MeshInstance3D) -> void:
	name = "Wheel" + corner
	front = corner.begins_with("F")
	_rest = wheel.position
	position = _rest
	rotor = wheel
	_rest_basis = wheel.basis
	radius_m = wheel.get_aabb().size.y * 0.5 * absf(wheel.scale.y)
	wheel.reparent(self, false)
	wheel.position = Vector3.ZERO
	if carrier:
		carrier.reparent(self, false)
		carrier.position = Vector3.ZERO


func pose(steering: float, distance_m: float, compression_m: float) -> void:
	position = _rest + Vector3.UP * compression_m
	rotation.y = steering if front else 0.0
	_spin = fposmod(_spin - distance_m / radius_m, TAU)
	rotor.basis = Basis(Vector3.RIGHT, _spin) * _rest_basis


func reset() -> void:
	_spin = 0.0
	pose(0.0, 0.0, 0.0)
