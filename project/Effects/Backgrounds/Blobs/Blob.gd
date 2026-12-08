extends Sprite2D

var direction = Vector2(0, 0)
var speed = 100


# Called when the node enters the scene tree for the first time.
func _ready():
	# randomize direction and speed
	direction = Vector2(randf_range(-1, 1), randf_range(-1, 1))
	# direction = direction.normalized()
	speed = randf_range(5, 10)

	pass  # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	# move the sprite
	position += direction * speed * delta

	# bounce off the walls
	if position.x < 0 or position.x > get_viewport_rect().size.x:
		direction.x *= -1
	if position.y < 0 or position.y > get_viewport_rect().size.y:
		direction.y *= -1

	pass
