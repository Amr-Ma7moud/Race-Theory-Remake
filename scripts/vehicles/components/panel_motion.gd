extends Node

const LIGHT_PROFILES_PATH := "res://resources/vehicles/light_profiles.json"

static var _light_profiles_cache: Dictionary = {}
static var _light_profiles_loaded := false

# The first half of each reviewed Showcase clip moves from closed to open.
var _player: AnimationPlayer
var _duration := 1.0
var _fraction := 0.0
var _target := 0.0
var _lamps: Array[StandardMaterial3D] = []
var _signals: Array[StandardMaterial3D] = []
var _taillights: Array[StandardMaterial3D] = []
var _brake_lights: Array[StandardMaterial3D] = []
var _lamp_rest: Dictionary = {}


static func _get_light_profile(vehicle_id: int) -> Dictionary:
	if not _light_profiles_loaded:
		_light_profiles_loaded = true
		if FileAccess.file_exists(LIGHT_PROFILES_PATH):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(LIGHT_PROFILES_PATH))
			if parsed is Dictionary:
				_light_profiles_cache = parsed
	return _light_profiles_cache.get(str(vehicle_id), {})


static func has_light_profile(vehicle_id: int) -> bool:
	var p := _get_light_profile(vehicle_id)
	return not p.is_empty()


static func _matches_any(mat_name: String, patterns: Array) -> bool:
	var lower := mat_name.to_lower()
	for pat in patterns:
		var p := str(pat).to_lower()
		if p.ends_with("*"):
			if lower.begins_with(p.substr(0, p.length() - 1)):
				return true
		elif lower == p:
			return true
	return false


func bind(player: AnimationPlayer, vehicle_root: Node3D = null, vehicle_id: int = 0) -> void:
	_player = player
	if _player and _player.has_animation("Showcase"):
		_duration = maxf(0.25, _player.get_animation("Showcase").length * 0.5)
		_player.play("Showcase")
		_player.pause()
	else:
		_duration = 1.0

	var root_search: Node = vehicle_root if vehicle_root else (_player.get_parent() if _player else null)
	var profile := _get_light_profile(vehicle_id)
	var head_pats: Array = profile.get("headlights", [])
	var sig_pats: Array = profile.get("indicators", [])
	var tail_pats: Array = profile.get("taillights", [])
	var brake_pats: Array = profile.get("brake_lights", [])

	# Duplicate only animated surfaces so instances never share lamp state.
	if root_search:
		for body in root_search.find_children("*", "MeshInstance3D", true, false):
			if not body.mesh:
				continue
			for i in body.mesh.get_surface_count():
				var mat := body.get_active_material(i) as StandardMaterial3D
				if not mat:
					continue
				var mname := mat.resource_name
				if mname.is_empty():
					continue
				var kind := ""
				if _matches_any(mname, sig_pats):
					kind = "signal"
				elif _matches_any(mname, head_pats):
					kind = "head"
				elif _matches_any(mname, brake_pats):
					kind = "brake"
				elif _matches_any(mname, tail_pats):
					kind = "tail"
				if kind.is_empty():
					continue
				var lamp := mat.duplicate() as StandardMaterial3D
				var base_energy := lamp.emission_energy_multiplier
				var was_enabled := lamp.emission_enabled
				var base_color := lamp.emission
				body.set_surface_override_material(i, lamp)
				_lamp_rest[lamp] = {
					"enabled": was_enabled,
					"energy": base_energy,
					"color": base_color,
					"kind": kind,
				}
				match kind:
					"signal":
						_signals.append(lamp)
					"head":
						_lamps.append(lamp)
					"tail":
						_taillights.append(lamp)
					"brake":
						_brake_lights.append(lamp)
	sample(0.0)
	set_process(false)


func sample(fraction: float) -> void:
	_fraction = clampf(fraction, 0.0, 1.0)
	if _player and _player.has_animation("Showcase"):
		_player.seek(_duration * _fraction, true)
	if is_zero_approx(_fraction):
		for lamp in _lamp_rest:
			var original: Dictionary = _lamp_rest[lamp]
			lamp.emission = original.color
			lamp.emission_enabled = original.enabled
			lamp.emission_energy_multiplier = original.energy
		return
	# Two indicator pulses while folding, then hold running/tail/brake lights.
	for lamp in _signals:
		var rest: Dictionary = _lamp_rest[lamp]
		var pulse := pow(sin(TAU * _fraction), 4)
		if _fraction > 0.001 and _fraction < 0.999 and not rest["enabled"]:
			lamp.emission_enabled = true
			lamp.emission = Color(1.0, 0.55, 0.05)
		elif not rest["enabled"]:
			lamp.emission_enabled = false
		lamp.emission_energy_multiplier = rest["energy"] + 20.0 * pulse
	for lamp in _lamps:
		var rest: Dictionary = _lamp_rest[lamp]
		var level := smoothstep(0.4, 1.0, _fraction)
		if level > 0.01 and not rest["enabled"]:
			lamp.emission_enabled = true
			lamp.emission = Color(1.0, 0.97, 0.88)
		elif not rest["enabled"] and level <= 0.01:
			lamp.emission_enabled = false
		lamp.emission_energy_multiplier = rest["energy"] + 32.0 * level
	for lamp in _taillights:
		var rest: Dictionary = _lamp_rest[lamp]
		var level := smoothstep(0.3, 0.9, _fraction)
		if level > 0.01 and not rest["enabled"]:
			lamp.emission_enabled = true
			lamp.emission = Color(0.95, 0.08, 0.05)
		elif not rest["enabled"] and level <= 0.01:
			lamp.emission_enabled = false
		lamp.emission_energy_multiplier = rest["energy"] + 12.0 * level
	for lamp in _brake_lights:
		var rest: Dictionary = _lamp_rest[lamp]
		var level := smoothstep(0.5, 1.0, _fraction)
		if level > 0.01 and not rest["enabled"]:
			lamp.emission_enabled = true
			lamp.emission = Color(1.0, 0.06, 0.03)
		elif not rest["enabled"] and level <= 0.01:
			lamp.emission_enabled = false
		lamp.emission_energy_multiplier = rest["energy"] + 24.0 * level


func set_running_lights(enabled: bool) -> void:
	if not enabled:
		sample(0.0)
		return
	for lamp in _lamps:
		var rest: Dictionary = _lamp_rest[lamp]
		lamp.emission_enabled = true
		lamp.emission = rest["color"] if rest["enabled"] else Color(1.0, 0.94, 0.78)
		lamp.emission_energy_multiplier = rest["energy"] + 22.0
	for lamp in _taillights:
		var rest: Dictionary = _lamp_rest[lamp]
		lamp.emission_enabled = true
		lamp.emission = rest["color"] if rest["enabled"] else Color(0.98, 0.08, 0.05)
		lamp.emission_energy_multiplier = rest["energy"] + 12.0


# Only bind explicitly profiled brake materials. Running lamps keep their own state.
func set_brake_intensity(amount: float) -> void:
	for lamp in _brake_lights:
		var rest: Dictionary = _lamp_rest[lamp]
		lamp.emission_enabled = rest.enabled or amount > 0
		lamp.emission = Color(1.0, 0.04, 0.02) if amount > 0 else rest.color
		lamp.emission_energy_multiplier = rest.energy + 24.0 * clampf(amount, 0, 1)


func toggle() -> void:
	_target = 1.0 - _target
	set_process(true)


func _process(delta: float) -> void:
	sample(move_toward(_fraction, _target, delta / _duration))
	if _fraction == _target:
		set_process(false)
