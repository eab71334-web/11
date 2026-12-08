extends Node2D


func _ready():
	for particles in get_children():
		particles.emitting = true
		particles.one_shot = true

	if randf() > 0.5:
		scale.x *= -1

	await Timeout.seconds(get_children()[0].lifetime + 0.5)
	self.queue_free()
