extends Node2D

@export var simple_background: PackedScene
@export var packed_backgrounds: Array[BackgroundResource] = []


func get_random_background() -> BackgroundResource:
	var forced_background = packed_backgrounds.filter(
		func(background: BackgroundResource) -> bool: return background.force == true
	)

	if forced_background.size() > 0:
		return forced_background[0]

	var enabled_backgrounds = packed_backgrounds.filter(
		func(background: BackgroundResource) -> bool: return not background.disable
	)

	return enabled_backgrounds[randi() % enabled_backgrounds.size()]


func setup(pos, size, palette: ColorPalette):
	var instance = null
	if Settings.user_prefs.enable_background_effects:
		instance = get_random_background().background_scene.instantiate()
	else:
		instance = simple_background.instantiate()

	add_child(instance, true)
	instance.setup(pos, size, palette)
