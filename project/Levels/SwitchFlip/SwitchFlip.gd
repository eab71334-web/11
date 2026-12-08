extends Node2D

# @onready var top_lever: Lever = $%TopLever
# @onready var bottom_lever: Lever = $%BottomLever


func _ready():
	# top_lever.switch.connect(_on_switch_top)
	# bottom_lever.switch.connect(_on_switch_bottom)
	EventBus.before_arena_destroyed.connect(_on_arena_destroyed)


func _on_switch_top(_dir):
	Gravity.set_vector(Vector2(0, -1))


func _on_switch_bottom(_dir):
	Gravity.set_vector(Vector2(0, -1))


func _on_arena_destroyed():
	Gravity.set_vector(Vector2(0, 1))
