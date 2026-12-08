extends Node2D

@onready var base = $PlatformBase
@export var width = 150
@export var radius = 24
@export var interesting = false
@export var stretch_movement = false

var rigid_body


func _ready():
	rigid_body = base.rigid_body

	var collision_shape = rigid_body.get_child(0)

	rigid_body.mass = Math.remap_clamped(width, 50, 400, 10, 50)
	rigid_body.angular_damp = Math.remap_clamped(width, 50, 500, 10, 50)

	collision_shape.shape = collision_shape.shape.duplicate()

	collision_shape.shape.height = width
	collision_shape.shape.radius = radius

	base.stretch_movement = stretch_movement
	await Timeout.next_physics_frame()
	base.collision_shape_canvas.setup(ArenaContext.arena.active_palette)


func get_center():
	return rigid_body.global_position + Vector2(0, -radius - 5)
