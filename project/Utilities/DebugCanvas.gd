extends Node2D

var id_counter = 0
var draw_shapes: Array[Dictionary] = []

var shape_registry = {}

enum ShapeType { CIRCLE, POLYLINE }


func _process(_delta):
	self.z_index = 999
	queue_redraw()


func is_debug_mode_enabled():
	return get_tree().debug_paths_hint


func _draw():
	for shape in draw_shapes:
		if shape.type == ShapeType.CIRCLE:
			draw_circle(shape.position, shape.radius, shape.color)

		elif shape.type == ShapeType.POLYLINE:
			draw_polyline(shape.points, shape.color, 2)


func _generate_unique_id():
	id_counter += 1
	return id_counter


func debug_point(pos: Vector2, color: Color = Color(0, 1, 0, 1)):
	return debug_circle(pos, 3, color)


func debug_circle(pos: Vector2, radius: float, color: Color = Color(0, 1, 0, 1)):
	var shape = {
		"type": ShapeType.CIRCLE,
		"position": pos - self.global_position,
		"radius": radius,
		"color": color,
		"id": _generate_unique_id()
	}
	draw_shapes.append(shape)
	return shape.id


func debug_arrow(start: Vector2, relative_vector: Vector2, color: Color = Color(0, 1, 0, 1)):
	var arrow_size = 10.0  # Size of the arrowhead
	var arrow_angle = deg_to_rad(45)  # Angle of the arrowhead lines
	var end_point = start + relative_vector.normalized() * 100

	debug_line([start, end_point], color)

	var direction = (start - end_point).normalized()

	# Calculate the two points of the arrowhead
	var arrow_point_1 = end_point + direction.rotated(arrow_angle) * arrow_size
	var arrow_point_2 = end_point + direction.rotated(-arrow_angle) * arrow_size

	# Draw the arrowhead
	debug_line([end_point, arrow_point_1], color)
	debug_line([end_point, arrow_point_2], color)


func debug_line(points: Array[Vector2], color: Color = Color(0, 1, 0, 1)):
	var shape = {
		"type": ShapeType.POLYLINE,
		"points": points.map(func(p): return p - self.global_position),
		"color": color,
		"id": _generate_unique_id()
	}
	draw_shapes.append(shape)
	return shape.id


func debug_point_continuous(
	pos: Vector2, color: Color = Color(0, 1, 0, 1), additional_call_key := ""
):
	var key = "%s_%s" % [Console.get_call_stack_key(), additional_call_key]
	if shape_registry.has(key):
		clear(shape_registry[key])
	shape_registry[key] = debug_point(pos, color)


func debug_circle_continuous(
	pos: Vector2, radius: float, color: Color = Color(0, 1, 0, 1), additional_call_key := ""
):
	var key = "%s_%s" % [Console.get_call_stack_key(), additional_call_key]
	if shape_registry.has(key):
		clear(shape_registry[key])
	shape_registry[key] = debug_circle(pos, radius, color)


func debug_line_continuous(
	points: Array[Vector2], color: Color = Color(0, 1, 0, 1), additional_call_key := ""
):
	var key = "%s_%s" % [Console.get_call_stack_key(), additional_call_key]
	if shape_registry.has(key):
		clear(shape_registry[key])
	shape_registry[key] = debug_line(points, color)


func clear(shape_id):
	for i in range(draw_shapes.size()):
		if draw_shapes[i].id == shape_id:
			draw_shapes.remove_at(i)
			return
