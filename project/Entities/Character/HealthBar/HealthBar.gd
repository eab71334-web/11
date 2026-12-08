extends Node2D

class_name HealthBar

const OFFSET = Vector2(0, -12)
const BAR_RADIANS = PI * 0.4

@export var character: Character
@onready var fill: Line2D = $%Fill

var health_spring: Spring = Spring.new({add_to = self, start = 0.0, target = 0.0})
var scale_spring: Spring = Spring.new(
	{add_to = self, start = 0.75, target = 0.75, stiffness = 400, damping = 8}
)
var opacity_spring: Spring = Spring.new(
	{add_to = self, start = 0.0, target = 0.0, stiffness = 400, damping = 20}
)
var shade_spring: Spring = Spring.new(
	{add_to = self, start = 1.0, target = 1.0, stiffness = 400, damping = 20}
)

var outline: Outline
var health_change_nonce: int = 0


func _ready():
	ZIndex.set_layer(self, ZIndex.CHARACTER_HEALTH_BAR)
	health_spring.skip_to(character.max_health)

	character.health_component.health_changed.connect(_on_health_change)
	character.health_component.health_disabled_changed.connect(_on_health_disabled_changed)

	character.stun_change.connect(_on_stun_change)


func _process(_delta):
	global_position = character.body.global_position + OFFSET
	if character.stunned:
		update_fill(1 - character.stun_timer.time_left / character.STUN_TIME)
	else:
		update_fill(health_spring.get_value() / character.max_health)
	self.scale = Vector2.ONE * scale_spring.get_value()
	var shade = shade_spring.get_value()
	self.modulate = Color(shade, shade, shade, opacity_spring.get_value())


func _on_health_disabled_changed(disabled: bool):
	if disabled:
		opacity_spring.set_target(0.0)


func _on_health_change(health: int, prev_health: int):
	if character.health_component.get_disabled():
		return

	health_spring.set_target(float(health))

	scale_spring.set_target(1.0)
	opacity_spring.set_target(1.0)
	health_change_nonce += 1
	if health < prev_health:
		shade_spring.add_velocity(0.2)
		if scale_spring.get_value() > 0.9 and scale_spring.velocity < 0.05:
			scale_spring.add_velocity(0.15)

	# Debouncing
	var nonce = health_change_nonce
	await Timeout.seconds(1.5)
	if nonce == health_change_nonce and not character.stunned:
		scale_spring.set_target(0.75)
		opacity_spring.set_target(0.0)


func _on_stun_change(stunned: bool, silent: bool):
	if silent:
		return

	if stunned:
		scale_spring.set_target(1.0)
		opacity_spring.set_target(1.0)
		shade_spring.skip_to(0.5)
	else:
		health_spring.skip_to(character.health)
		shade_spring.set_target(1.0)


func generate_graphics():
	update_fill(1.0)
	outline = Outline.new(
		_calculate_outline_points(fill.points, fill.width, 3),
		{color = character.initial_player_border_color, width = 3, closed = false}
	)
	fill.points = Shapes.partial_circle(30, -(PI / 2 + BAR_RADIANS / 2), -(PI / 2))
	outline.end_cap_mode = Line2D.LINE_CAP_NONE
	outline.begin_cap_mode = Line2D.LINE_CAP_NONE
	add_child(outline, true)

	fill.default_color = character.initial_player_color


func update_fill(ratio: float):
	var start_angle = -(PI / 2 + BAR_RADIANS / 2)
	var end_angle = start_angle + BAR_RADIANS * clamp(ratio, 0.0, 1.0)
	fill.points = Shapes.partial_circle(30, start_angle, end_angle)


# TODO: Make this a function in Shapes class
func _calculate_outline_points(
	fill_points: PackedVector2Array, fill_width: float, outline_width: float
):
	var outline_points = []
	for dir in [1, -1]:
		var traced_points = fill_points
		if dir == -1:
			traced_points = fill_points.duplicate()
			traced_points.reverse()

		for i in traced_points.size():
			var point = traced_points[i]
			var normal = Vector2.ZERO
			if i < traced_points.size() - 1:
				normal = (traced_points[i + 1] - point).normalized().orthogonal()
			else:
				normal = (point - traced_points[i - 1]).normalized().orthogonal()

			outline_points.append(point + normal * (fill_width + outline_width) / 2)

		var center = traced_points[-1]
		var radius = (fill_width + outline_width) / 2.0
		var angle = -(outline_points[-1] - center).angle_to(Vector2.RIGHT)
		var circle = Shapes.translate(Shapes.partial_circle(radius, angle, angle + PI, 8), center)
		outline_points.append_array(circle.slice(1, circle.size() - 1))

	outline_points.append(outline_points[0])
	outline_points.append(outline_points[0] + (outline_points[1] - outline_points[0]) * 0.05)
	return outline_points
