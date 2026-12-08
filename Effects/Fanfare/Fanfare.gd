extends Node2D

class_name Fanfare

@onready var confetti_left: ConfettiParticles = $ConfettiLeft
@onready var confetti_right: ConfettiParticles = $ConfettiRight


func set_confetti_points(left: Vector2, right: Vector2):
	confetti_left.global_position = left
	confetti_right.global_position = right


func play():
	confetti_left.emitting = true
	confetti_right.emitting = true
	ArenaContext.particle_canvas.register_particle_system(self, "confetti_left")
	ArenaContext.particle_canvas.register_particle_system(self, "confetti_right")
