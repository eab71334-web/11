extends Control

@export var auto_start := false
@onready var opacity_spring = (
	Spring
	. new(
		{
			add_to = self,
			start = 0.0,
			target = 0.0,
		}
	)
)


func _ready():
	$Line2D.points = Shapes.partial_circle(25, 0, PI / 2 + PI / 4)
	self.modulate.a = 0

	if auto_start:
		start()


func _process(delta):
	$Line2D.rotation += delta * PI * 2
	self.modulate.a = opacity_spring.get_value()


func start():
	opacity_spring.set_target(1.0)


func stop():
	opacity_spring.set_target(0.0)
