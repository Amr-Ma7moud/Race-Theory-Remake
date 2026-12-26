extends CanvasLayer

@onready var logo: Logo = $MarginContainer/Logo


func _ready() -> void:
	hide()


func load_main_menu() -> void:
	var menu := preload("res://scripts/ui/main_screen_hud.gd")
	load_scene("res://scenes/main_screen.tscn", menu.preview_assets())


func load_scene(path: String, assets: Array = []) -> void:
	if visible:
		return
	show()
	logo.play_loading()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

	# Keep strong references through _ready() so load() reuses the cached scenes.
	var loaded := {}
	var pending: Array[String] = []
	var failed := false
	for file in [path] + assets:
		if file in pending:
			continue
		var error := ResourceLoader.load_threaded_request(file, "PackedScene")
		if error != OK:
			push_error("Cannot request %s: %s" % [file, error_string(error)])
			failed = true
			break
		pending.append(file)

	# Collect every accepted request, even if another resource failed.
	for file in pending:
		while ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		var packed := ResourceLoader.load_threaded_get(file) as PackedScene
		if packed == null:
			push_error("Cannot load " + file)
			failed = true
		else:
			loaded[file] = packed

	if not failed:
		var error := get_tree().change_scene_to_packed(loaded[path])
		if error == OK:
			await get_tree().scene_changed
		else:
			push_error("Cannot open %s: %s" % [path, error_string(error)])

	logo.show_static()
	hide()
