extends Node2D

class_name ChargeBar

const OFFSET = Vector2(0, 12)
const BAR_RADIANS = PI * 0.4

@export var character: Character
@onready var fill: Line2D = $%Fill

var charge_spring: Spring = Spring.new({add_to = self, start = 0.0, target = 0.0})
var scale_spring: Spring = Spring.new(
	{add_to = self, start = 0.75, target = 0.75, stiffness = 400, damping = 16}
)
var opacity_spring: Spring = Spring.new(
	{add_to = self, start = 0.0, target = 0.0, stiffness = 400, damping = 20}
)

var outline: Outline
var charge_hand: Hand = null


func setup(_hands: Array[Hand]):
	ZIndex.set_layer(self, ZIndex.CHARACTER_CHARGE_BAR)
	# for hand in hands:
	# 	hand.charge_punch_change.connect(func(charging: bool): _on_charge_change(hand, charging))


func _process(_delta):
	global_position = character.body.global_position + OFFSET
	if charge_hand:
		update_fill((charge_hand.charge_punch_rate - 0.3) / 0.7)
		if charge_hand.charge_punch_rate > 0.3:
			scale_spring.set_target(1.0)
			opacity_spring.set_target(1.0)
	else:
		update_fill(.0)

	self.scale = Vector2.ONE * scale_spring.get_value()
	self.modulate = Color(1.0, 1.0, 1.0, opacity_spring.get_value())


func _on_charge_change(hand: Hand, charging: bool):
	if charging:
		charge_hand = hand
	else:
		charge_hand = null
		scale_spring.set_target(.0)
		opacity_spring.set_target(.0)


func generate_graphics():
	update_fill(1.0)
	outline = Outline.new(
		_calculate_outline_points(fill.points, fill.width, 3),
		{color = character.initial_player_border_color, width = 3, closed = false}
	)
	outline.end_cap_mode = Line2D.LINE_CAP_NONE
	outline.begin_cap_mode = Line2D.LINE_CAP_NONE
	add_child(outline, true)
	fill.default_color = character.initial_player_color.lightened(0.5)


func update_fill(ratio: float):
	var start_angle = PI / 2 + BAR_RADIANS / 2
	var end_angle = start_angle - BAR_RADIANS * clamp(ratio, 0.0, 1.0)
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
