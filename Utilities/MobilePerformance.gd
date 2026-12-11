extends Node

## Phones: steady frame rate. Weak phones (for example Samsung Galaxy A03 class: PowerVR GPU)
## get the expensive effects switched off once, on first launch. The player can change it
## in Settings (Performance mode) and can show an FPS counter to see the real frame rate.

const FPS_FILE := "user://show_fps.txt"
const PERF_FILE := "user://perf_applied.txt"

var fps_layer: CanvasLayer
var fps_label: Label


func _ready():
	if not Build.is_mobile:
		return
	OS.low_processor_usage_mode = false
	var low_end := is_low_end()
	# Screens are 60 Hz on weak phones: a steady 60 beats an uncapped, hot, stuttering rate.
	Engine.max_fps = 60 if low_end else 120
	# Do NOT limit physics steps: when a frame is late the game must still advance in real
	# time (a limit makes everything move in slow motion).
	Engine.max_physics_steps_per_frame = 8
	apply_first_launch.call_deferred(low_end)
	if FileAccess.file_exists(FPS_FILE):
		set_fps_visible(true)


func is_low_end() -> bool:
	if OS.get_name() != "Android":
		return false
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var model := OS.get_model_name().to_upper()
	for weak in ["powervr", "mali-4", "mali-t", "mali-g31", "mali-g51", "mali-g52", "adreno (tm) 3", "adreno (tm) 4", "adreno (tm) 5"]:
		if gpu.contains(weak):
			return true
	return model.begins_with("SM-A0") or OS.get_processor_count() <= 4


func apply_first_launch(low_end: bool):
	if not low_end or FileAccess.file_exists(PERF_FILE):
		return
	set_performance_mode(true)
	var f := FileAccess.open(PERF_FILE, FileAccess.WRITE)
	if f:
		f.store_string("1")
		f.close()


## Effects that cost the most on weak GPUs: lights, shadows, background effects, particles.
func set_performance_mode(on: bool):
	var prefs: UserPreferences = Settings.user_prefs
	prefs.enable_lights = not on
	prefs.enable_shadows = not on
	prefs.enable_background_effects = not on
	prefs.particle_density = 30 if on else 100
	Settings.save()


func is_performance_mode() -> bool:
	var prefs: UserPreferences = Settings.user_prefs
	return not prefs.enable_shadows and not prefs.enable_lights


func is_fps_visible() -> bool:
	return fps_layer != null


func set_fps_visible(on: bool):
	if on and fps_layer == null:
		fps_layer = CanvasLayer.new()
		fps_layer.layer = 100
		fps_label = Label.new()
		fps_label.position = Vector2(300, 8)
		fps_label.add_theme_font_size_override("font_size", 56)
		fps_label.add_theme_color_override("font_color", Color(0.4, 1, 0.4))
		fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
		fps_label.add_theme_constant_override("outline_size", 14)
		fps_layer.add_child(fps_label)
		add_child(fps_layer)
	elif not on and fps_layer != null:
		fps_layer.queue_free()
		fps_layer = null
		fps_label = null
	if on:
		var f := FileAccess.open(FPS_FILE, FileAccess.WRITE)
		if f:
			f.store_string("1")
			f.close()
	elif FileAccess.file_exists(FPS_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FPS_FILE))


func _process(_delta: float):
	if fps_label:
		var fps := Engine.get_frames_per_second()
		# physics / script time per frame in ms, to see what is slow on this phone
		var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		fps_label.text = "%d FPS  phys %.0f ms  proc %.0f ms" % [fps, phys, proc]
		fps_label.add_theme_color_override(
			"font_color", Color(0.4, 1, 0.4) if fps >= 55 else Color(1, 0.8, 0.2) if fps >= 40 else Color(1, 0.3, 0.3)
		)
