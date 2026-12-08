class_name Shapes


static func circle(radius: float, segments := 32) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(segments + 1):
		var angle = i * 2 * PI / (segments)
		points.append(Vector2(cos(angle), sin(angle)) * radius)

	return points


static func donut(inner_radius: float, outer_radius: float, segments := 32) -> PackedVector2Array:
	var outer_points := PackedVector2Array()
	var inner_points := PackedVector2Array()
	for i in range(segments + 1):
		var angle = i * 2 * PI / (segments)
		outer_points.append(Vector2(cos(angle), sin(angle)) * outer_radius)
		inner_points.append(Vector2(cos(-angle), sin(-angle)) * inner_radius)

	return outer_points + inner_points


static func rectangle(width: float, height: float) -> PackedVector2Array:
	return (
		[
			Vector2(-width / 2, -height / 2),
			Vector2(width / 2, -height / 2),
			Vector2(width / 2, height / 2),
			Vector2(-width / 2, height / 2),
			Vector2(-width / 2, -height / 2),
		]
		as PackedVector2Array
	)


static func rounded_rectangle(
	width: float, height: float, corner_radius: float
) -> PackedVector2Array:
	var shape = PackedVector2Array()
	var rect = rectangle(width - corner_radius * 2, height - corner_radius * 2)
	shape.append(Vector2(-width / 2, 0))

	for i in 4:
		var angle = -3. / 4. * PI + PI / 2. * i
		var corner_circle = partial_circle(corner_radius, angle - PI / 4, angle + PI / 4)
		shape.append_array(translate(corner_circle, rect[i]))

	shape.append(shape[0])

	return shape


static func partial_circle(
	radius: float, start_angle := 0.0, end_angle := PI, segments := 32
) -> PackedVector2Array:
	var points := PackedVector2Array()

	for i in range(segments):
		var t = float(i) / (segments - 1)
		var angle = lerp(start_angle, end_angle, t)
		var point = Vector2.RIGHT.rotated(angle) * radius
		points.append(point)

	return points


static func rotate(
	points: PackedVector2Array, angle: float, anchor := Vector2.ZERO
) -> PackedVector2Array:
	return translate(translate(points, -anchor) * Transform2D.IDENTITY.rotated(-angle), anchor)


static func translate(points: PackedVector2Array, translation: Vector2) -> PackedVector2Array:
	return points * Transform2D(0, -translation)


static func scale(points, scale_vector: Vector2) -> PackedVector2Array:
	return points * Transform2D(0, scale_vector, 0, Vector2.ZERO)


# Split a concave polygon into two halves by normals pointing towards or away from the reference normal.
static func split_by_normal_orientation(
	polygon: PackedVector2Array, reference_normal: Vector2
) -> Array[PackedVector2Array]:
	# var index_range = [0, 0]
	var normal_dot_map = []
	for i in polygon.size():
		normal_dot_map.append(
			sign((polygon[i - 1] - polygon[i]).orthogonal().normalized().dot(reference_normal))
		)

	var start_index = normal_dot_map.find(normal_dot_map[0] * -1) - 1
	var end_index = normal_dot_map.find(normal_dot_map[0], start_index + 1) - 1

	var halves: Array[PackedVector2Array] = [
		PackedVector2Array(),
		PackedVector2Array(),
	]

	for i in polygon.size():
		var index = (i + start_index) % polygon.size()
		if index >= start_index and index <= end_index:
			halves[0].append(polygon[index])
		if index < start_index or index >= end_index:
			halves[1].append(polygon[index])

	halves[1].append(polygon[start_index])

	return halves


static func shorten_line(
	points: PackedVector2Array, start: float, end: float
) -> PackedVector2Array:
	var shortened_points = PackedVector2Array()

	var length := 0.0
	var removed_points := 0
	var new_start = points[0]

	for i in points.size() - 1:
		var dist = points[i].distance_to(points[i + 1])
		removed_points += 1

		if (length + dist) >= start:
			new_start = (
				points[i + 1] + (length + dist - start) * (points[i] - points[i + 1]).normalized()
			)
			break

		length += dist

	shortened_points.append(new_start)
	shortened_points += points.slice(removed_points)

	length = 0.0
	removed_points = 0
	var new_end = points[-1]

	for i in points.size() - 1:
		var dist = points[-(i + 1)].distance_to(points[-(i + 2)])
		removed_points += 1

		if (length + dist) >= end:
			new_end = (
				points[-(i + 2)]
				+ (length + dist - end) * (points[-(i + 1)] - points[-(i + 2)]).normalized()
			)
			break

		length += dist

	shortened_points = shortened_points.slice(0, -removed_points)
	shortened_points.append(new_end)
	return shortened_points


static func merge_all(polygon_list):
	if polygon_list.size() < 2:
		return polygon_list

	var did_merge = true
	var merged_polygons = polygon_list.duplicate()
	while did_merge:
		did_merge = false
		for i in merged_polygons.size():
			if did_merge:
				break

			for j in merged_polygons.size():
				if i == j:
					continue

				var merge_result = Geometry2D.merge_polygons(merged_polygons[i], merged_polygons[j])
				if merge_result.size() == 1:
					if i > j:
						merged_polygons.remove_at(i)
						merged_polygons.remove_at(j)
					else:
						merged_polygons.remove_at(j)
						merged_polygons.remove_at(i)

					merged_polygons.append(merge_result[0])
					did_merge = true
					break

	return merged_polygons


static func bounding_rect(points: PackedVector2Array) -> Rect2:
	var rect = Rect2(points[0], Vector2.ZERO)
	for point in points:
		rect = rect.expand(point)

	return rect


static func catmull_rom_spline(
	_points: Array, resolution: int = 5, extrapolate_end_points = true
) -> PackedVector2Array:
	var points = _points.duplicate()
	if extrapolate_end_points:
		points.insert(0, points[0] - (points[1] - points[0]))
		points.append(points[-1] + (points[-1] - points[-2]))

	var smooth_points := PackedVector2Array()
	if points.size() < 4:
		return points

	for i in range(1, points.size() - 2):
		var p0 = points[i - 1]
		var p1 = points[i]
		var p2 = points[i + 1]
		var p3 = points[i + 2]

		for t in range(0, resolution):
			var tt = t / float(resolution)
			var tt2 = tt * tt
			var tt3 = tt2 * tt

			var q = (
				0.5
				* (
					(2.0 * p1)
					+ (-p0 + p2) * tt
					+ (2.0 * p0 - 5.0 * p1 + 4 * p2 - p3) * tt2
					+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * tt3
				)
			)

			smooth_points.append(q)

	return smooth_points

static func line_outline(line_points: Array[Vector2], fill_width: float, outline_width: float):
	var outline_points = []
	for dir in [1, -1]:
		var traced_points = line_points
		if dir == -1:
			traced_points = line_points.duplicate()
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


static func quadratic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float):
	var q0 = p0.lerp(p1, t)
	var q1 = p1.lerp(p2, t)
	var r = q0.lerp(q1, t)
	return r
