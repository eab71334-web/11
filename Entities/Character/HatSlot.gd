extends Node2D

class_name HatSlot

@export var equipped_hat: ExtendedRigidBody2D = null

signal hat_equipped(hat: ExtendedRigidBody2D)
signal hat_unequipped(hat: ExtendedRigidBody2D)

var layers: int
var mask: int
var hat_sprite: Sprite2D

@onready var hat_rotation_spring = (
	Spring
	. new(
		{
			add_to = self,
			start = 0.0,
			target = 0.0,
		}
	)
)
@onready var hat_position_spring = (
	Spring
	. new(
		{
			add_to = self,
			start = Vector2.ZERO,
			target = Vector2.ZERO,
		}
	)
)


func _ready():
	if equipped_hat:
		equip(equipped_hat)


func _physics_process(_delta: float):
	update_hat_position()


func has_hat_equipped():
	return equipped_hat != null


func equip(hat: ExtendedRigidBody2D, tween_to_position = false):
	if equipped_hat:
		return

	hat.freeze = true
	layers = hat.collision_layer
	mask = hat.collision_mask
	hat.collision_layer = 0
	hat.collision_mask = 0

	if tween_to_position:
		hat_rotation_spring.skip_to(hat.global_rotation - self.global_rotation)
		hat_rotation_spring.set_target(0.0)

		hat_position_spring.skip_to(hat.global_position - self.global_position)
		hat_position_spring.set_target(Vector2.ZERO)
	else:
		hat_rotation_spring.skip_to(0.0)
		hat_position_spring.skip_to(Vector2.ZERO)

	hat_equipped.emit(hat)
	equipped_hat = hat


func unequip():
	if not equipped_hat:
		return

	if not is_instance_valid(equipped_hat):
		equipped_hat = null
		return

	equipped_hat.collision_layer = layers
	equipped_hat.collision_mask = mask
	equipped_hat.freeze = false

	hat_unequipped.emit(equipped_hat)

	var hat = equipped_hat
	equipped_hat = null

	return hat


func update_hat_position():
	if not equipped_hat or not ArenaContext.hosting:
		return

	equipped_hat.global_rotation = self.global_rotation + hat_rotation_spring.get_value()
	equipped_hat.global_position = (
		self.global_position
		+ equipped_hat.equipped_offset.rotated(self.global_rotation)
		+ hat_position_spring.get_value()
	)
