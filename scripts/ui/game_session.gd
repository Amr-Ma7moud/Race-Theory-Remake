class_name GameSession
extends RefCounted
## Holds the player's current vehicle, circuit, mode, and in-memory lap records.

enum Mode { FREE_DRIVE, TIME_TRIAL }

static var selected_vehicle_id: int = 0
static var selected_circuit_key: String = ""
static var selected_mode: Mode = Mode.FREE_DRIVE
static var best_laps: Dictionary = {}


static func mode_label(mode: Mode) -> String:
	return "TIME TRIAL" if mode == Mode.TIME_TRIAL else "FREE DRIVE"


static func record_key(circuit_key: String, vehicle_id: int) -> String:
	return "%s:%d" % [circuit_key, vehicle_id]


static func get_best_record(circuit_key: String, vehicle_id: int) -> Dictionary:
	if circuit_key.is_empty() or vehicle_id <= 0:
		return {}
	var key := record_key(circuit_key, vehicle_id)
	return best_laps.get(key, {})


static func get_best_lap(circuit_key: String, vehicle_id: int) -> float:
	var rec := get_best_record(circuit_key, vehicle_id)
	return float(rec.get("time", -1.0)) if not rec.is_empty() else -1.0


static func record_best_lap(circuit_key: String, vehicle_id: int, lap_time: float,
		sector_times: PackedFloat32Array) -> bool:
	if circuit_key.is_empty() or vehicle_id <= 0 or not is_finite(lap_time) or lap_time <= 0.0:
		return false
	var current := get_best_lap(circuit_key, vehicle_id)
	if current >= 0.0 and lap_time >= current:
		return false
	best_laps[record_key(circuit_key, vehicle_id)] = {
		"time": lap_time,
		"sectors": sector_times.duplicate(),
	}
	return true


static func clear_records() -> void:
	best_laps.clear()
