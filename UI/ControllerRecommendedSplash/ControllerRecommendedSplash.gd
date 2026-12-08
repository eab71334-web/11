extends Control

@onready var controller_sprite = %Controller
@onready var label = %Label

var timer
var controller_spring

# Called when the node enters the scene tree for the first time.
func _ready():

	controller_spring = Spring.new(
		{
				add_to=self,
				animated_node=controller_sprite,
				animated_prop="rotation",
				start=0,
				target=- PI / 48,
				delay=0,
				stiffness=100,
				damping=8
		}
	)

	controller_sprite.scale = Vector2.ZERO

	# label.visible = false
	label.modulate.a = 0

	var scale_spring = Spring.new(
		{
				add_to=self,
				animated_node=controller_sprite,
				animated_prop="scale",
				start=Vector2.ZERO,
				target=Vector2(.5, .5),
				delay=0.5,
				stiffness=200,
				damping=16
		}
	)

	timer = Timer.new()
	timer.autostart = true
	timer.wait_time = .25

	timer.timeout.connect(_on_timer_timeout)

	add_child(timer)

	await Timeout.next_process_frame()

	label.position = Vector2(0, -400)
	# label.visible = true
	label.modulate.a = 1
	
	Spring.new({
		add_to=self,
		animated_node=label,
		animated_prop="position:y",
		start=- 400,
		target=0,
		delay=0,
		stiffness=200,
		damping=16
	
	})
	
	await Timeout.seconds(0.25)

	%Boop.play()

	pass # Replace with function body.

func _on_timer_timeout():
	controller_spring.set_target(controller_spring.target * - 1)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):

	# every 

	pass
