class_name GameSession
extends RefCounted
## Holds the player's current vehicle, circuit, mode, and Time Trial records restored by ProfileStore.

enum Mode { FREE_DRIVE, TIME_TRIAL, QUICK_RACE }
enum GraphicsPreset { PERFORMANCE, BALANCED, QUALITY, CUSTOM }
enum ShadowQuality { OFF, LOW, MEDIUM, HIGH }

const TrackDetail = preload("res://scripts/ui/track_detail.gd")
const RENDER_SCALES := [1.0, 0.85, 0.75, 0.65]
const DRIVE_ACTIONS := [
	{"action": &"drive_throttle", "label": "THROTTLE", "hint": "Accelerate forward"},
	{"action": &"drive_brake", "label": "BRAKE / REVERSE", "hint": "Slow down, release and press again at rest to reverse"},
	{"action": &"drive_left", "label": "STEER LEFT", "hint": "Turn the front wheels left"},
	{"action": &"drive_right", "label": "STEER RIGHT", "hint": "Turn the front wheels right"},
	{"action": &"drive_handbrake", "label": "HANDBRAKE", "hint": "Tap while steering to drift, or hold to slow down"},
	{"action": &"drive_rear_view", "label": "REAR VIEW", "hint": "Hold to look behind the car"},
	{"action": &"drive_recover", "label": "RECOVER CAR", "hint": "Return to the road (+1.5 seconds during a timed lap)"},
]

static var selected_vehicle_id: int = 0
static var selected_circuit_key: String = ""
static var selected_mode: Mode = Mode.FREE_DRIVE
static var race_laps := 3
static var race_opponents := 4
static var race_difficulty := "Medium"
static var race_driver := "Mixed"
static var return_drawer := ""
const RECENT_LAP_LIMIT := 20
static var best_laps: Dictionary = {}

# ProfileStore persists preferences independently of race state.
static var graphics_preset: GraphicsPreset = GraphicsPreset.BALANCED
static var render_scale_index: int = 0
static var fxaa_enabled: bool = true
static var shadow_quality: ShadowQuality = ShadowQuality.MEDIUM

static var master_volume: float = 1.0
static var engine_volume: float = 1.0
static var effects_volume: float = 1.0
static var ambience_volume: float = 1.0

static var steering_sensitivity: float = 1.0
static var camera_fov: float = 60.0
static var speed_fov_enabled: bool = true
static var default_hud_mode: int = 0 # 0=FULL, 1=MINIMAL, 2=CINEMATIC

static var key_overrides := {}
static var _default_bindings: Dictionary = {}


static func mode_label(mode: Mode) -> String:
	if mode == Mode.QUICK_RACE:
		return "QUICK RACE"
	return "TIME TRIAL" if mode == Mode.TIME_TRIAL else "FREE DRIVE"


static func preset_label(preset: GraphicsPreset) -> String:
	match preset:
		GraphicsPreset.PERFORMANCE: return "PERFORMANCE"
		GraphicsPreset.BALANCED: return "BALANCED"
		GraphicsPreset.QUALITY: return "QUALITY"
		_: return "CUSTOM"


static func render_scale_label() -> String:
	var scale: float = RENDER_SCALES[clampi(render_scale_index, 0, RENDER_SCALES.size() - 1)]
	return "%d%%" % roundi(scale * 100.0) + (" FSR" if _use_fsr() else "")


static func _use_fsr() -> bool:
	return render_scale_index > 0 and graphics_preset != GraphicsPreset.PERFORMANCE and RenderingServer.get_current_rendering_method() == "forward_plus"


static func shadow_label(quality: ShadowQuality) -> String:
	match quality:
		ShadowQuality.OFF: return "OFF"
		ShadowQuality.LOW: return "LOW"
		ShadowQuality.MEDIUM: return "MEDIUM"
		ShadowQuality.HIGH: return "HIGH"
		_: return "MEDIUM"


static func set_graphics_preset(preset: GraphicsPreset) -> void:
	match preset:
		GraphicsPreset.PERFORMANCE:
			graphics_preset = GraphicsPreset.PERFORMANCE
			render_scale_index = 2 # 75% bilinear
			fxaa_enabled = false
			shadow_quality = ShadowQuality.LOW
		GraphicsPreset.BALANCED:
			graphics_preset = GraphicsPreset.BALANCED
			render_scale_index = 0 # 100%
			fxaa_enabled = true
			shadow_quality = ShadowQuality.MEDIUM
		GraphicsPreset.QUALITY:
			graphics_preset = GraphicsPreset.QUALITY
			render_scale_index = 0 # 100%
			fxaa_enabled = true
			shadow_quality = ShadowQuality.HIGH
		_:
			graphics_preset = GraphicsPreset.CUSTOM


