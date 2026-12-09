extends Node

var resize_nonce := 0

const SUPPORTED_ASPECT_RATIO_RANGE = [16.0 / 10.0, 16.0 / 9.0]
const WINDOW_SIZE_PRESETS = [
	Vector2i(640, 360),
	Vector2i(640, 400),
	Vector2i(960, 540),
	Vector2i(1280, 720),  # 720p
	Vector2i(1280, 800),  # Steamdeck
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),  # 1080p
	Vector2i(2048, 1152),
	Vector2i(2560, 1440),
	Vector2i(2560, 1600),
	Vector2i(3200, 1800),
	Vector2i(3840, 2160),  # 4K
	Vector2i(5120, 2880),
	Vector2i(7680, 4320),  # 8K
]


func _ready():
	get_viewport().size_changed.connect(_on_resize)
	update_aspect_ratio_lock()


func _on_resize():
	resize_nonce += 1
	var prev_nonce = resize_nonce
	update_aspect_ratio_lock()
	await Timeout.seconds(0.25)
	if prev_nonce != resize_nonce:
		return

	if Build.is_mobile:
		return
	var window_mode = DisplayServer.window_get_mode()
	var is_fullscreen = (
		window_mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or window_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)
	if not is_fullscreen:
		Settings.user_prefs.window_size = DisplayServer.window_get_size()
		Settings.save()


func update_aspect_ratio_lock():
	if OS.has_feature("mobile"):
		# phones are wider than 16:9: fill the whole screen instead of black bars
		var mobile_window = get_window()
		if mobile_window.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_EXPAND:
			mobile_window.call_deferred("set_content_scale_aspect", Window.CONTENT_SCALE_ASPECT_EXPAND)
		return

	var aspect_ratio = get_aspect_ratio()
	var supported_aspect_ratio = (
		aspect_ratio >= SUPPORTED_ASPECT_RATIO_RANGE[0]
		and aspect_ratio <= SUPPORTED_ASPECT_RATIO_RANGE[1]
	)

	var window = get_window()
	if supported_aspect_ratio and window.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP:
		window.call_deferred("set_content_scale_aspect", Window.CONTENT_SCALE_ASPECT_EXPAND)
	elif (
		not supported_aspect_ratio
		and window.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND
	):
		window.call_deferred("set_content_scale_aspect", Window.CONTENT_SCALE_ASPECT_KEEP)


func get_aspect_ratio():
	var size = DisplayServer.window_get_size()
	return float(size.x) / float(size.y)
