extends Node

## Phones: smoother frame rate. 4x MSAA on a 2D game is very heavy for phone GPUs, and the
## frame rate must not be capped below what high refresh rate screens can show.


func _ready():
	if not Build.is_mobile:
		return
	Engine.max_fps = 120
	OS.low_processor_usage_mode = false
	get_viewport().msaa_2d = Viewport.MSAA_DISABLED
	# Dynamic nodes (sub viewports) created later inherit the root setting
	get_tree().node_added.connect(
		func(node):
			if node is SubViewport:
				node.msaa_2d = Viewport.MSAA_DISABLED
	)