static func sync_graphics_preset() -> void:
	if render_scale_index == 2 and not fxaa_enabled and shadow_quality == ShadowQuality.LOW:
		graphics_preset = GraphicsPreset.PERFORMANCE
	elif render_scale_index == 0 and fxaa_enabled and shadow_quality == ShadowQuality.MEDIUM:
		graphics_preset = GraphicsPreset.BALANCED
	elif render_scale_index == 0 and fxaa_enabled and shadow_quality == ShadowQuality.HIGH:
		graphics_preset = GraphicsPreset.QUALITY
	else:
		graphics_preset = GraphicsPreset.CUSTOM


static func apply_graphics(viewport: Viewport) -> void:
	if viewport == null:
		return
	var scale: float = RENDER_SCALES[clampi(render_scale_index, 0, RENDER_SCALES.size() - 1)]
	var renderer := RenderingServer.get_current_rendering_method()
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if _use_fsr() else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale
	# Allow coarser imported mesh LODs at distance on lower presets.
	match graphics_preset:
		GraphicsPreset.PERFORMANCE: viewport.mesh_lod_threshold = 3.0
		GraphicsPreset.BALANCED: viewport.mesh_lod_threshold = 1.75
		_: viewport.mesh_lod_threshold = 1.0
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	if renderer != "gl_compatibility":
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if fxaa_enabled else Viewport.SCREEN_SPACE_AA_DISABLED
	if DisplayServer.get_name() != "headless":
		match shadow_quality:
			ShadowQuality.LOW:
				RenderingServer.directional_shadow_atlas_set_size(1024, false)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
			ShadowQuality.MEDIUM:
				RenderingServer.directional_shadow_atlas_set_size(2048, false)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
			ShadowQuality.HIGH:
				RenderingServer.directional_shadow_atlas_set_size(2048, false)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)


static func apply_car_graphics(car: Node3D) -> void:
	TrackDetail.car_shadow(car, graphics_preset == GraphicsPreset.PERFORMANCE)


static func apply_track_graphics(track: Node3D) -> void:
	if track == null:
		return
	var env_node := track.get_node_or_null("Environment") as WorldEnvironment
	if env_node and env_node.environment:
		var env := env_node.environment
		env.ssr_enabled = false
		var want_glow := graphics_preset == GraphicsPreset.QUALITY
		env.glow_enabled = want_glow
		if want_glow:
			env.glow_intensity = 0.55
			env.glow_bloom = 0.20
	TrackDetail.apply(track, graphics_preset == GraphicsPreset.PERFORMANCE)
	# Each Far batch replaces its matching detailed firs via visibility_parent.
	var spruce := track.get_node_or_null("Spruce")
	if not spruce:
		spruce = track.get_node_or_null("Firs")
	if spruce:
		var transition := 365.0
		if graphics_preset == GraphicsPreset.PERFORMANCE:
			transition = 210.0
		elif graphics_preset == GraphicsPreset.BALANCED and spruce.name == &"Spruce":
			transition = 285.0
		for batch in spruce.get_children():
			if batch is MultiMeshInstance3D and batch.name.begins_with("Far"):
				batch.visibility_range_begin = transition
	# These meshes span the whole circuit. Low shadows keep the car and
	# buildings but avoid submitting the entire road and rails a second time.
	var cheap_shadows := shadow_quality in [ShadowQuality.OFF, ShadowQuality.LOW]
	for section in ["Circuit", "Rails"]:
		var group := track.get_node_or_null(section)
		if group:
			for mesh in group.get_children():
				if mesh is MeshInstance3D:
					mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if cheap_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var sun := track.get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		match shadow_quality:
			ShadowQuality.OFF:
				sun.shadow_enabled = false
			ShadowQuality.LOW:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 60.0
			ShadowQuality.MEDIUM:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 80.0
			ShadowQuality.HIGH:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 120.0


static func apply_audio() -> void:
	var buses := {
		&"Master": master_volume,
		&"Engine": engine_volume,
		&"Effects": effects_volume,
		&"Ambience": ambience_volume,
	}
	for bus_name in buses:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx < 0:
			continue
		var vol := clampf(float(buses[bus_name]), 0.0, 1.0)
		AudioServer.set_bus_mute(idx, vol <= 0.001)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(vol, 0.001)))


static func hud_mode_label(mode_idx: int) -> String:
	match mode_idx:
		1: return "MINIMAL"
		2: return "CINEMATIC"
		_: return "FULL"


