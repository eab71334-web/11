extends Node2D

@export var palettes: Array[ColorPalette] = []


# Called when the node enters the scene tree for the first time.
func _ready():
	pass  # Replace with function body.


func get_random_palette() -> ColorPalette:
	var forced_palette = palettes.filter(func(palette: ColorPalette) -> bool: return palette.force)

	if forced_palette.size() > 0:
		return forced_palette[0]

	var enabled_palettes = palettes.filter(
		func(palette: ColorPalette) -> bool: return not palette.disabled
	)

	return enabled_palettes[ArenaContext.seeded_rng.randi() % enabled_palettes.size()]
