@tool
extends Node2D

@export var SPIKE_WIDTH = 20.0
@export var SPIKE_HEIGHT = 20.0

signal spikemat_hit(body)


# Called when the node enters the scene tree for the first time.
func _ready():
	if not Engine.is_editor_hint() and is_correctly_configured():
		setup()

	# Find StaticBody2D

	pass  # Replace with function body.


func _get_configuration_warnings():
	var warnings = []
	if not is_correctly_configured():
		warnings.append("Spike mat needs a StaticBody2D with a collision shape")
	return warnings


func setup():
	var children = get_children()
#
	var sb = children[0] as StaticBody2D
#	var collision_shape = sb.get_child(0)

	# draw polygon
	for child in sb.get_children():
		if not child is CollisionShape2D:
			continue

			# Vector2(rect.position.x, rect.position.y),
			# Vector2(rect.position.x + rect.size.x, rect.position.y),
			# Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y),
			# Vector2(rect.position.x, rect.position.y + rect.size.y),
		var polygon = Polygon2D.new()
		if child.shape is RectangleShape2D:
			var rect = child.shape.get_rect()
			polygon.polygon = (
				[
					# Vector2(rect.position.x, rect.position.y),
					# Vector2(rect.position.x + rect.size.x, rect.position.y),
					# Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y),
					# Vector2(rect.position.x, rect.position.y + rect.size.y),
					Vector2.ZERO,
					Vector2(rect.size.x, 0),
					Vector2(rect.size.x, rect.size.y),
					Vector2(0, rect.size.y),
				]
				. map(func(vec): return vec + rect.position)
			)
		elif child.shape is CircleShape2D:
			var points = []
			var rect = child.shape.get_rect()
			Console.log(rect)
			for i in range(32):
				(
					points
					. append(
						Vector2(
							child.shape.radius * cos(i * 2 * PI / 32),
							child.shape.radius * sin(i * 2 * PI / 32),
						)
					)
				)
			polygon.polygon = points
			Console.log(polygon.polygon)
		polygon.color = (Color(0.0, 0.0, 0.0))

		child.add_child(polygon, true)

	var collision_rect = sb.get_child(0) as CollisionShape2D

	var damage_area2d = Area2D.new()
	var damage_area_collision = CollisionShape2D.new()

	damage_area_collision.shape = RectangleShape2D.new()

	var rect = collision_rect.shape.get_rect()

	damage_area_collision.shape.size = Vector2(rect.size.x - SPIKE_WIDTH, SPIKE_HEIGHT)
	damage_area_collision.position = Vector2(
		rect.size.x - rect.size.x / 2, rect.size.y - SPIKE_HEIGHT
	)

	damage_area2d.add_child(damage_area_collision, true)

	damage_area2d.set_collision_layer_value(9, true)
	damage_area2d.set_collision_mask_value(9, true)

	damage_area2d.body_entered.connect(_on_damage_area_entered)

	add_child(damage_area2d, true)

	return


func _on_damage_area_entered(body):
	var parent = body.get_parent()

	if parent is Character:
		# Implement insta-death?

#		parent.take_damage(100)
		parent.die()
		parent.body.apply_impulse(Vector2(0, -10000))

		emit_signal("spikemat_hit", body)


func _process(_delta: float):
	queue_redraw()


func draw_triangles():
	var children = get_children()

	var sb = children[0] as StaticBody2D
	var collision_shape = sb.get_child(0)

	if not collision_shape is CollisionShape2D:
		return

	var rect = collision_shape.shape.get_rect() as Rect2

	var n_triangles = floor(rect.size.x / (SPIKE_WIDTH))
	var gap = (rect.size.x - n_triangles * SPIKE_WIDTH) / n_triangles

	for n in range(n_triangles):
		var points = PackedVector2Array()

		points.append_array(
			(
				[
					Vector2.ZERO,
					Vector2(SPIKE_WIDTH, 0),
					Vector2(SPIKE_WIDTH / 2, -SPIKE_HEIGHT),
					Vector2.ZERO,
					Vector2(SPIKE_WIDTH, 0)
				]
				. map(func(p): return p + Vector2(n * (SPIKE_WIDTH + gap), 0))
			)
		)

		draw_polygon(points, PackedColorArray([Color(0.0, 0.0, 0.0)]))

	pass


func _draw():
	draw_triangles()


func is_correctly_configured():
	return true
	var children = get_children()

	if children.size() != 1:
		return false

	for child in children:
		if not child is StaticBody2D:
			return false

	return true
