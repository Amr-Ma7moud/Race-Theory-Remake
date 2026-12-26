extends TextureRect
class_name Logo

signal intro_finished
enum Mode { STATIC, INTRO, LOADING }
@export var autoplay: Mode = Mode.INTRO
var _motion: Tween

func _ready() -> void:
	material = material.duplicate()
	match autoplay:
		Mode.INTRO: play_intro()
		Mode.LOADING: play_loading()
		_: show_static()

func show_static() -> void:
	if _motion:
		_motion.kill()
	material.set_shader_parameter("mode", Mode.STATIC)

func _phase(value: float) -> void:
	material.set_shader_parameter("phase", value)

func play_intro() -> void:
	show_static()
	material.set_shader_parameter("mode", Mode.INTRO)
	_phase(0.0)
	_motion = create_tween()
	_motion.tween_method(_phase, 0.0, 1.0, 0.7)
	_motion.tween_callback(_finish)

func _finish() -> void:
	material.set_shader_parameter("mode", Mode.STATIC)
	intro_finished.emit()

func play_loading() -> void:
	show_static()
	material.set_shader_parameter("mode", Mode.LOADING)
	_phase(0.0)
	_motion = create_tween().set_loops()
	_motion.tween_method(_phase, 0.0, 1.0, 1.4)
