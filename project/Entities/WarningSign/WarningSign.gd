extends Node2D

var enter_spring := (
	Spring
	. new(
		{
			add_to = self,
		}
	)
)

var alert_spring := Spring.new(
	{
		add_to = self,
		start = Vector2.ONE,
		target = Vector2.ONE,
		stiffness = Vector2(170, 200),
		damping = Vector2(10, 12)
	}
)


func _ready():
	ZIndex.set_layer(self, ZIndex.PLATFORM)


func _process(_delta):
	self.scale = enter_spring.get_value() * alert_spring.get_value()


func destroy():
	enter_spring.set_target(0.0)
	await enter_spring.completed
	queue_free()


func _on_timer_timeout():
	alert_spring.add_velocity(Vector2.ONE * 0.25)
