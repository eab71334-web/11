extends OPPointLight2D

var center := Vector2.ZERO
var center_dist := 0.0


func setup(pos: Vector2, size: Vector2):
	center = pos + size / 2
	center_dist = center.distance_to(pos) * 1.5
	self.scale = (size / 100) * 4
	self.visible = true

	update_position()


func _process(_delta):
	update_position()


func update_position():
	self.global_position = center + Gravity.get_animated_vector().rotated(PI - PI / 4) * center_dist
