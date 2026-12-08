extends Area2D

class_name GameBounds

signal character_entered_bounds(body)
signal body_entered_bounds(body)

var areas = []
var edge_normals: Array[Vector2] = [
	Vector2.LEFT,
	Vector2.DOWN,
	Vector2.UP,
	Vector2.RIGHT,
]


# Called when the node enters the scene tree for the first time.
func _ready():
	var collision_shape = get_child(0)

	if not collision_shape is CollisionShape2D:
		return

	make_boundaries()

	for i in areas.size():
		areas[i].body_entered.connect(
			func(body: Node2D): _on_body_entered_area(body, edge_normals[i])
		)


func _on_body_entered_area(body: Node2D, edge_normal: Vector2):
	if body.get_parent() is Character and not body.get_parent().dead:
		emit_signal("character_entered_bounds", body)
		body.get_parent().die(
			{reason = Character.DeathReason.OUT_OF_BOUNDS, edge_normal = edge_normal}
		)
	else:
		if body.has_signal("left_game_bounds"):
			body.emit_signal("left_game_bounds", edge_normal)

		body_entered_bounds.emit(body, edge_normal)


func make_boundaries():
	const WIDTH_HEIGHT = 100
	var boundary_box = get_child(0)

	boundary_box.visible = false
	boundary_box.disabled = true

	var rect = get_rect()

	for i in range(4):
		var area = Area2D.new()
		var static_body = StaticBody2D.new()
		var collision_shape = CollisionShape2D.new()
		collision_shape.shape = RectangleShape2D.new()

		# left
		if i == 0:
			collision_shape.shape.size = Vector2(WIDTH_HEIGHT, rect.size.y + WIDTH_HEIGHT * 2)
			collision_shape.position = Vector2(
				boundary_box.position.x - (rect.size.x / 2) - WIDTH_HEIGHT / 2.,
				boundary_box.position.y
			)

		# bottom
		elif i == 1:
			collision_shape.shape.size = Vector2(rect.size.x, WIDTH_HEIGHT)
			collision_shape.position = Vector2(
				boundary_box.position.x,
				boundary_box.position.y + rect.size.y / 2 + WIDTH_HEIGHT / 2.
			)

		# top
		elif i == 2:
			collision_shape.shape.size = Vector2(rect.size.x, WIDTH_HEIGHT)
			collision_shape.position = Vector2(
				boundary_box.position.x,
				boundary_box.position.y - rect.size.y / 2 - WIDTH_HEIGHT / 2.
			)

		# right
		elif i == 3:
			collision_shape.shape.size = Vector2(WIDTH_HEIGHT, rect.size.y + WIDTH_HEIGHT * 2)
			collision_shape.position = Vector2(
				boundary_box.position.x + (rect.size.x / 2) + WIDTH_HEIGHT / 2.,
				boundary_box.position.y
			)

		area.set_collision_mask_value(9, true)
		CollisionLayers.set_mask_values(area, ["Player Body", "Game Bounds Triggerable"], true)
		area.add_child(collision_shape, true)
		areas.append(area)
		static_body.add_child(collision_shape.duplicate(), true)
		static_body.collision_mask = 0
		static_body.collision_layer = 0
		CollisionLayers.set_layer_value(static_body, "Game Bounds Collidable", true)

		add_child(area, true)
		add_child(static_body, true)


func get_rect():
	var collision_shape = get_child(0)
	return Rect2(
		position + collision_shape.position - collision_shape.shape.size / 2,
		collision_shape.shape.size
	)