static func ensure_default_bindings() -> void:
	if not _default_bindings.is_empty():
		return
	for item in DRIVE_ACTIONS:
		var act: StringName = item["action"]
		var saved: Array[InputEvent] = []
		if InputMap.has_action(act):
			for ev in InputMap.action_get_events(act):
				saved.append(ev.duplicate())
		_default_bindings[act] = saved


static func format_action_keys(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "UNBOUND"
	var parts: PackedStringArray = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var code: Key = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
			var text := OS.get_keycode_string(code).to_upper()
			if text.is_empty():
				text = ev.as_text().to_upper()
			if not text.is_empty() and text not in parts:
				parts.append(text)
	return " / ".join(parts) if not parts.is_empty() else "UNBOUND"


static func rebind_action_key(action: StringName, event: InputEventKey) -> Dictionary:
	ensure_default_bindings()
	var code: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code == KEY_ESCAPE:
		return {"ok": false, "reason": "Escape is reserved for Pause / Back"}
	if code == KEY_H:
		return {"ok": false, "reason": "H is reserved for cycling HUD mode"}
	if code == KEY_UNKNOWN or code == KEY_NONE or OS.get_keycode_string(code).is_empty():
		return {"ok": false, "reason": "Unsupported key"}
	for item in DRIVE_ACTIONS:
		var other: StringName = item["action"]
		if other == action or not InputMap.has_action(other):
			continue
		for existing in InputMap.action_get_events(other):
			if existing is InputEventKey:
				var other_code: Key = existing.physical_keycode if existing.physical_keycode != 0 else existing.keycode
				if other_code == code:
					return {"ok": false, "reason": "%s is already bound to %s" % [OS.get_keycode_string(code).to_upper(), item["label"]]}
	var stored := InputEventKey.new()
	stored.physical_keycode = code
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, stored)
	key_overrides[String(action)] = int(code)
	return {"ok": true, "reason": "Bound %s to %s" % [OS.get_keycode_string(code).to_upper(), action]}


static func restore_bindings(saved: Dictionary) -> void:
	reset_controls_to_defaults()
	# Remove all overridden defaults first so a valid key swap is order independent.
	for item in DRIVE_ACTIONS:
		var action: StringName = item.action
		if saved.has(String(action)):
			InputMap.action_erase_events(action)
	for item in DRIVE_ACTIONS:
		var action: StringName = item.action
		if not saved.has(String(action)):
			continue
		var code = saved[String(action)]
		if typeof(code) not in [TYPE_FLOAT, TYPE_INT] or code <= 0 or code >= KEY_UNKNOWN or code != int(code):
			reset_controls_to_defaults()
			return
		var event := InputEventKey.new()
		event.physical_keycode = int(code) as Key
		if not rebind_action_key(action, event).ok:
			reset_controls_to_defaults()
			return


static func reset_controls_to_defaults() -> void:
	key_overrides.clear()
	ensure_default_bindings()
	for act in _default_bindings:
		if not InputMap.has_action(act):
			continue
		InputMap.action_erase_events(act)
		for ev in _default_bindings[act]:
			InputMap.action_add_event(act, ev.duplicate())


static func reset_settings_to_defaults(viewport: Viewport = null) -> void:
	set_graphics_preset(GraphicsPreset.BALANCED)
	master_volume = 1.0
	engine_volume = 1.0
	effects_volume = 1.0
	ambience_volume = 1.0
	steering_sensitivity = 1.0
	camera_fov = 60.0
	speed_fov_enabled = true
	default_hud_mode = 0
	reset_controls_to_defaults()
	apply_audio()
	if viewport != null:
		apply_graphics(viewport)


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
	var key := record_key(circuit_key, vehicle_id)
	var record: Dictionary = best_laps.get(key, {"recent": [], "count": 0})
	record.time = lap_time
	record.sectors = sector_times.duplicate()
	best_laps[key] = record
	return true


# Called once per valid finish, including ties and slower laps.
static func record_lap(circuit_key: String, vehicle_id: int, lap_time: float,
		sector_times: PackedFloat32Array) -> void:
	if circuit_key.is_empty() or vehicle_id <= 0 or not is_finite(lap_time) or lap_time <= 0.0:
		return
	record_best_lap(circuit_key, vehicle_id, lap_time, sector_times)
	var record := get_best_record(circuit_key, vehicle_id)
	record.count += 1
	record.recent.append(lap_time)
	if record.recent.size() > RECENT_LAP_LIMIT:
		record.recent.pop_front()


static func clear_records() -> void:
	best_laps.clear()
