class_name UserPreferences extends Resource

enum WindowMode { FULLSCREEN, WINDOWED }

signal preferences_saved

@export_range(0, 100, 1) var music_audio_level: float = 50
@export_range(0, 100, 1) var sfx_audio_level: float = 100
@export_range(0, 100, 1) var master_audio_level: float = 100

@export var screenshake: bool = true
@export var controller_vibration: bool = true
@export var show_action_prompts: bool = true

@export var vsync: bool = false
@export var window_size: Vector2 = Vector2(1920, 1080)
@export var window_mode: WindowMode = WindowMode.FULLSCREEN

# Graphics settings
@export var enable_shadows: bool = true
@export var enable_lights: bool = true
@export var enable_background_effects: bool = true
@export var particle_density := 100

static var path = "user://user_prefs.tres"


static func get_pref_path() -> String:
	return "user://user_prefs.tres"


func save() -> void:
	ResourceSaver.save(self, path)
	preferences_saved.emit()


static func load_or_create() -> UserPreferences:
	var res: UserPreferences = load(path) as UserPreferences

	if !res:
		res = UserPreferences.new()

	return res
