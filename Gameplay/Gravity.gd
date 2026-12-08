extends Node2D

signal vector_change(vector: Vector2)

var vector = Vector2.ZERO
var vector_angle_spring: Spring = null


# Called when the node enters the scene tree for the first time.
func _ready():
	vector = PhysicsServer2D.area_get_param(
		get_world_2d().get_space(), PhysicsServer2D.AREA_PARAM_GRAVITY_VECTOR
	)
	var angle = vector.angle_to(Vector2.RIGHT)
	vector_angle_spring = (
		Spring
		. new(
			{
				start = angle,
				target = angle,
				add_to = self,
				damping = 35,
			}
		)
	)


func set_vector(new_vector: Vector2):
	if vector == new_vector or get_world_2d() == null:
		return

	vector = new_vector
	var angle = vector.angle_to(Vector2.RIGHT)
	vector_angle_spring.set_target(angle)
	PhysicsServer2D.area_set_param(
		get_world_2d().get_space(), PhysicsServer2D.AREA_PARAM_GRAVITY_VECTOR, vector
	)
	emit_signal("vector_change", vector)


func get_vector() -> Vector2:
	return vector


func get_animated_vector() -> Vector2:
	return Vector2.RIGHT.rotated(-vector_angle_spring.get_value())
