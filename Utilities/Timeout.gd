extends Node


func seconds(s: float, process_always := false):
	return get_tree().create_timer(s, process_always).timeout


# The first await waits until end of current frame,
# the next one waits until the next frame.
func next_process_frame():
	await get_tree().process_frame
	await get_tree().process_frame


# The first await waits until end of current frame,
# the next one waits until the next frame.
func next_physics_frame():
	await get_tree().physics_frame
	await get_tree().physics_frame
