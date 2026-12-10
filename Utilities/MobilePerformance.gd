extends Node

## Phones: do not cap the frame rate below what high refresh rate screens can show.


func _ready():
	if not Build.is_mobile:
		return
	Engine.max_fps = 120
	OS.low_processor_usage_mode = false
