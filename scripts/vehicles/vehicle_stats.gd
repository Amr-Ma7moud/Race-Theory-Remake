class_name VehicleStats
extends Resource

# Fictional balance targets. Each definition owns its tuning data.
@export_enum("FWD", "RWD", "AWD") var drive: String
@export_range(1, 10) var gears: int
@export_range(1, 3000) var power_hp: int
@export_range(1, 4000) var torque_nm: int
@export_range(400, 3000) var mass_kg: int
@export_range(100, 500) var top_speed_kmh: int
@export_range(1.5, 15, 0.1) var sprint_seconds: float
@export_range(15, 60, 0.1) var stopping_metres: float
@export_range(1, 100) var handling: int


func overall() -> int:
	# Equal weight for top speed, 0–100, 100–0 and cornering.
	var speed := clampf(inverse_lerp(100.0, 500.0, top_speed_kmh), 0, 1)
	var launch := clampf(inverse_lerp(10.0, 1.5, sprint_seconds), 0, 1)
	var brakes := clampf(inverse_lerp(50.0, 18.0, stopping_metres), 0, 1)
	return roundi(25.0 * (speed + launch + brakes) + handling * 0.25)
