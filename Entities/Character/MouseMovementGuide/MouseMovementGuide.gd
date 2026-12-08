extends Node2D

@export var character: Character

@onready var arrow: Sprite2D = $Arrow

@onready var pos_spring = (
	Spring
	. new(
		{
			add_to = self,
			start = Vector2.ZERO,
			target = Vector2.ZERO,
			stiffness = 250.0,
		}
	)
)

var is_active := false


func _ready():
	ZIndex.set_layer(self, ZIndex.CHARACTER_MOUSE_MOVEMENT_GUIDE)

	await character.ready
	arrow.modulate = character.initial_player_color

	is_active = (
		character.input.input_type == InputManager.InputType.KEYBOARD_MOUSE
		and character.input.is_local()
	)
	self.visible = is_active


func _process(_delta):
	if not is_active:
		return

	self.global_position = character.body.global_position

	var movement = character.input.get_mouse_vector()

	var movement_length = movement.length()
	self.visible = movement_length > 0 and not character.dead

	pos_spring.set_target(movement * 200.0)

	arrow.position = pos_spring.get_value()
	arrow.rotation = movement.angle() + PI / 2.0
	arrow.modulate.a = clamp(
		(movement_length - character.input.MOUSE_VECTOR_DEADZONE) * 10, 0.0, 1.0
	)
