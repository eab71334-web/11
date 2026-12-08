extends Node2D

@export var curve: Curve2D
@onready var modulate_container: Node2D = %ModulateContainer
@onready var arrow_head: Sprite2D = %SlingshotArrowHead
@onready var outline: Line2D = %Outline
@onready var fill: Polygon2D = %Fill
@onready var slingshot_vector_spring := (
	Spring
	. new(
		{
			add_to = self,
			start = Vector2.ZERO,
			target = Vector2.ZERO,
			stiffness = 1000,
			damping = 50,
		}
	)
)
@onready var opacity_spring := Spring.new(
	{
		add_to = self,
		start = 0.0,
		target = 0.0,
		stiffness = 500,
		damping = 40,
		animated_node = $OpacityContainer,
		animated_prop = "self_modulate:a"
	}
)

var character: Character

var stretched_curve: Curve2D
var stretch = 1.0
var points = []


func _physics_process(_delta):
	var slingshot_vector = character.get_buffered_slingshot_vector()
	if slingshot_vector == Vector2.ZERO:
		if (Time.get_ticks_msec() - character.last_slingshot_release_time) < 50:
			opacity_spring.skip_to(0)
		else:
			opacity_spring.set_target(0)
	else:
		if opacity_spring.target > 0:
			slingshot_vector_spring.set_target(slingshot_vector)
		else:
			slingshot_vector_spring.skip_to(slingshot_vector)

		opacity_spring.set_target(1)

	if opacity_spring.target > 0:
		stretch = clamp(slingshot_vector_spring.get_value().length() / 50.0, 1.0, 10.0)

		for i in stretched_curve.point_count:
			stretched_curve.set_point_position(
				i, curve.get_point_position(i) * Vector2(stretch, 1.0)
			)
			stretched_curve.set_point_in(i, curve.get_point_in(i) * Vector2(stretch, 1.0))
			stretched_curve.set_point_out(i, curve.get_point_out(i) * Vector2(stretch, 1.0))

		points = stretched_curve.tessellate(2, 2.0)
		outline.points = points
		fill.polygon = points.slice(1, -1)
		arrow_head.position.x = points[-1].x + 15

		var slingshot_vector_angle = -slingshot_vector_spring.get_value().angle_to(Vector2.RIGHT)
		self.rotation = slingshot_vector_angle


func _process(_delta):
	self.global_position = (
		character.body.global_position + (Vector2.RIGHT * 40).rotated(self.rotation)
	)


func setup(_character: Character):
	ZIndex.set_layer(self, ZIndex.CHARACTER_SLINGSHOT_INDICATOR)
	self.visible = true

	character = _character
	modulate_container.modulate = character.initial_player_color

	mirror_curve()
	stretched_curve = curve.duplicate()


func mirror_curve():
	var mirrored: Curve2D = curve.duplicate()
	for i in range(curve.point_count - 2, -1, -1):
		mirrored.add_point(
			curve.get_point_position(i) * Vector2(1, -1),
			curve.get_point_out(i) * Vector2(1, -1),
			curve.get_point_in(i) * Vector2(1, -1)
		)

	mirrored.set_point_out(
		curve.point_count - 1, curve.get_point_in(curve.point_count - 1) * Vector2(1, -1)
	)
	curve = mirrored
