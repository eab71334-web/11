extends PointLight2D

class_name OPPointLight2D


func _ready():
	if enabled and not Settings.user_prefs.enable_lights:
		enabled = false


func _set(property, value):
	if Settings.user_prefs.enable_lights == false:
		if property == "enabled" and value == true:
			return true

	return false
