extends Node3D
## Owned by the race scene. All playback and world-space tire effects leave with it.

const Controller = preload("res://scripts/driving/car_controller.gd")
const Tires = preload("res://scripts/driving/tire_effects.gd")
const SLIP_ON := 3.0
const SLIP_OFF := 1.6
const SLIP_DELAY := 0.12

signal cue_played(clip: StringName)

static var _streams: Dictionary = {}

var tires := Tires.new()
var sounds := {}
var _car: Controller
var _sliding := false
var _slip_time := 0.0
var _brake := -1.0
var _impact_delay := 0.0
var _impact_strength := 0.0
var _spark_delay := 0.0


func bind(car: Controller, track: Node3D) -> void:
	_car = car
	add_child(tires)
	tires.bind(car, track)
	for clip in ["Idle", "Low", "High"]:
		_player(clip, &"Engine")
	_player("TireRoll", &"Effects")
	_player("CoastalWind", &"Ambience")
	for clip in ["TireSkid", "Shift", "Impact"]:
		_player(clip, &"Effects")
	car.shifted.connect(_shift)
	car.impacted.connect(_impact)
	car.recovered.connect(clear)
	if car.model.panels:
		car.model.panels.set_running_lights(true)
	update_feedback(0)


func _player(clip: String, bus: StringName) -> void:
	var player := AudioStreamPlayer.new()
	player.name = clip
	player.bus = bus
	player.volume_db = -80
	if not _streams.has(clip):
		_streams[clip] = load("res://assets/effects/audio/%s.ogg" % clip)
	player.stream = _streams[clip]
	add_child(player)
	sounds[clip] = player


static func clear_stream_cache() -> void:
	_streams.clear()


func _mix(player: AudioStreamPlayer, volume: float, pitch: float) -> void:
	player.volume_linear = volume
	player.pitch_scale = pitch
	if volume > 0.001 and not player.playing:
		player.play(0.83 if player == sounds.TireSkid else 0.0)
	elif volume <= 0.001 and player.playing:
		player.stop()


func _shift(previous: int, current: int) -> void:
	if previous == current or current == 0:
		return
	sounds.Shift.volume_db = -12
	sounds.Shift.pitch_scale = 1.04 if current > previous else 0.91
	sounds.Shift.play()
	cue_played.emit(&"Shift")


func _impact(strength: float) -> void:
	# Debounce repeated taps, but never bury a severe crash behind a brush.
	if _impact_delay > 0 and strength < maxf(15.0, _impact_strength * 1.8):
		return
	_impact_delay = 0.35
	_impact_strength = strength
	var weight := smoothstep(1.5, 25.0, strength)
	sounds.Impact.volume_db = lerpf(-23, -4, weight)
	sounds.Impact.pitch_scale = lerpf(1.22, 0.76, weight)
	if _car.impact_surface == &"Rails":
		sounds.Impact.pitch_scale *= 1.12
	sounds.Impact.play()
	cue_played.emit(&"Impact")
	if strength >= 7 and _car.impact_surface in [&"Rails", &"Gallery", &"Viaduct", &"Structures"]:
		tires.strike(_car.impact_point)
		_spark_delay = 0.3


func update_feedback(delta: float) -> void:
	_impact_delay = maxf(0, _impact_delay - delta)
	_spark_delay = maxf(0, _spark_delay - delta)
	if _car.scrape_speed > 10.0 and _spark_delay <= 0:
		tires.strike(_car.scrape_point)
		_spark_delay = 0.3
	var speed := absf(_car.speed_kmh)
	var rpm := float(_car.rpm)
	var low := smoothstep(1000, 2400, rpm)
	var high := smoothstep(3200, 5700, rpm)
	var load_gain := lerpf(0.32, 0.55, _car.throttle)
	_mix(sounds.Idle, (1 - low) * load_gain, clampf(rpm / 950, 0.85, 1.6))
	_mix(sounds.Low, low * (1 - high) * load_gain, clampf(rpm / 2700, 0.55, 2.05))
	_mix(sounds.High, high * load_gain, clampf(rpm / 5900, 0.65, 1.45))
	_mix(sounds.TireRoll, 0.21 * smoothstep(0, 110, speed) if _car.contacts else 0.0,
		0.8 + 0.5 * smoothstep(0, 200, speed))
	_mix(sounds.CoastalWind, 0.18 * smoothstep(15, 220, speed), 1.0)

	var slip := absf(_car.slip)
	var grounded := _car.contacts >= 2 and (_car.rear_hits[0] or _car.rear_hits[1])
	if grounded and speed > 10 and slip >= (SLIP_OFF if _sliding else SLIP_ON):
		_slip_time += delta
		_sliding = _slip_time >= SLIP_DELAY
	else:
		_slip_time = 0
		_sliding = false
	var skid := tires.update_wheels(_sliding)
	_mix(sounds.TireSkid, 0.62 if skid else 0.0, 0.9 + 0.25 * smoothstep(2, 12, slip))
	var braking := maxf(_car.brake, _car.handbrake)
	if _brake != braking:
		_brake = braking
		if _car.model.panels:
			_car.model.panels.set_brake_intensity(_brake)


func clear() -> void:
	for player in sounds.values():
		player.stop()
	tires.clear()
	_sliding = false
	_slip_time = 0
	_impact_delay = 0
	_impact_strength = 0
	_spark_delay = 0
	_brake = 0
	if _car.model.panels:
		_car.model.panels.set_brake_intensity(0)


func shutdown() -> void:
	clear()
	for player in sounds.values():
		if is_instance_valid(player):
			player.stop()
			player.stream = null
