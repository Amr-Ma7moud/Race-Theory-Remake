# Run with a real display and --disable-vsync. Optional -- <existing capture directory> or -- sweep.
extends SceneTree

const FRAMES := 60
const VIEWS := {
	"main_world": ["Sunset", "Riviera"],
	"Saltwind": ["Driver", "Feature"],
	"RedGorge": ["Driver", "Feature"],
	"FernRun": ["Driver", "Feature"],
}

func _init():
	run.call_deferred()

func run():
	if DisplayServer.get_name() == "headless" or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		push_error("Use a graphical display and --disable-vsync")
		quit(1)
		return
	root.content_scale_size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	await RenderingServer.frame_post_draw
	if root.get_texture().get_size() != Vector2(1920, 1080) or root.scaling_3d_scale != 1.0:
		push_error("Expected native 1080p")
		quit(1)
		return
	print(RenderingServer.get_video_adapter_name(), " ", root.get_texture().get_size(), " 3D scale=", root.scaling_3d_scale)
	var args := OS.get_cmdline_user_args()
	for track in VIEWS:
		var world = load("res://scenes/world/%s.tscn" % track).instantiate()
		root.add_child(world)
		if args == PackedStringArray(["sweep"]):
			await sweep(world)
			world.free()
			continue
		for view in VIEWS[track]:
			world.get_node("PreviewCameras/" + view).current = true
			for i in 20:
				await RenderingServer.frame_post_draw
			var intervals := PackedInt64Array()
			var start := Time.get_ticks_usec()
			var last := start
			for i in FRAMES:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				intervals.append(now - last)
				last = now
			intervals.sort()
			var fps := FRAMES * 1e6 / (last - start)
			print("%s/%s %.1f FPS p95=%.1fms draws=%d primitives=%d" % [
				track, view, fps, intervals[ceili(FRAMES * 0.95) - 1] / 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
			if args:
				var path := args[0].path_join("%s-%s.jpg" % [track, view])
				if root.get_texture().get_image().save_jpg(path, 0.94) != OK:
					quit(1)
					return
		world.free()
	quit()

# Sample one frame every ten road segments. This stresses visibility changes
# independently of player speed. Do not interpret this as a timed driving lap.
func sweep(world):
	var points = world.get_node("Circuit/Deck/Collision").shape.get_faces()
	var camera := Camera3D.new()
	camera.fov = 59.0
	camera.far = 6000.0
	world.add_child(camera)
	camera.current = true
	var times := PackedInt64Array()
	var last := 0
	for i in range(1, points.size(), 24 * 10):
		var eye := Vector3.UP * 1.5
		camera.look_at_from_position(points[i] + eye, points[(i + 24 * 5) % points.size()] + eye)
		if i == 1:
			for warmup in 20:
				await RenderingServer.frame_post_draw
			last = Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(now - last)
		last = now
	var elapsed := 0
	for interval in times:
		elapsed += interval
	times.sort()
	print("%s sweep n=%d %.1f FPS p95=%.1fms max=%.1fms" % [
		world.name, times.size(), times.size() * 1e6 / elapsed,
		times[ceili(times.size() * 0.95) - 1] / 1000.0, times[-1] / 1000.0])
