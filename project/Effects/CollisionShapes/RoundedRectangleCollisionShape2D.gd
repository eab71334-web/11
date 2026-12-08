extends CollisionShape2D

class_name RoundedRectangleCollisionShape2D

@export var corner_radius: float = 10.0


func _ready():
	assert(
		self.shape is RectangleShape2D,
		"RoundedRectangleCollisionShape2D must have a RectangleShape2D as a child."
	)
	var rect = self.shape.get_rect()

	var polygon := ConvexPolygonShape2D.new()
	polygon.points = Shapes.rounded_rectangle(rect.size.x, rect.size.y, corner_radius)
	self.shape = polygon
