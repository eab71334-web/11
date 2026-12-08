extends Control

@onready var fill: Node2D = $Fill
@onready var face: Node2D = $%Face
@onready var eyes_animation: AnimationPlayer = $%Eyes/AnimationPlayer
@onready var mouth = %RoundScoreMouth
@onready var spawn_sound = %SpawnSound

var staring_at = null

var scale_spring: Spring = Spring.new(
	{
		add_to = self,
		start = Vector2.ZERO,
		target = Vector2.ZERO,
		stiffness = Vector2(220, 270),
		damping = Vector2(13, 15)
	}
)
var face_position_spring: Spring = (
	Spring
	. new(
		{
			add_to = self,
			start = Vector2.ZERO,
			target = Vector2.ZERO,
		}
	)
)

var mouth_spring


func _ready():
	mouth_spring = Spring.new(
		{
			add_to = self,
			start = mouth.scale,
			target = mouth.scale * Vector2(1, 1),
			animated_prop = "scale",
			animated_node = mouth,
			stiffness = 100,
			damping = 10
		}
	)

	fill.scale = Vector2.ZERO
	blink_eyes()


func _process(_delta):
	fill.scale = scale_spring.get_value()
	face.position = face_position_spring.get_value()

	if staring_at != null:
		look_at(rad_to_deg(global_position.angle_to(staring_at.global_position)), 12.0)


func setup(props := {}):
	fill.visible = props.index <= props.score
	fill.modulate = props.player_color

	var player_won_with_stolen_crown = props.just_won and props.won_with_stolen_crown
	var last = props.index == props.score

	var animate_in = (
		(last and props.just_won)
		or (props.index == props.score - 1 and player_won_with_stolen_crown)
	)

	if props.is_crowns_rightful_owner and last:
		Groups.add_node_to_group(self, "crown_holder")

	if last and animate_in and player_won_with_stolen_crown:
		Groups.add_node_to_group(self, "crown_stealer")
		await Timeout.seconds(0.8)

	if animate_in:
		await Timeout.seconds(0.4)
		spawn_sound.play()
		scale_spring.set_target(Vector2.ONE)
	else:
		scale_spring.skip_to(Vector2.ONE)

	if last:
		look_around()


func frown():
	mouth_spring.set_target(Vector2(mouth.scale.x, -1 * abs(mouth.scale.y)))


func smile():
	mouth_spring.set_target(Vector2(mouth.scale.x, abs(mouth.scale.y)))


func stare_at(node, time = 2.5):
	staring_at = node

	await Timeout.seconds(time)

	staring_at = null

	look_around()


func look_at(angle, distance = randf_range(0, 12.0)):
	face_position_spring.set_target(Vector2.UP.rotated(angle) * distance)


func look_around(angle = randf() * TAU):
	if staring_at != null:
		return

	look_at(angle)

	await Timeout.seconds(randf_range(0.5, 1.5))
	look_around()


func blink_eyes():
	await Timeout.seconds(randf_range(3.0, 9.0))
	eyes_animation.play("Blink")
	await eyes_animation.animation_finished
	# Double-blink sometimes
	if randf() < 0.25:
		eyes_animation.play("Blink")
		await eyes_animation.animation_finished
	blink_eyes()
