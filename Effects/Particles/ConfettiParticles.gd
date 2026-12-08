extends OPGPUParticles2D
class_name ConfettiParticles

@onready var gravity_magnitude = self.process_material.gravity.length()


func _ready():
	super._ready()
	update_gravity()
	Gravity.vector_change.connect(_on_gravity_vector_change)


func update_gravity():
	var vec: Vector2 = Gravity.get_vector() * gravity_magnitude
	self.process_material.gravity = Vector3(vec.x, vec.y, 1)


func _on_gravity_vector_change(_vector: Vector2):
	update_gravity()
