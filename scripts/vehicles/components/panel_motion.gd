extends Node

# The first half of each reviewed Showcase clip moves from closed to open.
var _player: AnimationPlayer
var _duration: float
var _fraction := 0.0
var _target := 0.0


func bind(player: AnimationPlayer) -> void:
	_player = player
	_duration = player.get_animation("Showcase").length * 0.5
	_player.play("Showcase")
	_player.pause()
	sample(0.0)
	set_process(false)


func sample(fraction: float) -> void:
	_fraction = clampf(fraction, 0.0, 1.0)
	_player.seek(_duration * _fraction, true)


func toggle() -> void:
	_target = 1.0 - _target
	set_process(true)


func _process(delta: float) -> void:
	sample(move_toward(_fraction, _target, delta / _duration))
	if _fraction == _target:
		set_process(false)
