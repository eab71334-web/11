extends Node2D

@export var character: Character

const OFFSET = Vector2(0, -40)

var animation_start_time := 0
@onready var opacity_spring := Spring.new(
	{add_to = self, animated_node = self, animated_prop = "modulate:a", start = 1.0, target = 1.0}
)


func _ready():
	ZIndex.set_layer(self, ZIndex.CHARACTER_PLAYER_NUMBER)
	animation_start_time = Time.get_ticks_msec()

	character.health_component.health_changed.connect(func(_health, _prev_health): fade_out())
	await Timeout.seconds(5)
	fade_out()


func _process(_delta):
	global_position = character.body.global_position + OFFSET
	var camera = get_viewport().get_camera_2d()
	self.scale = Vector2.ONE / min(2.5, camera.zoom.x)

	var animation_time = Time.get_ticks_msec() - animation_start_time
	%Graphics.position.y = sin(animation_time / 300.) * 10


func generate_graphics():
	self.modulate = character.initial_player_color
	%Number.text = "P%s" % (character.player_index + 1)
	self.show()


func fade_out():
	opacity_spring.set_target(0.0)
