extends Node

var user_prefs: UserPreferences = UserPreferences.load_or_create()


func _ready():
	RenderingServer.set_default_clear_color(Color(0, 0, 0, 1))

	apply_all()


func apply_all():
	apply_audio_levels()
	apply_vsync()
	apply_window_mode()
	apply_window_size()


func apply_audio_levels():
	AudioServer.set_bus_volume_db(
		AudioServer.get_bus_index("Master"), Audio.map_percent_to_dbs(user_prefs.master_audio_level)
	)

	AudioServer.set_bus_volume_db(
		AudioServer.get_bus_index("Music"), Audio.map_percent_to_dbs(user_prefs.music_audio_level)
	)

	for bus in Audio.SFX_BUSES:
		AudioServer.set_bus_volume_db(
			AudioServer.get_bus_index(bus), Audio.map_percent_to_dbs(user_prefs.sfx_audio_level)
		)


func apply_vsync():
	if Build.is_mobile:
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ADAPTIVE if user_prefs.vsync else DisplayServer.VSYNC_DISABLED
	)


func apply_window_mode():
	if Build.is_mobile:
		return
	match user_prefs.window_mode:
		UserPreferences.WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		UserPreferences.WindowMode.WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func apply_window_size():
	if Build.is_mobile:
		return
	DisplayServer.window_set_size(user_prefs.window_size)


func save():
	user_prefs.save()
