extends Resource

class_name ColorPalette

@export_category("Background")
@export var background_color_1: Color
@export var background_color_2: Color

## Used by platforms
@export var primary_color: Color

## Used by blobs
@export var accent_color: Color

## Force the color palette to be used
@export var force := false
@export var disabled := false

@export_category("Light")
@export_range(0, 10) var light_intensity := 3.5
@export_range(0, 1) var light_opacity := 0.75
