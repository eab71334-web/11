extends Node

## Phones: keep the best picture the phone can run at a smooth frame rate.
##
## "Auto" quality (default): everything starts at full quality. While a match is running, the
## frame rate is measured; if it is too low, the effect that costs the most is switched off, one at
## a time, until the game is smooth. A strong phone never loses anything; a weak one only loses
## what it must. Settings has: Auto / Low (all effects off) / High (all effects on) and an FPS counter.

const FPS_FILE := "user://show_fps.txt"
const MODE_FILE := "user://quality_mode.txt"  # "auto" (default), "low", "high"
const TUNED_FILE := "user://quality_tuned.txt"

const TARGET_FPS := 52.0  # measured average below this = too slow
const WINDOW_SECONDS := 3.0  # measure this long before deciding
const WARMUP_SECONDS := 5.0  # ignore level loading at the start of a match
const OK_WINDOWS_TO_FINISH := 2

# Most costly / least noticeable first
const STEPS := ["shadows", "lights", "particles_half", "background", "particles_low"]

var fps_layer: CanvasLayer
var fps_label: Label

var tune_step := 0
var window_time := 0.0
var window_frames := 0
var in_match_time := 0.0
var ok_windows := 0
var tuning_done := false
var fps_override: Callable = Callable()  # tests: pretend the phone is slow


func _ready():
	if not Build.is_mobile:
		set_process(false)
		return
	OS.low_processor_usage_mode = false
	Engine.max_fps = 60 if is_low_end() else 120
	# When a frame is late the game must still advance in real time (no physics step limit)
	Engine.max_physics_steps_per_frame = 8
	tuning_done = get_mode() != "auto" or FileAccess.file_exists(TUNED_FILE)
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


# ---------------------------------------------------------------- quality mode

func get_mode() -> String:
	if FileAccess.file_exists(MODE_FILE):
		var mode := FileAccess.get_file_as_string(MODE_FILE).strip_edges()
		if mode in ["low", "high"]:
			return mode
	return "auto"


func set_mode(mode: String):
	var f := FileAccess.open(MODE_FILE, FileAccess.WRITE)
	if f:
		f.store_string(mode)
		f.close()
	if FileAccess.file_exists(TUNED_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TUNED_FILE))
	match mode:
		"low":
			_apply_all(false)
			tuning_done = true
		"high":
			_apply_all(true)
			tuning_done = true
		_:
			_apply_all(true)  # auto starts from the best picture again
			tuning_done = false
			tune_step = 0
			ok_windows = 0
			in_match_time = 0.0
			window_time = 0.0
			window_frames = 0


func next_mode() -> String:
	return {"auto": "low", "low": "high", "high": "auto"}[get_mode()]


func _apply_all(high: bool):
	var prefs: UserPreferences = Settings.user_prefs
	prefs.enable_shadows = high
	prefs.enable_lights = high
	prefs.enable_background_effects = high
	prefs.particle_density = 100 if high else 30
	Settings.save()


func _apply_step(step: String):
	var prefs: UserPreferences = Settings.user_prefs
	match step:
		"shadows":
			prefs.enable_shadows = false
		"lights":
			prefs.enable_lights = false
		"particles_half":
			prefs.particle_density = 50
		"background":
			prefs.enable_background_effects = false
		"particles_low":
			prefs.particle_density = 25
	Settings.save()
	print("Auto quality: switched off ", step)


# ------------------------------------------------------------------ auto tuning

func _in_match() -> bool:
	var scene := get_tree().current_scene
	if is_instance_valid(Router.active_scene):
		scene = Router.active_scene
	return scene != null and scene.has_method("shuffle_levels") and not get_tree().paused


func _process(delta: float):
	if fps_label:
		var fps := Engine.get_frames_per_second()
		var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		fps_label.text = "%d FPS  phys %.0f ms  proc %.0f ms" % [fps, phys, proc]
		fps_label.add_theme_color_override(
			"font_color", Color(0.4, 1, 0.4) if fps >= 55 else Color(1, 0.8, 0.2) if fps >= 40 else Color(1, 0.3, 0.3)
		)
	if tuning_done:
		return
	if not fps_override.is_valid() and not _in_match():
		in_match_time = 0.0
		window_time = 0.0
		window_frames = 0
		return
	in_match_time += delta
	if in_match_time < WARMUP_SECONDS:
		return
	window_time += delta
	window_frames += 1
	if window_time < WINDOW_SECONDS:
		return
	var avg_fps := window_frames / window_time
	if fps_override.is_valid():
		avg_fps = fps_override.call()
	window_time = 0.0
	window_frames = 0
	if avg_fps >= TARGET_FPS:
		ok_windows += 1
		if ok_windows >= OK_WINDOWS_TO_FINISH:
			_finish_tuning()
		return
	ok_windows = 0
	if tune_step >= STEPS.size():
		_finish_tuning()
		return
	_apply_step(STEPS[tune_step])
	tune_step += 1


func _finish_tuning():
	tuning_done = true
	var f := FileAccess.open(TUNED_FILE, FileAccess.WRITE)
	if f:
		f.store_string("1")
		f.close()


# ----------------------------------------------------------------- fps counter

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
