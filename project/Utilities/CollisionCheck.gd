extends Node2D


func circle(
	pos: Vector2, radius: float, collision_layers: Array[String] = [], excluded_rids = []
) -> Array[Dictionary]:
	var shape_rid = PhysicsServer2D.circle_shape_create()
	PhysicsServer2D.shape_set_data(shape_rid, radius)

	var query = PhysicsShapeQueryParameters2D.new()
	query.shape_rid = shape_rid
	query.transform = Transform2D(0, pos)
	query.collision_mask = CollisionLayers.get_combined_layer_bit_value(collision_layers)
	query.exclude = excluded_rids

	return get_world_2d().direct_space_state.intersect_shape(query)


func ray(from: Vector2, to: Vector2, collision_layers: Array[String] = [], excluded_rids = []):
	var query = PhysicsRayQueryParameters2D.create(
		from, to, CollisionLayers.get_combined_layer_bit_value(collision_layers), excluded_rids
	)

	return get_world_2d().direct_space_state.intersect_ray(query)


func wide_ray(
	from: Vector2,
	to: Vector2,
	width: float,
	rays: int,
	collision_layers: Array[String] = [],
	excluded_rids = []
):
	var offset_vector = (to - from).normalized().rotated(PI / 2.0)
	for i in rays:
		var offset = offset_vector * (-0.5 + (i / (rays - 1.0)) * width)
		var result = ray(from + offset, to + offset, collision_layers, excluded_rids)
		if not result.is_empty():
			return result

	return {}
