extends Node2D

class_name SpriteFlip

@onready var flip_spring := Spring.new({add_to = self, start = 1.0, target = 1.0, stiffness = 400})

signal flip(direction: int)


func _process(_delta):
	if self.scale.y > 0 and abs(self.global_rotation) > PI / 2 + PI / 8:
		self.scale.y = -1.0
		flip_spring.add_velocity(-0.3)
		flip.emit(-1)
	elif self.scale.y < 0 and abs(self.global_rotation) < PI / 2 - PI / 8:
		self.scale.y = 1.0
		flip_spring.add_velocity(-0.3)
		flip.emit(1)

	self.scale.y = sign(self.scale.y) * flip_spring.value
